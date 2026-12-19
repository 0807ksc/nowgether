"""Local demo only. Import project-owned samples as already-public records."""
from pathlib import Path
import os
from types import SimpleNamespace
from sqlalchemy import insert,select
import app

def seed():
    if os.getenv("NOW_DEMO")!="1" or app.engine.dialect.name!="sqlite":
        raise RuntimeError("Use a separate local NOW_DEMO=1 SQLite file.")
    app.initialize()
    ts=app.now()
    with app.engine.begin() as c:
        ids=dict(c.execute(select(app.users.c.handle,app.users.c.id)).all())
        for i,(handle,filename,caption) in enumerate([
            ("yoon","surf","파도 보러 온 날"),
            ("dohyun","together","해변을 따라 걷기"),
            ("haeun","coastal-sunsets","해안에서 만난 저녁")]):
            owner=ids[handle]
            with (Path(__file__).parent.parent/"poc/assets"/(filename+".webp")).open("rb") as source:
                fp,image=app.clean_image(SimpleNamespace(file=source))
            day=app.kday(ts)
            key="example-"+day
            if app.once(c,app.photos,owner=owner,capture_id=key,fingerprint=fp,day=day,
                    received=ts-4000,eligible=ts-2200,revision=1,caption=caption,tags="#바다",
                    topic="sea",status="public",published=ts-60*i):
                pid=c.scalar(select(app.P.id).where(app.P.owner==owner,app.P.capture_id==key))
                c.execute(insert(app.assets).values(photo_id=pid,jpeg=image))
                c.execute(insert(app.reviews).values(photo_id=pid,revision=1,decision="approve",
                    topic="sea",confidence=1,reviewed=ts-2500))
        app.once(c,app.follows,user_id=ids["jiwoo"],target=ids["yoon"],favorite=True)

if __name__=="__main__":
    seed()

