import os
from datetime import datetime, timedelta, timezone

import pytest
from fastapi.testclient import TestClient

from app import create_app
from db import connect, meta

URL = os.environ.get("TEST_DATABASE_URL")


class World:
    def __init__(self, url):
        if URL:
            meta.drop_all(connect(url))
        self.time = datetime(2026, 12, 28, 18, tzinfo=timezone.utc)
        self.app = create_app(url, now=lambda: self.time)

    def at(self, *when):
        self.time = datetime(*when, tzinfo=timezone.utc)

    def client(self):
        return TestClient(self.app)

    def enter(self, path, **body):
        c = self.client()
        r = c.post(path, json=body)
        assert r.status_code == 200, r.text
        c.headers["Authorization"] = "Bearer " + r.json()["token"]
        return c

    def group(self, *names, goals=("Work out every week", "Launch my portfolio")):
        first = self.enter("/api/groups", name=names[0], group="Us", stake="Karaoke", first_sunday="2027-01-03", tz="America/New_York")
        code = state(first)["group"]["invite"].split("/")[-1]
        out = [first] + [self.enter("/api/join", code=code, name=n) for n in names[1:]]
        for c in out:
            for g in goals:
                assert c.post("/api/goals", json=dict(text=g)).status_code == 200
        return out


@pytest.fixture
def world(tmp_path):
    return World(URL or f"sqlite:///{tmp_path}/t.db")


def state(c):
    r = c.get("/api/state")
    assert r.status_code == 200, r.text
    return r.json()


def post(c, *kept, **more):
    es = [p["entry"] for x in state(c)["round"]["people"] if x["mine"] for p in x["promises"]]
    return c.post("/api/checkin", json=dict(answers=[
        dict(entry=e, kept=k, plan=None if k else "same") | more for e, k in zip(es, kept)], note="Honest note"))


def test_before_first_sunday(world):
    a, b = world.group("Ana", "Ben")
    s = state(a)
    assert s["round"] is None and s["next"] == "2027-01-03" and [m["goals"] for m in s["members"]] == [2, 2]
    assert s["goals"][0]["shape"] == "habit" and s["goals"][1]["shape"] == "project"


def test_a_goal_can_bring_its_own_promise(world):
    a = world.group("Ana", goals=())[0]
    assert a.post("/api/goals", json=dict(text="Read more", weekly="  Ten pages  ")).status_code == 200
    assert a.post("/api/goals", json=dict(text="Read more", weekly=" ")).status_code == 422
    assert a.post("/api/goals", json=dict(text="Read more", weekly="x" * 81)).status_code == 422
    assert a.post("/api/goals", json=dict(text="Run every week")).status_code == 200
    assert [g["weekly"] for g in state(a)["goals"]] == ["Ten pages", "Do it 3 times"]


def test_asking_again_never_makes_a_second_account(world):
    key, other = "a" * 43, "b" * 43
    new = dict(name="Ana", group="Us", first_sunday="2027-01-03", tz="America/New_York")
    a = world.enter("/api/groups", **new, key=key)
    assert a.headers["Authorization"] == "Bearer " + key
    again = world.enter("/api/groups", **new, key=key)
    code = state(a)["group"]["invite"].split("/")[-1]
    assert state(again)["me"]["id"] == state(a)["me"]["id"]
    for _ in range(2):
        world.enter("/api/join", code=code, name="Ben", key=other)
    assert [m["name"] for m in state(a)["members"]] == ["Ana", "Ben"]
    x = world.group("Xia")[0]
    theirs = state(x)["group"]["invite"].split("/")[-1]
    assert world.client().post("/api/join", json=dict(code=theirs, name="Ana", key=key)).status_code == 409
    assert world.client().post("/api/join", json=dict(code=code, name="Cy", key="short")).status_code == 422


def test_sunday_opens_in_the_groups_time_zone(world):
    a, _ = world.group("Ana", "Ben")
    world.at(2027, 1, 3, 4, 30)  # still Saturday in New York
    assert state(a)["round"] is None
    world.at(2027, 1, 3, 5, 30)
    assert state(a)["round"]["sunday"] == "2027-01-03"


def test_results_stay_hidden_until_you_post(world):
    a, b = world.group("Ana", "Ben")
    world.at(2027, 1, 3, 18)
    assert post(a, True, False).status_code == 200
    r = state(b)["round"]
    ana = r["people"][0]
    assert ana["posted"] and not ana["open"] and r["kept"] is None and "note" not in ana
    assert all(p["kept"] is None for p in ana["promises"])
    assert state(b)["streak"] == []
    assert b.post("/api/cheer", json=dict(post=ana["post"], on=True)).status_code == 404
    post(b, True, True)
    r = state(b)["round"]
    assert r["kept"] == 3 and r["target"] == 3 and r["people"][0]["note"] == "Honest note"
    assert state(b)["streak"] == [{"sunday": "2027-01-03", "bloom": True}]
    assert b.post("/api/cheer", json=dict(post=ana["post"], on=True)).status_code == 200
    assert b.post("/api/cheer", json=dict(post=ana["post"], on=True)).status_code == 200
    assert b.post("/api/reply", json=dict(post=ana["post"], text="Nice")).status_code == 200
    ana = state(a)["round"]["people"][0]
    assert ana["cheers"] == ["Ben"] and ana["replies"] == [{"who": "Ben", "text": "Nice"}]


def test_an_open_week_does_not_break_the_streak(world):
    a, b = world.group("Ana", "Ben")
    world.at(2027, 1, 3, 18)
    post(a, True, True), post(b, True, True)
    first = {"sunday": "2027-01-03", "bloom": True}
    assert state(a)["streak"] == [first]
    world.at(2027, 1, 10, 18)
    post(a, True, True)
    assert state(a)["streak"] == [first]  # Ben could still make it bloom
    post(b, False, False)
    assert state(a)["streak"] == [first, {"sunday": "2027-01-10", "bloom": False}]  # everyone posted, so it is decided
    world.at(2027, 1, 17, 18)
    post(a, True, True)
    world.at(2027, 1, 24, 18)  # Ben never posted, and the week is over
    assert [w["bloom"] for w in state(a)["streak"]] == [True, False, False]


def test_private_goal_hides_words_not_result(world):
    a, b = world.group("Ana", "Ben")
    a.patch(f"/api/goals/{state(a)['goals'][0]['id']}", json=dict(hidden=True))
    world.at(2027, 1, 3, 18)
    post(a, True, False), post(b, True, True)
    p = state(b)["round"]["people"][0]["promises"][0]
    assert p == {"entry": None, "text": "Private promise", "weekly": "", "small": None, "misses": None, "kept": True}
    assert "Work out" not in str(state(b)["round"]["people"][0])


def test_checkin_rules_and_plans(world):
    a, _ = world.group("Ana", "Ben")
    world.at(2027, 1, 3, 18)
    es = [p["entry"] for p in state(a)["round"]["people"][0]["promises"]]
    send = lambda *x: a.post("/api/checkin", json=dict(answers=list(x))).status_code
    assert send(dict(entry=es[0], kept=True)) == 422
    assert send(dict(entry=es[0], kept=True), dict(entry=es[1], kept=False)) == 422
    assert send(dict(entry=es[0], kept=False, plan="shrink"), dict(entry=es[1], kept=True)) == 422
    assert not state(a)["round"]["posted"]  # a refused check-in saves nothing
    assert send(dict(entry=es[0], kept=False, plan="shrink", weekly="Do it once"), dict(entry=es[1], kept=False, plan="pause")) == 200
    assert send(dict(entry=es[0], kept=True), dict(entry=es[1], kept=True)) == 409
    s = state(a)
    assert [(g["weekly"], g["status"]) for g in s["goals"]] == [("Do it once", "active"), ("One hour on the next step", "paused")]
    assert s["round"]["people"][0]["promises"][0]["weekly"] == "Do it 3 times"  # history is unchanged
    world.at(2027, 1, 10, 18)
    assert [p["weekly"] for p in state(a)["round"]["people"][0]["promises"]] == ["Do it once"]


def test_buddies_rotate_and_nudge_earns_badge(world):
    cs = world.group("Ana", "Ben", "Cy")
    seen = []
    for week in range(2):
        world.at(2027, 1, 3 + 7 * week, 18)
        ids = [state(c)["round"]["buddy"]["id"] for c in cs]
        assert len(set(ids)) == 3 and all(i != state(c)["me"]["id"] for i, c in zip(ids, cs))
        seen.append(ids)
    assert seen[0] != seen[1]
    a = cs[0]
    assert a.post("/api/nudge", json=dict(text="You ok?")).status_code == 200
    buddy = next(c for c in cs if state(c)["me"]["id"] == seen[1][0])
    assert state(buddy)["round"]["watcher"] == {"name": "Ana", "nudge": "You ok?"}
    world.time += timedelta(minutes=5)
    assert not state(a)["badges"]["buddy"]
    post(buddy, True, False)
    assert state(a)["badges"]["buddy"]
    assert state(buddy)["badges"] == dict(leaf=True, honest=True, buddy=False, dare=False, back=True, steady=False)


def test_missed_weeks_are_filled_in_and_late_joiners_wait(world):
    a, b = world.group("Ana", "Ben")
    world.at(2027, 1, 19, 18)  # nobody opened the app for two Sundays
    s = state(a)
    assert s["round"]["sunday"] == "2027-01-17" and [x["bloom"] for x in s["streak"]] == [False, False]
    c = world.enter("/api/join", code=s["group"]["invite"].split("/")[-1], name="Cy")
    c.post("/api/goals", json=dict(text="Read"))
    assert state(c)["round"]["in"] is False
    world.at(2027, 1, 24, 18)
    assert state(c)["round"]["in"] is True


def test_dares(world):
    a, b = world.group("Ana", "Ben")
    ben = state(b)["me"]["id"]
    assert a.post("/api/dares", json=dict(to=ben, text="Cold plunge")).status_code == 200
    assert a.post("/api/dares", json=dict(to=ben, text="Again")).status_code == 409
    d = state(b)["dares"][0]
    assert a.post(f"/api/dares/{d['id']}", json=dict(status="accepted")).status_code == 404
    assert b.post(f"/api/dares/{d['id']}", json=dict(status="done")).status_code == 404
    assert b.post(f"/api/dares/{d['id']}", json=dict(status="accepted")).status_code == 200
    assert b.post(f"/api/dares/{d['id']}", json=dict(status="done")).status_code == 200
    assert state(b)["badges"]["dare"]


def test_groups_cannot_see_or_touch_each_other(world):
    a, _ = world.group("Ana", "Ben")
    x, _ = world.group("Xia", "Yan")
    world.at(2027, 1, 3, 18)
    post(a, True, True), post(x, True, True)
    p = state(a)["round"]["people"][0]["post"]
    assert "Ana" not in str(state(x))
    assert x.post("/api/reply", json=dict(post=p, text="hi")).status_code == 404
    assert x.post("/api/dares", json=dict(to=state(a)["me"]["id"], text="hi")).status_code == 404
    assert x.patch(f"/api/goals/{state(a)['goals'][0]['id']}", json=dict(weekly="hacked")).status_code == 404
    assert x.delete(f"/api/members/{state(a)['me']['id']}").status_code == 404


def test_leaving_and_removing(world):
    a, b, c = world.group("Ana", "Ben", "Cy")
    world.at(2027, 1, 3, 18)
    cy = state(c)["me"]["id"]
    assert b.delete(f"/api/members/{cy}").status_code == 403
    assert a.delete(f"/api/members/{cy}").status_code == 200
    assert c.get("/api/state").status_code == 401
    assert state(a)["round"]["total"] == 4
    assert a.delete(f"/api/members/{state(a)['me']['id']}").status_code == 200
    assert state(b)["me"]["creator"]


def test_leaving_erases_your_words(world):
    a, b = world.group("Ana", "Ben")
    world.at(2027, 1, 3, 18)
    post(a, True, True), post(b, True, True)
    b.post("/api/reply", json=dict(post=state(b)["round"]["people"][0]["post"], text="From Ben"))
    assert "From Ben" in str(state(a))
    b.delete(f"/api/members/{state(b)['me']['id']}")
    seen = str(state(a))
    assert "From Ben" not in seen and "Honest note" in seen and seen.count("Honest note") == 1 and "Ben" not in seen
    assert state(a)["round"]["total"] == 4


def test_limits_and_tokens(world):
    a, b = world.group("Ana", "Ben")
    assert world.client().get("/api/state").status_code == 401
    assert world.client().get("/api/state", headers={"Authorization": "Bearer nope"}).status_code == 401
    code = state(a)["group"]["invite"].split("/")[-1]
    assert world.client().post("/api/join", json=dict(code=code, name="ben")).status_code == 409
    assert a.post("/api/goals", json=dict(text="Third")).status_code == 200
    assert a.post("/api/goals", json=dict(text="Fourth")).status_code == 409
