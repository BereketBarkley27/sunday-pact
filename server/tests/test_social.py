from test_app import post, state, world  # noqa: F401


def pair(c):
    r = state(c)["round"]
    return r["buddy"]["id"], r["buddy"]["streak"]


def test_pair_streak_counts_weeks_both_posted(world):
    a, b = world.group("Ana", "Ben")
    world.at(2027, 1, 3, 18)
    post(a, False, False)
    assert pair(a)[1] == 0
    post(b, False, False)  # showing up counts, whatever the result
    assert pair(a)[1] == pair(b)[1] == 1
    world.at(2027, 1, 10, 18)
    assert pair(a)[1] == 1  # an open week does not break it
    post(a, True, True)
    assert pair(a)[1] == 1
    world.at(2027, 1, 17, 18)  # Ben never posted
    assert pair(a)[1] == pair(b)[1] == 0
    post(a, True, True), post(b, True, True)
    assert pair(a)[1] == 1


def test_streak_belongs_to_the_same_two_people(world):
    cs = world.group("Ana", "Ben", "Cy", "Di", "Ed")
    ids = [state(c)["me"]["id"] for c in cs]
    met = {}
    for week in range(5):
        world.time = world.time.replace(year=2027, month=1, day=3 + 7 * week, hour=18)
        before = {i: pair(c) for i, c in zip(ids, cs)}
        for me, (buddy, run) in before.items():
            assert run == met.get(frozenset((me, buddy)), 0)
        for c in cs:
            post(c, True, False)
        for two in {frozenset((me, buddy)) for me, (buddy, _) in before.items()}:
            met[two] = met.get(two, 0) + 1
    assert max(met.values()) > 1


def test_encouragement_between_sundays(world):
    a, b = world.group("Ana", "Ben")
    x, _ = world.group("Xia", "Yan")
    ana, ben = state(a)["me"]["id"], state(b)["me"]["id"]
    send = lambda c, to: c.post("/api/boost", json=dict(to=to)).status_code
    assert send(a, ben) == send(a, ben) == 200  # tapping twice sends one
    assert state(a)["boosts"] == {"open": True, "sent": [ben], "from": []}
    assert state(b)["boosts"] == {"open": True, "sent": [], "from": ["Ana"]}
    assert send(a, ana) == 404
    world.at(2027, 1, 3, 18)
    assert state(b)["boosts"] == {"open": False, "sent": [], "from": ["Ana"]}
    assert send(a, ben) == 409
    world.at(2027, 1, 5, 18)
    assert state(b)["boosts"] == {"open": True, "sent": [], "from": []}  # a new week starts clean
    assert send(b, ana) == 200
    assert send(x, ana) == 404
    b.delete(f"/api/members/{ben}")
    assert state(a)["boosts"]["from"] == []


def test_encouragement_reveals_nothing(world):
    a, b = world.group("Ana", "Ben")
    world.at(2027, 1, 3, 18)
    post(a, True, False)
    world.at(2027, 1, 5, 18)
    a.post("/api/boost", json=dict(to=state(b)["me"]["id"]))
    r = state(b)["round"]
    assert not r["unlocked"] and r["kept"] is None and all(p["kept"] is None for x in r["people"] for p in x["promises"])
