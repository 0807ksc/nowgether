"""Nowgether local pilot. The API never self-approves uploaded content."""
import os
import time
import hashlib
import contracts as model
import secrets
from collections import defaultdict
from contextlib import asynccontextmanager
from datetime import datetime, timezone, timedelta, date
from io import BytesIO
from typing import Literal
from fastapi import FastAPI, HTTPException, Depends, UploadFile, Form, Header, Response, Query
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from PIL import Image, ImageOps
from sqlalchemy import inspect, select, or_, and_, delete, update, insert, exists
from sqlalchemy.dialects.sqlite import insert as sqlite_insert
from sqlalchemy.dialects.postgresql import insert as pg_insert
from pydantic import BaseModel, Field, ConfigDict
from db import (md, make_engine, users, preferences, photos, topics, assets, comments, likes,
                saved, reports, reviews, follows, blocks, notifications)

engine = make_engine()
KST = timezone(timedelta(hours=9))
TOPICS = dict(sea="여름 바다",run="오늘의 러닝",coffee="오늘의 커피",dog="멍멍이 산책",
              baseball="야구장 직관",sky="하늘 수집",dessert="디저트 타임",flowers="꽃 한 다발")
Timing = Literal["immediate","10m","30m","1h","manual"]
DELAYS = {"immediate":0, "10m":600, "30m":1800, "1h":3600, "manual":0}
STOPPED = ("manual","paused")
MIN_PEOPLE = 3
MIN_SCORE = 0.80
P = photos.c

def now():
    return int(time.time())

def kday(sec):
    return datetime.fromtimestamp(sec,KST).date().isoformat()

def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()

def once(c,table,**values):
    op = sqlite_insert if c.dialect.name=="sqlite" else pg_insert
    stmt = op(table).values(**values).on_conflict_do_nothing().returning(*table.primary_key.columns)
    return c.execute(stmt).first() is not None

def initialize():
    md.create_all(engine)
    with engine.begin() as c:
        # Additive upgrade for existing 30-minute pilot databases.
        if "timing" not in {col["name"] for col in inspect(c).get_columns("photos")}:
            c.exec_driver_sql("ALTER TABLE photos ADD COLUMN timing VARCHAR(12) NOT NULL DEFAULT '30m' "
                              "CHECK(timing IN ('immediate','10m','30m','1h','manual','paused') "
                              "AND (status <> 'public' OR timing NOT IN ('manual','paused')))")
        for code,label in TOPICS.items():
            once(c,topics,code=code,label=label)
        if os.getenv("NOW_DEMO")=="1":
            for handle,name in [("jiwoo","지우"),("yoon","서윤"),("dohyun","도현"),("haeun","하은")]:
                once(c,users,handle=handle,name=name,token_hash=digest("demo-"+handle))

@asynccontextmanager
async def lifespan(_):
    initialize()
    yield
    engine.dispose()

app = FastAPI(title="Nowgether · Pilot API",version="1.1.0",lifespan=lifespan,
    description="시범 서버. 사용자 Bearer 토큰과 검수자 X-Review-Key는 별도입니다. 실제 AI 승인이나 푸시 전송은 하지 않습니다.")
auth = HTTPBearer()

def db():
    with engine.begin() as c:
        yield c

def check(ok,code=404,error="not_found"):
    if not ok:
        raise HTTPException(code,error)

def who(token:HTTPAuthorizationCredentials=Depends(auth),c=Depends(db)):
    if token.credentials.startswith("demo-"):
        check(os.getenv("NOW_DEMO")=="1",401,"demo_disabled")
    uid = c.scalar(select(users.c.id).where(users.c.token_hash==digest(token.credentials)))
    check(uid,401,"invalid_token")
    return uid

def reviewer(x_review_key:str=Header()):
    secret=os.getenv("NOW_REVIEW_KEY","")
    check(secret and secrets.compare_digest(secret.encode(),x_review_key.encode()),403,"reviewer_required")

def blocked(c,uid):
    return {b if a==uid else a for a,b in c.execute(select(blocks).where(
        or_(blocks.c.user_id==uid,blocks.c.target==uid)))}

def allowed(c,uid):
    return and_(P.status=="public",P.owner.not_in(blocked(c,uid)),
        P.id.not_in(select(reports.c.photo_id).where(reports.c.user_id==uid)))

def publish(c, pid=None):
    # Publication and in-app delivery are committed together. Safe to rerun.
    ts=now()
    query=update(photos).where(P.status=="approved",P.timing.not_in(STOPPED),P.eligible<=ts)
    if pid is not None:
        query=query.where(P.id==pid)
    due=c.execute(query
                  .values(status="public",published=ts).returning(P.id,P.owner)).all()
    for pid,owner in due:
        followers=c.scalars(select(follows.c.user_id).where(follows.c.target==owner,
                            follows.c.favorite.is_(True))).all()
        for uid in followers:
            if uid not in blocked(c,owner):
                once(c,notifications,user_id=uid,photo_id=pid,seen=False,created=ts)
    return len(due)

def public(c,uid,pid):
    publish(c)
    row=c.execute(select(photos).where(allowed(c,uid),P.id==pid)).first()
    check(row)
    return row

def own(c,uid,pid):
    row=c.execute(select(photos).where(P.id==pid,P.owner==uid).with_for_update()).first()
    check(row)
    return row

def card(r):
    return dict(id=r.id,owner=r.owner,caption=r.caption,tags=r.tags,topic=r.topic,
        published=r.published,image=f"/photos/{r.id}/image")

def personal(r):
    return {**card(r),"status":r.status,"revision":r.revision,"timing":r.timing,
            "eligible":None if r.timing in STOPPED else r.eligible}

def rows(c,uid):
    publish(c)
    return c.execute(select(photos).where(allowed(c,uid)).order_by(P.published.desc(),P.id.desc())).all()

def groups(items,day=None):
    buckets=defaultdict(list)
    for r in items:
        if r.topic and (not day or day==r.day):
            buckets[(r.day,r.topic)].append(r)
    output=[]
    for (d,t),members in buckets.items():
        n=len({r.owner for r in members})
        if n>=MIN_PEOPLE:
            output.append(dict(day=d,topic=t,title=TOPICS[t],people=n,count=len(members),
                archived=d<kday(now()),photos=[card(r) for r in members]))
    return sorted(output,key=lambda g:(-g["people"],-g["photos"][0]["published"],g["topic"]))

def accounts(c,uid):
    return [dict(r._mapping) for r in c.execute(select(users.c.id,users.c.name,users.c.handle)
        .where(users.c.id.not_in(blocked(c,uid))).order_by(users.c.id))]

def following(c,uid):
    return dict(c.execute(select(follows.c.target,follows.c.favorite).where(
        follows.c.user_id==uid)).all())

def querytext(s):
    return s.casefold().strip().lstrip("@")

@app.get("/health")
def health():
    return {"ok":True}

@app.get("/feed",response_model=list[model.Card],tags=["Discovery"])
def feed(tab:Literal["following","recommended"]="following",favorite_first:bool=False,
         offset:int=Query(0,ge=0),limit:int=Query(30,ge=1,le=100),uid=Depends(who),c=Depends(db)):
    f=following(c,uid)
    items=[r for r in rows(c,uid) if ((r.owner==uid or r.owner in f)==(tab=="following"))]
    if favorite_first and tab=="following":
        items.sort(key=lambda r:not f.get(r.owner,False))
    return [card(r) for r in items[offset:offset+limit]]

@app.get("/discover",response_model=model.Discovery,tags=["Discovery"])
def discover(uid=Depends(who),c=Depends(db)):
    items=rows(c,uid)
    omit=set(following(c,uid))|{uid}
    return dict(pods=groups(items,kday(now()))[:3],
        photos=[card(r) for r in items if r.owner not in omit][:6],
        accounts=[a for a in accounts(c,uid) if a["id"] not in omit][:3])

@app.get("/explore",response_model=list[model.Card],tags=["Discovery"])
def explore(topic:str|None=None,offset:int=Query(0,ge=0),limit:int=Query(30,ge=1,le=100),
            uid=Depends(who),c=Depends(db)):
    check(topic is None or topic in TOPICS,422,"unknown_topic")
    return [card(r) for r in rows(c,uid) if topic is None or r.topic==topic][offset:offset+limit]

@app.get("/search",response_model=model.Discovery,tags=["Discovery"])
def search(q:str=Query(max_length=60),uid=Depends(who),c=Depends(db)):
    term=querytext(q)
    items=rows(c,uid)
    return dict(photos=[card(r) for r in items if term and term in querytext(
        f"{r.caption} {r.tags} {TOPICS.get(r.topic,'')}")][:50],
        accounts=[a for a in accounts(c,uid) if a["id"]!=uid and term in querytext(a["name"]+a["handle"])][:50],
        pods=[g for g in groups(items,kday(now())) if term in g["title"]])

@app.get("/pods",response_model=list[model.Group],tags=["Discovery"])
def pods(uid=Depends(who),c=Depends(db)):
    return groups(rows(c,uid),kday(now()))

@app.get("/pods/{day}/{topic}",response_model=model.Group,tags=["Discovery"])
def pod(day:date,topic:str,uid=Depends(who),c=Depends(db)):
    match=[g for g in groups(rows(c,uid),day.isoformat()) if g["topic"]==topic]
    check(match)
    return match[0]

@app.get("/memories",response_model=model.Archive,tags=["Discovery"])
def memories(uid=Depends(who),c=Depends(db)):
    items=rows(c,uid)
    return dict(photos=[card(r) for r in items if r.owner==uid],
        pods=[g for g in groups(items) if any(p["owner"]==uid for p in g["photos"])])

def clean_image(upload):
    raw=upload.file.read(10*1024*1024+1)
    check(len(raw)<=10*1024*1024,413,"max_10_mib")
    try:
        with Image.open(BytesIO(raw),formats=("JPEG","WEBP","PNG")) as img:
            check(img.width*img.height<=24000000 and not getattr(img,"is_animated",False),422,"invalid_dimensions")
            rgb=ImageOps.exif_transpose(img).convert("RGB")
            rgb.thumbnail((2048,2048))
            output=BytesIO()
            rgb.info.clear()
            rgb.save(output,format="JPEG",quality=88)
    except (OSError,ValueError,Image.DecompressionBombError):
        raise HTTPException(422,"invalid_still_image")
    return hashlib.sha256(raw).hexdigest(),output.getvalue()

class Preference(BaseModel):
    model_config=ConfigDict(extra="forbid")
    timing:Timing

def current_timing(c,uid):
    return c.scalar(select(preferences.c.timing).where(preferences.c.user_id==uid)) or "30m"

@app.get("/me/publication",response_model=Preference,tags=["Camera"])
def get_preference(uid=Depends(who),c=Depends(db)):
    return {"timing":current_timing(c,uid)}

@app.put("/me/publication",response_model=Preference,tags=["Camera"])
def put_preference(body:Preference,uid=Depends(who),c=Depends(db)):
    """다음 촬영의 기본 발행 시점을 지정한다. 기존 예약은 유지한다."""
    op=sqlite_insert if c.dialect.name=="sqlite" else pg_insert
    stmt=op(preferences).values(user_id=uid,timing=body.timing)
    c.execute(stmt.on_conflict_do_update(index_elements=[preferences.c.user_id],set_={"timing":body.timing}))
    return body

@app.post("/photos",response_model=model.PrivateCard,tags=["Camera"])
def capture(image:UploadFile,capture_id:str=Form(min_length=1,max_length=80),caption:str=Form("",max_length=80),
            tags:str=Form("",max_length=80),captured_at:datetime|None=Form(None),
            timing:Timing|None=Form(None),uid=Depends(who),c=Depends(db)):
    """One id per shutter. Optional timezone-aware capture time, otherwise receipt time."""
    fingerprint,jpeg=clean_image(image)
    ts=now()
    if captured_at:
        check(captured_at.tzinfo and captured_at.year>=2000,422,"timezone_required")
    taken=int(captured_at.timestamp()) if captured_at else ts
    if not ts-86400<=taken<=ts:
        taken=ts
    timing=timing or current_timing(c,uid)
    created=once(c,photos,owner=uid,capture_id=capture_id,day=kday(taken),fingerprint=fingerprint,
        received=ts,timing=timing,eligible=ts+DELAYS[timing],revision=1,caption=caption,tags=tags,status="pending")
    r=c.execute(select(photos).where(P.owner==uid,P.capture_id==capture_id)).one()
    check(r.fingerprint==fingerprint and r.status!="deleted",409,"capture_id_conflict")
    if created:
        c.execute(insert(assets).values(photo_id=r.id,jpeg=jpeg))
    return personal(r)

@app.get("/me/photos",response_model=list[model.PrivateCard],tags=["Camera"])
def mine(waiting:bool=False,uid=Depends(who),c=Depends(db)):
    publish(c)
    query=select(photos).where(P.owner==uid,P.status!="deleted")
    if waiting:
        query=query.where(P.status.in_(("pending","held","approved")))
    return [personal(r) for r in c.execute(query.order_by(P.id.desc()))]

@app.get("/photos/{pid}/image",response_class=Response,responses={200:{"content":{"image/jpeg":{}}}},tags=["Camera"])
def image(pid:int,uid=Depends(who),c=Depends(db)):
    publish(c)
    data=c.scalar(select(assets.c.jpeg).join(photos).where(P.id==pid,P.status!="deleted",
        or_(P.owner==uid,allowed(c,uid))))
    check(data)
    return Response(data,media_type="image/jpeg",headers={"Cache-Control":"private, no-store"})

class Body(BaseModel):
    model_config=ConfigDict(extra="forbid",str_strip_whitespace=True)

class PublicationAction(Body):
    action:Literal["hold","publish"]
    revision:int=Field(ge=1)

@app.post("/photos/{pid}/publication",response_model=model.PrivateCard,tags=["Camera"])
def change_publication(pid:int, body:PublicationAction, uid=Depends(who),c=Depends(db)):
    """작성자가 자동 발행을 보류하거나 즉시 요청한다. 심사 결과는 바꾸지 않는다."""
    r=own(c,uid,pid)
    check(r.revision==body.revision and r.status in ("pending","approved","held"),409,"stale_or_closed")
    if body.action=="hold":
        c.execute(update(photos).where(P.id==pid).values(timing="paused"))
    else:
        c.execute(update(photos).where(P.id==pid).values(timing="immediate",eligible=max(r.received,now())))
        publish(c,pid)
    return personal(own(c,uid,pid))

class Edit(Body):
    revision:int=Field(ge=1)
    caption:str=Field(max_length=80)
    tags:str=Field(max_length=80)

@app.patch("/photos/{pid}",response_model=model.PrivateCard,tags=["Camera"])
def edit(pid:int,body:Edit,uid=Depends(who),c=Depends(db)):
    r=own(c,uid,pid)
    check(r.status not in ("blocked","deleted") and body.revision==r.revision,409,"stale_or_closed")
    c.execute(update(photos).where(P.id==pid).values(caption=body.caption,tags=body.tags,
        revision=r.revision+1,status="pending",topic=None,published=None))
    return personal(own(c,uid,pid))

@app.delete("/photos/{pid}",tags=["Camera"])
def remove(pid:int,uid=Depends(who),c=Depends(db)):
    own(c,uid,pid)
    c.execute(update(photos).where(P.id==pid).values(status="deleted",caption="",tags="",topic=None))
    c.execute(delete(assets).where(assets.c.photo_id==pid))
    return {"status":"deleted"}

class Verdict(Body):
    revision:int=Field(ge=1)
    decision:Literal["approve","hold","block"]
    topic:str|None=None
    confidence:float=Field(0,ge=0,le=1)

@app.post("/review/{pid}",dependencies=[Depends(reviewer)],tags=["Review"])
def review(pid:int,body:Verdict,c=Depends(db)):
    """Internal reviewer only. Approval respects the author’s schedule and hold."""
    check(body.topic is None or body.topic in TOPICS,422,"unknown_topic")
    r=c.execute(select(photos).where(P.id==pid).with_for_update()).first()
    check(r)
    check(r.status not in ("deleted","blocked") and r.revision==body.revision,409,"stale_or_closed")
    status={"approve":"approved","hold":"held","block":"blocked"}[body.decision]
    check(not (r.status=="public" and status=="approved"),409,"already_public")
    c.execute(insert(reviews).values(photo_id=pid,reviewed=now(),**body.model_dump()))
    c.execute(update(photos).where(P.id==pid).values(status=status,published=None,
        topic=body.topic if body.confidence>=MIN_SCORE and status=="approved" else None))
    publish(c,pid)
    return {"status":c.scalar(select(P.status).where(P.id==pid))}

@app.post("/jobs/publish",dependencies=[Depends(reviewer)],tags=["Review"])
def release(c=Depends(db)):
    return {"published":publish(c)}


def target_ok(c,uid,target):
    check(target!=uid and target not in blocked(c,uid)
          and c.scalar(select(users.c.id).where(users.c.id==target)))

@app.get("/users/{target}",response_model=model.Profile,tags=["Social"])
def profile(target:int,uid=Depends(who),c=Depends(db)):
    person=next((a for a in accounts(c,uid) if a["id"]==target),None)
    check(person)
    return {**person,"following":target in following(c,uid),
        "photos":[card(r) for r in rows(c,uid) if r.owner==target]}

@app.get("/me/follows",response_model=list[model.Subscription],tags=["Social"])
def subscriptions(uid=Depends(who),c=Depends(db)):
    f=following(c,uid)
    return [{**a,"favorite":f[a["id"]]} for a in accounts(c,uid) if a["id"] in f]

@app.put("/me/follows/{target}",tags=["Social"])
def follow(target:int,uid=Depends(who),c=Depends(db)):
    target_ok(c,uid,target)
    once(c,follows,user_id=uid,target=target,favorite=False)
    return {"following":True}

@app.delete("/me/follows/{target}",tags=["Social"])
def unfollow(target:int,uid=Depends(who),c=Depends(db)):
    c.execute(delete(follows).where(follows.c.user_id==uid,follows.c.target==target))
    return {"following":False}

class Favorite(Body):
    favorite:bool

@app.patch("/me/follows/{target}",tags=["Social"])
def favorite(target:int,body:Favorite,uid=Depends(who),c=Depends(db)):
    publish(c)
    result=c.execute(update(follows).where(follows.c.user_id==uid,
        follows.c.target==target).values(favorite=body.favorite))
    check(result.rowcount)
    return body

@app.get("/me/blocks",tags=["Social"])
def blocked_by_me(uid=Depends(who),c=Depends(db)):
    return list(c.scalars(select(blocks.c.target).where(blocks.c.user_id==uid)))

@app.put("/me/blocks/{target}",tags=["Social"])
def block(target:int,uid=Depends(who),c=Depends(db)):
    check(target!=uid and c.scalar(select(users.c.id).where(users.c.id==target)))
    once(c,blocks,user_id=uid,target=target)
    c.execute(delete(follows).where(follows.c.user_id.in_([uid,target]),follows.c.target.in_([uid,target])))
    return {"blocked":True}

@app.delete("/me/blocks/{target}",tags=["Social"])
def unblock(target:int,uid=Depends(who),c=Depends(db)):
    c.execute(delete(blocks).where(blocks.c.user_id==uid,blocks.c.target==target))
    return {"blocked":False}

def thread(c,uid,pid):
    return [dict(r._mapping) for r in c.execute(select(comments).where(comments.c.photo_id==pid,
        comments.c.user_id.not_in(blocked(c,uid))).order_by(comments.c.id))]

@app.get("/photos/{pid}",response_model=model.Detail,tags=["Social"])
def detail(pid:int,uid=Depends(who),c=Depends(db)):
    r=public(c,uid,pid)
    liked=list(c.scalars(select(likes.c.user_id).where(likes.c.photo_id==pid,
        likes.c.user_id.not_in(blocked(c,uid)))))
    bookmark=c.scalar(select(saved.c.photo_id).where(saved.c.photo_id==pid,saved.c.user_id==uid))
    group=next((g for g in groups(rows(c,uid),r.day) if g["topic"]==r.topic),None)
    return {**card(r),"liked":uid in liked,"likes":len(liked),"saved":bool(bookmark),
        "comments":len(thread(c,uid,pid)),"pod":None if not group else f"/pods/{r.day}/{r.topic}"}

@app.get("/photos/{pid}/comments",response_model=list[model.Reply],tags=["Social"])
def list_comments(pid:int,uid=Depends(who),c=Depends(db)):
    public(c,uid,pid)
    return thread(c,uid,pid)

class Comment(Body):
    body:str=Field(min_length=1,max_length=200)

@app.post("/photos/{pid}/comments",tags=["Social"])
def comment(pid:int,body:Comment,uid=Depends(who),c=Depends(db)):
    public(c,uid,pid)
    return {"id":c.scalar(insert(comments).values(photo_id=pid,user_id=uid,body=body.body,
                                                    created=now()).returning(comments.c.id))}

class Report(Body):
    reason:Literal["privacy","spam","inappropriate"]

@app.post("/photos/{pid}/reports",tags=["Social"])
def report(pid:int,body:Report,uid=Depends(who),c=Depends(db)):
    if c.scalar(select(reports.c.photo_id).where(reports.c.photo_id==pid,reports.c.user_id==uid)):
        return {"hidden":True}
    check(public(c,uid,pid).owner!=uid,422,"own_photo")
    once(c,reports,user_id=uid,photo_id=pid,reason=body.reason)
    return {"hidden":True}

@app.get("/me/saved",response_model=list[model.Card],tags=["Social"])
def bookmarks(uid=Depends(who),c=Depends(db)):
    ids=set(c.scalars(select(saved.c.photo_id).where(saved.c.user_id==uid)))
    return [card(r) for r in rows(c,uid) if r.id in ids]

@app.put("/photos/{pid}/like",tags=["Social"])
def like(pid:int,uid=Depends(who),c=Depends(db)):
    public(c,uid,pid)
    once(c,likes,user_id=uid,photo_id=pid)
    return {"liked":True}

@app.delete("/photos/{pid}/like",tags=["Social"])
def unlike(pid:int,uid=Depends(who),c=Depends(db)):
    c.execute(delete(likes).where(likes.c.user_id==uid,likes.c.photo_id==pid))
    return {"liked":False}

@app.put("/photos/{pid}/save",tags=["Social"])
def bookmark(pid:int,uid=Depends(who),c=Depends(db)):
    public(c,uid,pid)
    once(c,saved,user_id=uid,photo_id=pid)
    return {"saved":True}

@app.delete("/photos/{pid}/save",tags=["Social"])
def unbookmark(pid:int,uid=Depends(who),c=Depends(db)):
    c.execute(delete(saved).where(saved.c.user_id==uid,saved.c.photo_id==pid))
    return {"saved":False}

def inbox(c,uid):
    publish(c)
    stars=[target for target,val in following(c,uid).items() if val]
    return c.execute(select(notifications).join(photos).where(allowed(c,uid),
        P.owner.in_(stars),notifications.c.user_id==uid)
        .order_by(notifications.c.created.desc(),notifications.c.id.desc())).all()

@app.get("/notifications",response_model=list[model.Alert],tags=["Social"])
def alerts(uid=Depends(who),c=Depends(db)):
    return [dict(r._mapping) for r in inbox(c,uid)]

@app.patch("/notifications/{nid}",tags=["Social"])
def read(nid:int,uid=Depends(who),c=Depends(db)):
    check(any(r.id==nid for r in inbox(c,uid)))
    c.execute(update(notifications).where(notifications.c.id==nid).values(seen=True))
    return {"seen":True}

