"""Sunday Pact: a small group keeps its resolutions together, one Sunday at a time."""
import hashlib
import html
import math
import os
import re
import secrets
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Annotated, Literal
from zoneinfo import ZoneInfo

from fastapi import Depends, FastAPI, HTTPException, Request, Response
from fastapi.responses import FileResponse, HTMLResponse
from fastapi.staticfiles import StaticFiles
from pydantic import AfterValidator, BaseModel, StringConstraints
from sqlalchemy import and_, func, select
from sqlalchemy.exc import IntegrityError

from db import blocks, boosts, cheers, connect, dares, entries, goals, groups, members, posts, replies, reports, rounds
from words import objectionable

STATIC = Path(__file__).parent / "static"
MAX_MEMBERS, MAX_GOALS, TARGET_SHARE = 10, 3, 0.6

SHAPES = {  # what to suggest for each kind of resolution: (this week, smaller)
    "stop": ("Swap it for something else 3 times", "Swap it for something else once"),
    "habit": ("Do it 3 times", "Do it once"),
    "number": ("Move it forward once and log it", "Just log where I am"),
    "project": ("One hour on the next step", "15 minutes on the next step"),
}


def shape_of(text):
    t = text.lower()
    if re.search(r"\b(stop|quit|less|no more|cut|avoid)\b", t):
        return "stop"
    if re.search(r"\b(every|daily|week|weekly|times|each|more)\b", t):
        return "habit"
    if re.search(r"\d|\bsave\b", t):
        return "number"
    if re.search(r"\b(finish|launch|build|write|make|learn|start|create)\b", t):
        return "project"
    return "habit"


def kind(value):
    if objectionable(value):
        raise HTTPException(422, "Some of those words aren't okay here. Please rewrite it.")
    return value


def code(n):
    return Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=n)]


def text(n, least=1):
    """Something a person typed that friends may read, so it goes through the word filter."""
    return Annotated[str, StringConstraints(strip_whitespace=True, min_length=least, max_length=n), AfterValidator(kind)]


class Newcomer(BaseModel):
    # The phone makes its own sign-in token, so asking again after a lost answer never creates a second account.
    key: Annotated[str, StringConstraints(pattern=r"^[A-Za-z0-9_-]{43,64}$")] | None = None


class NewGroup(Newcomer):
    name: text(24)
    group: text(40)
    stake: text(100, 0) = ""
    first_sunday: str
    tz: code(64)


class Join(Newcomer):
    code: code(32)
    name: text(24)


class NewGoal(BaseModel):
    text: text(80)
    weekly: text(80) | None = None  # left out, the server suggests one


class GoalEdit(BaseModel):
    weekly: text(80) | None = None
    hidden: bool | None = None
    status: Literal["active", "paused", "dropped"] | None = None


class Answer(BaseModel):
    entry: int
    kept: bool
    plan: Literal["shrink", "same", "pause", "drop"] | None = None
    weekly: text(80) | None = None


class CheckIn(BaseModel):
    answers: list[Answer]
    note: text(280, 0) = ""


class Cheer(BaseModel):
    post: int
    on: bool


class Reply(BaseModel):
    post: int
    text: text(200)


class Nudge(BaseModel):
    text: text(280)


class NewDare(BaseModel):
    to: int
    text: text(120)


class Boost(BaseModel):
    to: int


class Block(BaseModel):
    who: int
    on: bool


class Break(BaseModel):
    on: bool


class Report(BaseModel):
    who: int
    reason: Literal["hateful", "sexual", "other"]


class DareAnswer(BaseModel):
    status: Literal["accepted", "passed", "done"]


def hashed(token):
    return hashlib.sha256(token.encode()).hexdigest()


def default_url():
    return os.environ.get("DATABASE_URL") or f"sqlite:///{Path(__file__).parent / 'pact.db'}"


def pair_up(ids, turn, apart):
    """Give everyone someone to check on, and someone checking on them. `apart` holds the pairs who can't be buddies."""
    n = len(ids)
    if n < 2:
        return {}
    ring = [[ids[(i + 1 + (turn + k) % (n - 1)) % n] for k in range(n - 1)] for i in range(n)]  # friends in turn order
    for k in range(n - 1):
        if all(frozenset((ids[i], ring[i][k])) not in apart for i in range(n)):
            return {ids[i]: ring[i][k] for i in range(n)}
    watcher = {}  # no simple rotation works, so match as many as possible

    def place(i, tried):
        for friend in ring[i]:
            if frozenset((ids[i], friend)) not in apart and friend not in tried:
                tried.add(friend)
                if friend not in watcher or place(watcher[friend], tried):
                    watcher[friend] = i
                    return True
        return False

    for i in range(n):
        place(i, set())
    return {ids[i]: friend for friend, i in watcher.items()}


def create_app(database_url, now=lambda: datetime.now(timezone.utc)):
    app = FastAPI(docs_url=None, redoc_url=None, openapi_url=None)
    engine = connect(database_url)

    def stamp():
        return now().replace(tzinfo=None)

    def today(tz):
        return now().astimezone(ZoneInfo(tz)).date()

    @app.middleware("http")
    async def guard(request: Request, call_next):
        response = await call_next(request)
        response.headers["Content-Security-Policy"] = (
            "default-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; "
            "frame-ancestors 'none'; base-uri 'none'; form-action 'self'")
        response.headers["Referrer-Policy"] = "no-referrer"
        response.headers["X-Content-Type-Options"] = "nosniff"
        response.headers["Cache-Control"] = "no-store" if request.url.path.startswith("/api") else "no-cache"
        return response

    def conn():
        with engine.begin() as c:
            yield c

    def signed_in(request: Request, c=Depends(conn)):
        token = request.headers.get("authorization", "").removeprefix("Bearer ")
        me = c.execute(select(members).where(members.c.token_hash == hashed(token), members.c.left_at.is_(None))).first()
        if not me:
            raise HTTPException(401, "Not signed in")
        return me

    Conn, Me = Depends(conn), Depends(signed_in)

    def already_in(c, key):
        return key and c.execute(select(members).where(members.c.token_hash == hashed(key))).first()

    def add_member(c, group_id, name, key):
        token = key or secrets.token_urlsafe(32)
        mid = c.execute(members.insert().values(group_id=group_id, name=name, token_hash=hashed(token),
                                                joined_at=stamp())).inserted_primary_key[0]
        return mid, token

    def crew(c, group_id):
        return c.execute(select(members).where(members.c.group_id == group_id, members.c.left_at.is_(None))
                         .order_by(members.c.id)).all()

    def group_of(c, me):
        return c.execute(select(groups).where(groups.c.id == me.group_id)).one()

    def open_rounds(c, group):
        """Open every Sunday that has arrived. Goals count from the first Sunday after they were added."""
        done = set(c.scalars(select(rounds.c.sunday).where(rounds.c.group_id == group.id)))
        day, end = group.first_sunday, today(group.tz)
        while day <= end:
            if day not in done:
                try:
                    with c.begin_nested():
                        open_round(c, group, day)
                except IntegrityError:
                    pass  # someone else opened it a moment ago
            day += timedelta(days=7)

    def open_round(c, group, day):
        rid = c.execute(rounds.insert().values(group_id=group.id, sunday=day)).inserted_primary_key[0]
        mine = {}
        for g in c.execute(select(goals).join(members, members.c.id == goals.c.member_id).where(
                members.c.group_id == group.id, members.c.left_at.is_(None), goals.c.status == "active",
                goals.c.created_on < day).order_by(goals.c.id)):
            mine.setdefault(g.member_id, []).append(g)
        apart = {frozenset((b.by_id, b.who_id)) for b in c.execute(select(blocks).where(blocks.c.group_id == group.id))}
        buddies = pair_up(sorted(mine), (day - group.first_sunday).days // 7, apart)
        clear_old_reports(c)
        for mid in sorted(mine):
            pid = c.execute(posts.insert().values(round_id=rid, member_id=mid, buddy_id=buddies.get(mid))).inserted_primary_key[0]
            c.execute(entries.insert(), [dict(post_id=pid, goal_id=g.id, text=g.text, weekly=g.weekly) for g in mine[mid]])

    def clear_old_reports(c):
        c.execute(reports.delete().where(reports.c.made_at < stamp() - timedelta(days=90)))

    def apart_from(c, me):
        """Everyone I blocked, and everyone who blocked me."""
        return {b.who_id if b.by_id == me.id else b.by_id
                for b in c.execute(select(blocks).where((blocks.c.by_id == me.id) | (blocks.c.who_id == me.id)))}

    def friend(c, me, member_id):
        """Someone else in my group whom I can still reach."""
        if member_id == me.id or member_id not in [m.id for m in crew(c, me.group_id)] or member_id in apart_from(c, me):
            raise HTTPException(404, "Pick a friend in your group")

    def current_round(c, group):
        open_rounds(c, group)
        return c.execute(select(rounds).where(rounds.c.group_id == group.id).order_by(rounds.c.sunday.desc()).limit(1)).first()

    def my_post(c, me):
        r = current_round(c, group_of(c, me))
        return r and c.execute(select(posts).where(posts.c.round_id == r.id, posts.c.member_id == me.id)).first()

    def visible_post(c, me, post_id):
        """A posted check-in in my group's current round that I have earned the right to see."""
        r = current_round(c, group_of(c, me))
        p = r and c.execute(select(posts).where(posts.c.id == post_id, posts.c.round_id == r.id)).first()
        mine = my_post(c, me)
        if not p or not p.posted_at or (mine and not mine.posted_at) or p.member_id in apart_from(c, me):
            raise HTTPException(404, "That update isn't available")
        return p

    # Pages

    @app.get("/")
    @app.get("/join/{code}")
    def page(code: str = ""):
        return FileResponse(STATIC / "index.html")  # the page a shared invite link opens

    @app.get("/privacy")
    @app.get("/rules")
    def policy(request: Request):
        """The contact address comes from CONTACT_EMAIL, so it is set in one place."""
        address = html.escape(os.environ.get("CONTACT_EMAIL", ""))
        link = f'<a href="mailto:{address}">{address}</a>' if address else "[contact email not set yet]"
        return HTMLResponse((STATIC / f"{request.url.path[1:]}.html").read_text("utf-8").replace("{{contact}}", link))

    @app.get("/healthz")
    def health(c=Conn):
        c.execute(select(1))
        return {"ok": True}

    # Joining

    @app.post("/api/groups")
    def create_group(body: NewGroup, c=Conn):
        if already_in(c, body.key):
            return {"token": body.key}
        try:
            day = today(body.tz)
            first = datetime.strptime(body.first_sunday, "%Y-%m-%d").date()
        except Exception:
            raise HTTPException(422, "Pick a first Sunday")
        if first.weekday() != 6 or not day < first <= day + timedelta(days=62):
            raise HTTPException(422, "The first check-in must be an upcoming Sunday")
        gid = c.execute(groups.insert().values(name=body.group, stake=body.stake, tz=body.tz, first_sunday=first,
                                               code=secrets.token_urlsafe(12))).inserted_primary_key[0]
        mid, token = add_member(c, gid, body.name, body.key)
        c.execute(groups.update().where(groups.c.id == gid).values(creator_id=mid))
        return {"token": token}

    @app.get("/api/invite/{code}")
    def invite(code: str, c=Conn):
        g = c.execute(select(groups).where(groups.c.code == code)).first()
        if not g:
            raise HTTPException(404, "This invite link doesn't work")
        return {"group": g.name, "names": [m.name for m in crew(c, g.id)], "first": g.first_sunday.isoformat()}

    @app.post("/api/join")
    def join(body: Join, c=Conn):
        g = c.execute(select(groups).where(groups.c.code == body.code).with_for_update()).first()
        if not g:
            raise HTTPException(404, "This invite link doesn't work")
        before = already_in(c, body.key)
        if before:
            if before.group_id != g.id:
                raise HTTPException(409, "You are already in another group")
            return {"token": body.key}
        there = crew(c, g.id)
        if len(there) >= MAX_MEMBERS:
            raise HTTPException(409, "This group is full")
        if body.name.lower() in [m.name.lower() for m in there]:
            raise HTTPException(409, "Someone in the group already uses that name")
        _, token = add_member(c, g.id, body.name, body.key)
        return {"token": token}

    # Everything the app shows

    @app.get("/api/state")
    def state(me=Me, c=Conn):
        g = group_of(c, me)
        r = current_round(c, g)
        people, apart = crew(c, g.id), apart_from(c, me)
        mine_blocked = set(c.scalars(select(blocks.c.who_id).where(blocks.c.by_id == me.id)))
        everyone = {m.id: m.name for m in c.execute(select(members).where(members.c.group_id == g.id))}
        my_goals = c.execute(select(goals).where(goals.c.member_id == me.id, goals.c.status != "dropped").order_by(goals.c.id)).all()
        counts = dict(c.execute(select(goals.c.member_id, func.count()).where(
            goals.c.member_id.in_([m.id for m in people]), goals.c.status == "active").group_by(goals.c.member_id)).all())
        day = today(g.tz)
        ahead = g.first_sunday if not r else r.sunday + timedelta(days=7)
        past = history_of(c, me, r)
        year = (r.sunday if r else ahead).year  # turns over on the first Sunday of January
        out = {
            "me": {"id": me.id, "name": me.name, "creator": me.id == g.creator_id},
            "group": {"name": g.name, "stake": g.stake, "invite": f"/join/{g.code}", "full": len(people) >= MAX_MEMBERS},
            "members": [{"id": m.id, "name": m.name, "goals": counts.get(m.id, 0), "blocked": m.id in mine_blocked} for m in people],
            "goals": [{"id": x.id, "text": x.text, "weekly": x.weekly, "hidden": x.hidden, "status": x.status,
                       "shape": x.shape, "small": SHAPES[x.shape][1],
                       "year": [{"sunday": e.sunday.isoformat(), "kept": e.kept} for e in past if e.goal_id == x.id and e.sunday.year == year]}
                      for x in my_goals],
            "year": year, "review": review(my_goals, past, r), "quiet": quiet_weeks(c, g, me, r),
            "today": day.isoformat(), "next": ahead.isoformat(), "round": None,
            "dares": [{"id": d.id, "from": everyone[d.from_id], "to": everyone[d.to_id], "mine": d.to_id == me.id,
                       "text": d.text, "status": d.status}
                      for d in c.execute(select(dares).where(dares.c.group_id == g.id, dares.c.status.in_(["open", "accepted"]),
                                                             (dares.c.to_id == me.id) | (dares.c.from_id == me.id)).order_by(dares.c.id))],
        }
        midweek = not r or r.sunday != day
        week = ahead if midweek else r.sunday  # on Sunday, the encouragement sent before it still shows
        sent = c.execute(select(boosts).where(boosts.c.group_id == g.id, boosts.c.sunday == week).order_by(boosts.c.id)).all()
        out["boosts"] = {"open": midweek, "sent": [b.to_id for b in sent if b.from_id == me.id],
                         "from": [everyone[b.from_id] for b in sent if b.to_id == me.id and b.from_id not in apart]}
        history, unlocked = scores(c, g, me, r)
        out["badges"] = badges(c, me)
        out["streak"] = history
        if r:
            out["round"] = round_state(c, g, me, r, everyone, unlocked, apart, past)
        return out

    def history_of(c, me, r):
        """My own promises, oldest first. This week joins once I have posted. `kept` is null for weeks I never posted."""
        if not r:
            return []
        return c.execute(select(entries.c.goal_id, entries.c.weekly, entries.c.kept, rounds.c.sunday)
                         .join(posts, posts.c.id == entries.c.post_id).join(rounds, rounds.c.id == posts.c.round_id)
                         .where(posts.c.member_id == me.id, (rounds.c.id != r.id) | posts.c.posted_at.is_not(None))
                         .order_by(rounds.c.sunday)).all()

    def review(my_goals, past, r):
        """From the first Sunday of a month until the next one: how last month went, for each resolution I still have."""
        if not r or r.sunday.day > 7:
            return None
        last = r.sunday.replace(day=1) - timedelta(days=1)
        out = []
        for x in my_goals:
            weeks = [e.kept for e in past if e.goal_id == x.id and (e.sunday.year, e.sunday.month) == (last.year, last.month) and e.kept is not None]
            if weeks:
                out.append({"id": x.id, "text": x.text, "kept": sum(weeks), "of": len(weeks)})
        return {"month": f"{last:%Y-%m}", "goals": out} if out else None

    def quiet_weeks(c, g, me, r):
        """How many Sundays in a row, before this one, I was in and never posted. A break, or a post, ends the run."""
        if not r:
            return 0
        posted = dict(c.execute(select(rounds.c.sunday, posts.c.posted_at).join(posts, posts.c.round_id == rounds.c.id)
                                .where(posts.c.member_id == me.id)).all())
        if posted.get(r.sunday):
            return 0
        run, day = 0, r.sunday - timedelta(days=7)
        while day in posted and posted[day] is None:
            run, day = run + 1, day - timedelta(days=7)
        return run

    def misses(past, entry):
        """How many weeks in a row, before this one, I missed this same promise. Changing the promise starts over."""
        run = 0
        for e in reversed([e for e in past if e.goal_id == entry.goal_id]):
            if e.kept is not False or e.weekly != entry.weekly:
                break
            run += 1
        return run

    def scores(c, g, me, r):
        """Did the tree bloom each Sunday? This Sunday stays secret until I post, and only counts once it is decided."""
        if not r:
            return [], False
        mine = c.execute(select(posts).where(posts.c.round_id == r.id, posts.c.member_id == me.id)).first()
        unlocked = not mine or mine.posted_at is not None
        rows = c.execute(select(rounds.c.id, rounds.c.sunday, func.count(entries.c.id),
                                func.count(entries.c.id).filter(entries.c.kept.is_(True)))
                         .outerjoin(posts, posts.c.round_id == rounds.c.id).outerjoin(entries, entries.c.post_id == posts.c.id)
                         .where(rounds.c.group_id == g.id).group_by(rounds.c.id, rounds.c.sunday).order_by(rounds.c.sunday)).all()
        waiting = c.scalar(select(func.count()).select_from(posts).where(posts.c.round_id == r.id, posts.c.posted_at.is_(None)))
        out = []
        for rid, sunday, total, kept in rows:
            bloom = total > 0 and kept >= target(total)
            if rid != r.id or (unlocked and total > 0 and (bloom or not waiting)):
                out.append({"sunday": sunday.isoformat(), "bloom": bloom})
        return out, unlocked

    def target(total):
        return math.ceil(total * TARGET_SHARE - 1e-9)

    def round_state(c, g, me, r, names, unlocked, apart, past):
        ps = c.execute(select(posts).where(posts.c.round_id == r.id).order_by(posts.c.member_id)).all()
        ids = [p.id for p in ps]
        es, cs, rs = {}, {}, {}
        for e in c.execute(select(entries, goals.c.hidden, goals.c.shape).join(goals, goals.c.id == entries.c.goal_id)
                           .where(entries.c.post_id.in_(ids)).order_by(entries.c.id)):
            es.setdefault(e.post_id, []).append(e)
        for x in c.execute(select(cheers).where(cheers.c.post_id.in_(ids)).order_by(cheers.c.id)):
            if x.member_id not in apart:
                cs.setdefault(x.post_id, []).append(x.member_id)
        for x in c.execute(select(replies).where(replies.c.post_id.in_(ids)).order_by(replies.c.id)):
            if x.member_id not in apart:
                rs.setdefault(x.post_id, []).append({"who": names[x.member_id], "text": x.text})
        people, watcher = [], None
        for p in ps:
            mine, posted = p.member_id == me.id, p.posted_at is not None
            show = posted and (unlocked or mine)
            quiet = p.member_id in apart  # their leaves still count for the group, but not a word gets through
            person = {"post": p.id, "id": p.member_id, "name": names[p.member_id], "mine": mine, "posted": posted, "open": show,
                      "promises": [{"entry": e.id if mine else None,
                                    "text": e.text if mine or not (e.hidden or quiet) else "Private promise",
                                    "weekly": e.weekly if mine or not (e.hidden or quiet) else "",
                                    "small": SHAPES[e.shape][1] if mine else None,
                                    "misses": misses(past, e) if mine and not posted else None,
                                    "kept": e.kept if show else None} for e in es.get(p.id, [])]}
            if show:
                person |= {"note": "" if quiet else p.note, "replies": [] if quiet else rs.get(p.id, []), "cheered": me.id in cs.get(p.id, []),
                           "cheers": [names[i] for i in cs.get(p.id, [])]}
            people.append(person)
            if p.buddy_id == me.id:
                watcher = {"name": names[p.member_id], "nudge": p.nudge}
        mine = next((p for p in ps if p.member_id == me.id), None)
        total = sum(len(x["promises"]) for x in people)
        return {
            "sunday": r.sunday.isoformat(), "unlocked": unlocked, "in": mine is not None,
            "posted": bool(mine and mine.posted_at), "total": total, "target": target(total),
            "kept": sum(q["kept"] is True for x in people for q in x["promises"]) if unlocked else None,
            "people": people, "watcher": watcher,
            "buddy": {"id": mine.buddy_id, "nudge": mine.nudge, "streak": pair_streak(c, me.id, mine.buddy_id, r)} if mine and mine.buddy_id else None,
        }

    def pair_streak(c, a, b, r):
        """How many times in a row these two both posted when they were buddies, whichever of them was checking on the other."""
        one, two = posts.alias(), posts.alias()
        rows = c.execute(select(rounds.c.id, one.c.posted_at, two.c.posted_at).select_from(rounds)
                         .join(one, and_(one.c.round_id == rounds.c.id, one.c.member_id == a))
                         .join(two, and_(two.c.round_id == rounds.c.id, two.c.member_id == b))
                         .where((one.c.buddy_id == b) | (two.c.buddy_id == a)).order_by(rounds.c.sunday.desc())).all()
        run = 0
        for rid, mine, theirs in rows:
            if mine and theirs:
                run += 1
            elif rid != r.id:  # this week is still open
                break
        return run

    def badges(c, me):
        mine = c.execute(select(posts, rounds.c.sunday).join(rounds, rounds.c.id == posts.c.round_id)
                         .where(posts.c.member_id == me.id).order_by(rounds.c.sunday)).all()
        kept = set(c.scalars(select(entries.c.kept).join(posts, posts.c.id == entries.c.post_id)
                             .where(posts.c.member_id == me.id, entries.c.kept.is_not(None)).distinct()))
        theirs = posts.alias()
        helped = c.execute(select(posts.c.id).join(theirs, and_(theirs.c.round_id == posts.c.round_id, theirs.c.member_id == posts.c.buddy_id))
                           .where(posts.c.member_id == me.id, theirs.c.posted_at > posts.c.nudged_at).limit(1)).first()
        dared = c.execute(select(dares.c.id).where(dares.c.to_id == me.id, dares.c.status == "done").limit(1)).first()
        back = any(a.posted_at is None and b.posted_at is not None for a, b in zip(mine, mine[1:]))
        row = sum(1 for _ in mine)
        steady = any(all(p.posted_at for p in mine[i:i + 4]) for i in range(row - 3))
        return {"leaf": True in kept, "honest": False in kept, "buddy": bool(helped), "dare": bool(dared), "back": back, "steady": steady}

    # Goals

    @app.post("/api/goals")
    def add_goal(body: NewGoal, me=Me, c=Conn):
        n = c.scalar(select(func.count()).select_from(goals).where(goals.c.member_id == me.id, goals.c.status != "dropped"))
        if n >= MAX_GOALS:
            raise HTTPException(409, "Three resolutions is the limit. Remove one first.")
        shape = shape_of(body.text)
        return {"id": c.execute(goals.insert().values(
            member_id=me.id, text=body.text, shape=shape, weekly=body.weekly or SHAPES[shape][0],
            created_on=today(group_of(c, me).tz))).inserted_primary_key[0]}

    @app.patch("/api/goals/{goal_id}")
    def edit_goal(goal_id: int, body: GoalEdit, me=Me, c=Conn):
        current_round(c, group_of(c, me))  # lock in this Sunday's promises before they change
        changes = body.model_dump(exclude_none=True)
        if changes and not c.execute(goals.update().where(goals.c.id == goal_id, goals.c.member_id == me.id,
                                                          goals.c.status != "dropped").values(**changes)).rowcount:
            raise HTTPException(404, "That resolution is gone")
        return {"ok": True}

    @app.post("/api/break")
    def take_a_break(body: Break, me=Me, c=Conn):
        """Pause every resolution at once, or pick them all up again."""
        current_round(c, group_of(c, me))
        was, now_ = ("active", "paused") if body.on else ("paused", "active")
        c.execute(goals.update().where(goals.c.member_id == me.id, goals.c.status == was).values(status=now_))
        return {"ok": True}

    # Sunday

    @app.post("/api/checkin")
    def check_in(body: CheckIn, me=Me, c=Conn):
        p = my_post(c, me)
        if not p:
            raise HTTPException(409, "You have nothing to report this week")
        es = {e.id: e for e in c.execute(select(entries).where(entries.c.post_id == p.id))}
        if sorted(a.entry for a in body.answers) != sorted(es):
            raise HTTPException(422, "Answer every promise first")
        if any(not a.kept and not a.plan for a in body.answers):
            raise HTTPException(422, "Choose what happens next for each promise you missed")
        if not c.execute(posts.update().where(posts.c.id == p.id, posts.c.posted_at.is_(None))
                         .values(posted_at=stamp(), note=body.note)).rowcount:
            raise HTTPException(409, "You already posted this week")
        for a in body.answers:
            c.execute(entries.update().where(entries.c.id == a.entry).values(kept=a.kept))
            goal = goals.update().where(goals.c.id == es[a.entry].goal_id, goals.c.status != "dropped")
            if a.kept or a.plan == "same":
                continue
            if a.plan == "shrink":
                if not a.weekly:
                    raise HTTPException(422, "Write the smaller promise")
                c.execute(goal.values(weekly=a.weekly))
            else:
                c.execute(goal.values(status={"pause": "paused", "drop": "dropped"}[a.plan]))
        return {"ok": True}

    @app.post("/api/nudge")
    def nudge(body: Nudge, me=Me, c=Conn):
        p = my_post(c, me)
        if not p or not p.buddy_id or p.buddy_id in apart_from(c, me):
            raise HTTPException(409, "You don't have a buddy this week")
        c.execute(posts.update().where(posts.c.id == p.id).values(nudge=body.text, nudged_at=stamp()))
        return {"ok": True}

    @app.post("/api/boost")
    def boost(body: Boost, me=Me, c=Conn):
        g = group_of(c, me)
        friend(c, me, body.to)
        r = current_round(c, g)
        if r and r.sunday == today(g.tz):
            raise HTTPException(409, "It's Sunday. Cheer their update instead.")
        try:
            with c.begin_nested():
                c.execute(boosts.insert().values(group_id=g.id, from_id=me.id, to_id=body.to,
                                                 sunday=r.sunday + timedelta(days=7) if r else g.first_sunday))
        except IntegrityError:
            pass  # already sent this week
        return {"ok": True}

    @app.post("/api/cheer")
    def cheer(body: Cheer, me=Me, c=Conn):
        p = visible_post(c, me, body.post)
        if p.member_id == me.id:
            raise HTTPException(409, "You can't cheer yourself")
        if body.on:
            try:
                with c.begin_nested():
                    c.execute(cheers.insert().values(post_id=p.id, member_id=me.id))
            except IntegrityError:
                pass  # already cheered
        else:
            c.execute(cheers.delete().where(cheers.c.post_id == p.id, cheers.c.member_id == me.id))
        return {"ok": True}

    @app.post("/api/reply")
    def reply(body: Reply, me=Me, c=Conn):
        p = visible_post(c, me, body.post)
        c.execute(replies.insert().values(post_id=p.id, member_id=me.id, text=body.text))
        return {"ok": True}

    @app.post("/api/dares")
    def dare(body: NewDare, me=Me, c=Conn):
        friend(c, me, body.to)
        if c.execute(select(dares.c.id).where(dares.c.from_id == me.id, dares.c.to_id == body.to,
                                              dares.c.status.in_(["open", "accepted"]))).first():
            raise HTTPException(409, "They still have a dare from you")
        c.execute(dares.insert().values(group_id=me.group_id, from_id=me.id, to_id=body.to, text=body.text))
        return {"ok": True}

    @app.post("/api/dares/{dare_id}")
    def answer_dare(dare_id: int, body: DareAnswer, me=Me, c=Conn):
        before = "accepted" if body.status == "done" else "open"
        if not c.execute(dares.update().where(dares.c.id == dare_id, dares.c.to_id == me.id, dares.c.status == before)
                         .values(status=body.status)).rowcount:
            raise HTTPException(404, "That dare is gone")
        return {"ok": True}

    # Staying safe

    @app.post("/api/block")
    def block(body: Block, me=Me, c=Conn):
        if body.who == me.id or body.who not in [m.id for m in crew(c, me.group_id)]:
            raise HTTPException(404, "They already left")
        r = current_round(c, group_of(c, me))
        if not body.on:
            c.execute(blocks.delete().where(blocks.c.by_id == me.id, blocks.c.who_id == body.who))
            return {"ok": True}
        try:
            with c.begin_nested():
                c.execute(blocks.insert().values(group_id=me.group_id, by_id=me.id, who_id=body.who))
        except IntegrityError:
            return {"ok": True}  # already blocked
        for a, b in ((me.id, body.who), (body.who, me.id)):
            c.execute(dares.update().where(dares.c.from_id == a, dares.c.to_id == b, dares.c.status.in_(["open", "accepted"])).values(status="passed"))
            if r:
                c.execute(posts.update().where(posts.c.round_id == r.id, posts.c.member_id == a, posts.c.buddy_id == b)
                          .values(buddy_id=None, nudge=None, nudged_at=None))
        return {"ok": True}

    @app.post("/api/report")
    def report(body: Report, me=Me, c=Conn):
        """Saves what the reporter can see of this person's words. Nobody in the group is told."""
        if body.who == me.id or body.who not in [m.id for m in crew(c, me.group_id)]:
            raise HTTPException(404, "They already left")
        clear_old_reports(c)
        if c.scalar(select(func.count()).select_from(reports).where(reports.c.by_id == me.id, reports.c.made_at > stamp() - timedelta(days=1))) >= 20:
            raise HTTPException(429, "That's a lot of reports for one day. Please try again tomorrow.")
        g, now_showing = group_of(c, me), state(me, c)
        who = c.execute(select(members).where(members.c.id == body.who)).one()
        lines = [f"Name: {who.name}"]
        if who.id == g.creator_id:
            lines += [f"Group: {g.name}", f"Stake: {g.stake}"]
        for p in (now_showing["round"] or {"people": []})["people"]:
            if p["id"] == who.id:
                lines += [f"Promise: {q['text']} / {q['weekly']}" for q in p["promises"] if q["weekly"]]
                lines += [f"Check-in: {p['note']}"] if p.get("note") else []
            lines += [f"Reply to {p['name']}: {x['text']}" for x in p.get("replies", []) if x["who"] == who.name]
        watcher = (now_showing["round"] or {}).get("watcher")
        if watcher and watcher["nudge"] and watcher["name"] == who.name:
            lines.append(f"Buddy message: {watcher['nudge']}")
        lines += [f"Dare: {d.text}" for d in c.execute(select(dares).where(dares.c.from_id == who.id, dares.c.to_id == me.id).order_by(dares.c.id.desc()).limit(5))]
        c.execute(reports.insert().values(group_id=g.id, by_id=me.id, member_id=who.id, reason=body.reason, seen="\n".join(lines), made_at=stamp()))
        return {"ok": True}

    def erase(c, member_id):
        """Keep the group's score history, but none of the words of someone who left."""
        theirs = select(posts.c.id).where(posts.c.member_id == member_id)
        c.execute(members.update().where(members.c.id == member_id).values(name="Former member", token_hash=secrets.token_hex(32)))
        c.execute(goals.update().where(goals.c.member_id == member_id).values(text="", weekly="", status="dropped"))
        c.execute(entries.update().where(entries.c.post_id.in_(theirs)).values(text="", weekly=""))
        c.execute(posts.update().where(posts.c.member_id == member_id).values(note="", nudge=None))
        c.execute(replies.delete().where(replies.c.member_id == member_id))
        c.execute(cheers.delete().where(cheers.c.member_id == member_id))
        c.execute(blocks.delete().where((blocks.c.by_id == member_id) | (blocks.c.who_id == member_id)))
        c.execute(boosts.delete().where((boosts.c.from_id == member_id) | (boosts.c.to_id == member_id)))
        c.execute(dares.update().where(dares.c.from_id == member_id).values(text=""))

    @app.delete("/api/members/{member_id}")
    def remove(member_id: int, me=Me, c=Conn):
        g = group_of(c, me)
        if member_id != me.id and me.id != g.creator_id:
            raise HTTPException(403, "Only the person who started the group can do that")
        if member_id not in [m.id for m in crew(c, g.id)]:
            raise HTTPException(404, "They already left")
        remove_member(c, member_id)
        return {"ok": True}

    def remove_member(c, member_id):
        who = c.execute(select(members).where(members.c.id == member_id)).one()
        g = group_of(c, who)
        if not c.execute(members.update().where(members.c.id == member_id, members.c.left_at.is_(None))
                         .values(left_at=stamp())).rowcount:
            raise HTTPException(404, "They already left")
        c.execute(dares.update().where((dares.c.to_id == member_id) | (dares.c.from_id == member_id),
                                       dares.c.status.in_(["open", "accepted"])).values(status="passed"))
        erase(c, member_id)
        r = current_round(c, g)  # someone who left no longer counts against this Sunday
        gone = r and c.execute(select(posts).where(posts.c.round_id == r.id, posts.c.member_id == member_id, posts.c.posted_at.is_(None))).first()
        if gone:
            c.execute(entries.delete().where(entries.c.post_id == gone.id))
            c.execute(posts.update().where(posts.c.round_id == r.id, posts.c.buddy_id == member_id).values(buddy_id=None))
            c.execute(posts.delete().where(posts.c.id == gone.id))
        if member_id == g.creator_id:
            heir = next(iter(crew(c, g.id)), None)
            c.execute(groups.update().where(groups.c.id == g.id).values(creator_id=heir and heir.id))

    app.state.engine, app.state.remove_member = engine, remove_member  # for reports.py

    app.mount("/static", StaticFiles(directory=STATIC), name="static")
    return app


def main():
    import uvicorn
    app = create_app(default_url())
    uvicorn.run(app, host=os.environ.get("HOST", "127.0.0.1"), port=int(os.environ.get("PORT", 8000)),
                access_log=False)


if __name__ == "__main__":
    main()
