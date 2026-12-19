"""Relational contract for the runnable pilot. Unix seconds, KST grouping date."""
import os
from sqlalchemy import (MetaData, Table, Column as C, Integer as I, String as S,
    Boolean, LargeBinary, Float, ForeignKey as FK, UniqueConstraint as Unique,
    CheckConstraint as Check, Index, create_engine, event)
from sqlalchemy.schema import CreateTable, CreateIndex
from sqlalchemy.dialects import postgresql

md = MetaData()
def pk():
    return C("id", I, primary_key=True)

def user(name="user_id", key=True):
    return C(name, I, FK("users.id"), primary_key=key, nullable=False)

def ref(key=True):
    return C("photo_id", I, FK("photos.id"), primary_key=key, nullable=False)

users = Table("users", md, pk(), C("handle", S(40), unique=True, nullable=False),
    C("name", S(40), nullable=False), C("token_hash", S(64), unique=True, nullable=False))
preferences = Table("publication_preferences", md, user(), C("timing", S(12), nullable=False),
    Check("timing IN ('immediate','10m','30m','1h','manual')"))
follows = Table("follows", md, user(), user("target"), C("favorite", Boolean, nullable=False),
    Check("user_id <> target"))
Index("follows_delivery", follows.c.target, follows.c.favorite)
blocks = Table("blocks", md, user(), user("target"), Check("user_id <> target"))
Index("blocks_reverse", blocks.c.target)
topics = Table("topics", md, C("code", S(24), primary_key=True), C("label", S(64), unique=True, nullable=False))
photos = Table("photos", md, pk(), user("owner",False), C("capture_id", S(80), nullable=False),
    C("fingerprint", S(64), nullable=False), C("day", S(10), nullable=False),
    C("received", I, nullable=False), C("eligible", I, nullable=False),
    C("timing", S(12), nullable=False, server_default="30m"),
    Check("timing IN ('immediate','10m','30m','1h','manual','paused')"),
    Check("status <> 'public' OR timing NOT IN ('manual','paused')"),
    C("revision", I, nullable=False), C("caption", S(80), nullable=False), C("tags", S(80), nullable=False),
    C("status", S(16), nullable=False), C("published", I), C("topic", S(24), FK("topics.code")),
    Unique("owner","capture_id"), Check("eligible >= received"),
    Check("status IN ('pending','approved','held','blocked','public','deleted')"),
    Check("status <> 'public' OR (published IS NOT NULL AND published >= eligible)"))
Index("photo_feed", photos.c.status, photos.c.published.desc(), photos.c.id.desc())
Index("photo_author", photos.c.owner, photos.c.status, photos.c.published.desc())
Index("photo_pod", photos.c.day, photos.c.topic, photos.c.status, photos.c.owner)
Index("photo_due", photos.c.status, photos.c.eligible)
assets = Table("assets", md, ref(), C("jpeg", LargeBinary, nullable=False))
reviews = Table("reviews", md, pk(), ref(False), C("revision", I, nullable=False),
    C("decision", S(16), nullable=False), C("topic", S(24), FK("topics.code")),
    C("confidence", Float, nullable=False), C("reviewed", I, nullable=False),
    Check("confidence BETWEEN 0 AND 1"))
likes = Table("likes", md, user(), ref())
saved = Table("saved", md, user(), ref())
reports = Table("reports", md, user(), ref(), C("reason", S(80), nullable=False))
comments = Table("comments", md, pk(), user(key=False), ref(False),
    C("body", S(200), nullable=False), C("created", I, nullable=False))
Index("comment_thread", comments.c.photo_id,comments.c.id)
notifications = Table("notifications", md, pk(), user(key=False), ref(False),
    C("seen", Boolean, nullable=False), C("created", I, nullable=False), Unique("user_id","photo_id"))
Index("inbox", notifications.c.user_id, notifications.c.created.desc())

def make_engine(url=None):
    eng = create_engine(url or os.getenv("DATABASE_URL","sqlite:///nowgether.sqlite"))
    if eng.dialect.name == "sqlite":
        @event.listens_for(eng, "connect")
        def setup(conn, _):
            conn.execute("PRAGMA foreign_keys=ON")
            conn.execute("PRAGMA busy_timeout=10000")
        @event.listens_for(eng, "begin")
        def begin(conn):
            conn.exec_driver_sql("BEGIN IMMEDIATE")
    return eng

if __name__ == "__main__":
    dialect=postgresql.dialect()
    for table in md.sorted_tables:
        for item in [CreateTable(table),*[CreateIndex(i) for i in sorted(table.indexes,key=lambda i:i.name)]]:
            print(str(item.compile(dialect=dialect)).strip()+";\n")

