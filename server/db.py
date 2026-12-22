"""Database tables. Works with SQLite (local) and Postgres (hosted)."""
from sqlalchemy import (Boolean, Column, Date, DateTime, ForeignKey, Integer, MetaData, String, Table, Text,
                        UniqueConstraint, create_engine, event)

meta = MetaData()


def ref(name):
    return Column(name.split(".")[0], ForeignKey(name.split(".")[1] + ".id"), nullable=False, index=True)


groups = Table(
    "groups", meta, Column("id", Integer, primary_key=True),
    Column("name", String(40), nullable=False), Column("stake", String(100), nullable=False),
    Column("code", String(32), nullable=False, unique=True), Column("tz", String(64), nullable=False),
    Column("first_sunday", Date, nullable=False), Column("creator_id", Integer))

members = Table(
    "members", meta, Column("id", Integer, primary_key=True), ref("group_id.groups"),
    Column("name", String(24), nullable=False), Column("token_hash", String(64), nullable=False, unique=True),
    Column("joined_at", DateTime, nullable=False), Column("left_at", DateTime))

goals = Table(
    "goals", meta, Column("id", Integer, primary_key=True), ref("member_id.members"),
    Column("text", String(80), nullable=False), Column("shape", String(10), nullable=False),
    Column("weekly", String(80), nullable=False), Column("hidden", Boolean, nullable=False, default=False),
    Column("status", String(10), nullable=False, default="active"),  # active, paused, dropped
    Column("created_on", Date, nullable=False))

# One round per Sunday. Opening a round copies everyone's promises into `entries`,
# so later edits to a goal never rewrite history.
rounds = Table(
    "rounds", meta, Column("id", Integer, primary_key=True), ref("group_id.groups"),
    Column("sunday", Date, nullable=False), UniqueConstraint("group_id", "sunday"))

posts = Table(
    "posts", meta, Column("id", Integer, primary_key=True), ref("round_id.rounds"), ref("member_id.members"),
    Column("buddy_id", Integer), Column("posted_at", DateTime), Column("note", String(280), nullable=False, default=""),
    Column("nudge", String(280)), Column("nudged_at", DateTime), UniqueConstraint("round_id", "member_id"))

entries = Table(
    "entries", meta, Column("id", Integer, primary_key=True), ref("post_id.posts"), ref("goal_id.goals"),
    Column("text", String(80), nullable=False), Column("weekly", String(80), nullable=False),
    Column("kept", Boolean))  # null until posted

cheers = Table(
    "cheers", meta, Column("id", Integer, primary_key=True), ref("post_id.posts"), ref("member_id.members"),
    UniqueConstraint("post_id", "member_id"))

replies = Table(
    "replies", meta, Column("id", Integer, primary_key=True), ref("post_id.posts"), ref("member_id.members"),
    Column("text", String(200), nullable=False))

dares = Table(
    "dares", meta, Column("id", Integer, primary_key=True), ref("group_id.groups"),
    Column("from_id", Integer, nullable=False), Column("to_id", Integer, nullable=False),
    Column("text", String(120), nullable=False), Column("status", String(10), nullable=False, default="open"))

# One tap of encouragement between Sundays. `sunday` is the check-in it was sent ahead of.
boosts = Table(
    "boosts", meta, Column("id", Integer, primary_key=True), ref("group_id.groups"),
    Column("sunday", Date, nullable=False), Column("from_id", Integer, nullable=False), Column("to_id", Integer, nullable=False),
    UniqueConstraint("sunday", "from_id", "to_id"))

blocks = Table(  # hides both people's words from each other
    "blocks", meta, Column("id", Integer, primary_key=True), ref("group_id.groups"),
    Column("by_id", Integer, nullable=False), Column("who_id", Integer, nullable=False), UniqueConstraint("by_id", "who_id"))

reports = Table(  # only the app's owner reads these, with reports.py
    "reports", meta, Column("id", Integer, primary_key=True), ref("group_id.groups"),
    Column("by_id", Integer, nullable=False), Column("member_id", Integer, nullable=False), Column("reason", String(10), nullable=False),
    Column("seen", Text, nullable=False), Column("made_at", DateTime, nullable=False), Column("open", Boolean, nullable=False, default=True))


def connect(url):
    if url.startswith(("postgres://", "postgresql://")):  # hosts hand out both spellings
        url = "postgresql+psycopg://" + url.split("://", 1)[1]
    engine = create_engine(url, pool_pre_ping=True)
    if engine.dialect.name == "sqlite":
        @event.listens_for(engine, "connect")
        def _pragmas(conn, _):
            conn.execute("PRAGMA foreign_keys=ON")
            conn.execute("PRAGMA busy_timeout=5000")
    meta.create_all(engine)
    return engine
