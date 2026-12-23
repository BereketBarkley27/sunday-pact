from datetime import datetime, timedelta, timezone

from test_app import post, state, world  # noqa: F401


def sunday(world, week, month=1, day=3):
    world.time = datetime(2027, month, day, 18, tzinfo=timezone.utc) + timedelta(days=7 * week)


def mine(c):
    return next(p for p in state(c)["round"]["people"] if p["mine"])["promises"]


def kept(c, goal=0):
    return [w["kept"] for w in state(c)["goals"][goal]["year"]]


def test_year_fills_in_week_by_week(world):
    a, b = world.group("Ana", "Ben")
    assert state(a)["year"] == 2027 and kept(a) == [] and state(a)["review"] is None
    sunday(world, 0)
    assert kept(a) == []  # this week is still open
    post(a, True, False)
    assert kept(a) == [True] and kept(a, 1) == [False]
    sunday(world, 2)  # never posted on the 10th
    assert kept(a) == [True, None]
    assert [w["sunday"] for w in state(a)["goals"][0]["year"]] == ["2027-01-03", "2027-01-10"]


def test_year_starts_over_in_january(world):
    a = world.group("Ana")[0]
    sunday(world, 51)
    post(a, True, True)
    assert state(a)["year"] == 2027 and len(kept(a)) == 52
    world.at(2028, 1, 1, 18)
    assert state(a)["year"] == 2027  # still last year's, until its first Sunday
    world.at(2028, 1, 2, 18)
    assert state(a)["year"] == 2028 and kept(a) == []


def test_friends_never_see_my_year(world):
    a, b = world.group("Ana", "Ben")
    sunday(world, 0)
    post(a, False, False)
    sunday(world, 1)
    s = state(b)
    assert all(g["year"] == [{"sunday": "2027-01-03", "kept": None}] for g in s["goals"])
    ana = next(p for p in s["round"]["people"] if p["name"] == "Ana")
    assert all(p["misses"] is None and p["kept"] is None for p in ana["promises"])
    post(b, True, True)
    ana = next(p for p in state(b)["round"]["people"] if p["name"] == "Ana")
    assert all(p["misses"] is None for p in ana["promises"])


def test_monthly_review(world):
    a = world.group("Ana")[0]
    for week, results in enumerate([(True, False), (True, True), None, (False, True), (True, True)]):
        sunday(world, week)
        if results:
            post(a, *results)
        assert state(a)["review"] is None
    sunday(world, 5)  # February 7
    got = state(a)["review"]
    assert got["month"] == "2027-01" and [(g["kept"], g["of"]) for g in got["goals"]] == [(3, 4), (3, 4)]
    post(a, False, False)  # February's first week isn't January's
    a.patch(f"/api/goals/{got['goals'][1]['id']}", json=dict(status="dropped"))
    assert [(g["kept"], g["of"]) for g in state(a)["review"]["goals"]] == [(3, 4)]
    sunday(world, 6)
    assert state(a)["review"] is None


def test_misses_count_the_same_promise_in_a_row(world):
    a = world.group("Ana")[0]
    for week in range(3):
        sunday(world, week)
        assert [p["misses"] for p in mine(a)] == [week, 0]
        post(a, False, True)
    sunday(world, 3)
    assert mine(a)[0]["misses"] == 3
    post(a, False, True, plan="shrink", weekly="Do it once")
    sunday(world, 4)
    assert mine(a)[0]["misses"] == 0  # a new promise is a fresh start
    post(a, False, True)
    sunday(world, 6)  # a week without a post is not a known miss
    assert mine(a)[0]["misses"] == 0


def test_quiet_weeks_and_taking_a_break(world):
    a, b = world.group("Ana", "Ben")
    sunday(world, 0)
    assert state(a)["quiet"] == 0
    sunday(world, 2)
    assert state(a)["quiet"] == 2
    assert a.post("/api/break", json=dict(on=True)).status_code == 200
    assert {g["status"] for g in state(a)["goals"]} == {"paused"} and {g["status"] for g in state(b)["goals"]} == {"active"}
    sunday(world, 3)
    assert not state(a)["round"]["in"] and state(a)["quiet"] == 3
    a.post("/api/break", json=dict(on=False))
    sunday(world, 4)
    assert state(a)["round"]["in"] and state(a)["quiet"] == 0  # back with a clean start
    sunday(world, 5)
    assert state(a)["quiet"] == 1
    post(a, False, False)
    assert state(a)["quiet"] == 0


def test_a_break_leaves_dropped_resolutions_alone(world):
    a = world.group("Ana")[0]
    first = state(a)["goals"][0]["id"]
    a.patch(f"/api/goals/{first}", json=dict(status="dropped"))
    a.post("/api/break", json=dict(on=True)), a.post("/api/break", json=dict(on=False))
    assert [g["status"] for g in state(a)["goals"]] == ["active"]
