import codecs

import pytest
from sqlalchemy import select

import reports as tool
from app import pair_up
from db import reports
from test_app import post, state, world  # noqa: F401
from words import objectionable

BAD = codecs.decode("snttbg", "rot13")
hide = lambda c, who, on=True: c.post("/api/block", json=dict(who=who, on=on)).status_code
me = lambda c: state(c)["me"]["id"]


def test_the_filter_knows_the_difference():
    for fine in ("Save $5,000", "Run 3 times", "This week was shit, honestly", "Class at 7, then grape juice", "Read Dickens", "Visit Scunthorpe",
                 "Therapist on Monday", "A b c practice", "Cook at home more", "Kill it at the gym", "Pick up a hobby", "Raccoon photos", "Graduate magna cum laude"):
        assert not objectionable(fine), fine
    for bad in (BAD, BAD.upper() + "s!", BAD.replace("a", "@").replace("o", "0"), " ".join(BAD), BAD[0] + BAD[1] * 4 + BAD[2:],
                codecs.decode("xvyy lbhefrys", "rot13"), codecs.decode("X.L.F", "rot13")):
        assert objectionable(bad)


def test_every_place_people_type_is_filtered(world):
    a, b = world.group("Ana", "Ben")
    goal, code = state(a)["goals"][0]["id"], state(a)["group"]["invite"].split("/")[-1]
    group = dict(name="Al", group="Us", stake="", first_sunday="2027-01-03", tz="America/New_York")
    tries = [("POST", "/api/groups", group | {k: BAD}) for k in ("name", "group", "stake")] + [
        ("POST", "/api/join", dict(code=code, name=BAD)), ("POST", "/api/goals", dict(text=BAD)),
        ("PATCH", f"/api/goals/{goal}", dict(weekly=BAD)), ("POST", "/api/dares", dict(to=me(b), text=BAD))]
    world.at(2027, 1, 3, 18)
    post(b, True, True)
    es = [p["entry"] for p in state(a)["round"]["people"][0]["promises"]]
    kept = [dict(entry=e, kept=True) for e in es]
    tries += [("POST", "/api/checkin", dict(answers=kept, note=BAD)), ("POST", "/api/nudge", dict(text=BAD)),
              ("POST", "/api/checkin", dict(answers=[dict(entry=e, kept=False, plan="shrink", weekly=BAD) for e in es])),
              ("POST", "/api/reply", dict(post=1, text=BAD))]
    for method, path, body in tries:
        r = a.request(method, path, json=body)
        assert r.status_code == 422 and "rewrite" in r.json()["detail"], path
    assert not state(a)["round"]["posted"]


def test_blocking_hides_words_both_ways_but_leaves_still_count(world):
    a, b, c = world.group("Ana", "Ben", "Cy")
    ana, ben = me(a), me(b)
    a.post("/api/dares", json=dict(to=ben, text="Sing")), b.post("/api/boost", json=dict(to=ana))
    world.at(2027, 1, 3, 18)
    for x in (a, b, c):
        post(x, True, True)
    ps = {p["name"]: p["post"] for p in state(c)["round"]["people"]}
    a.post("/api/reply", json=dict(post=ps["Cy"], text="From Ana")), b.post("/api/reply", json=dict(post=ps["Cy"], text="From Ben"))
    assert hide(a, ana) == 404 and hide(a, ben) == hide(a, ben) == 200
    for mine, other, words in ((a, "Ben", "From Ben"), (b, "Ana", "From Ana")):
        s = state(mine)
        them = next(p for p in s["round"]["people"] if p["name"] == other)
        assert them["note"] == "" and them["replies"] == [] and all(p["text"] == "Private promise" and p["weekly"] == "" for p in them["promises"])
        assert words not in str(s) and s["dares"] == [] and s["boosts"]["from"] == []
        assert s["round"]["kept"] == 6 and all(p["kept"] for p in them["promises"])  # still on the tree
        assert not s["round"]["buddy"] or s["round"]["buddy"]["id"] not in (ana, ben)
        for path, body in (("cheer", dict(post=ps[other], on=True)), ("reply", dict(post=ps[other], text="hi")), ("dares", dict(to=me(b if mine is a else a), text="hi"))):
            assert mine.post("/api/" + path, json=body).status_code == 404
    assert [m["blocked"] for m in state(a)["members"]] == [False, True, False]
    assert not any(m["blocked"] for m in state(b)["members"])  # Ben isn't told
    assert "From Ana" in str(state(c)) and "From Ben" in str(state(c))
    for week in range(1, 5):
        world.at(2027, 1, 3 + 7 * week, 18)
        assert (state(a)["round"]["buddy"] or {}).get("id") != ben and (state(b)["round"]["buddy"] or {}).get("id") != ana
    hide(a, ben, False)
    post(a, True, True), post(b, True, True)
    assert "Honest note" in str([p for p in state(a)["round"]["people"] if p["name"] == "Ben"])


@pytest.mark.parametrize("n", range(2, 11))
def test_pairing(n):
    ids = list(range(1, n + 1))
    for turn in range(12):
        plain = pair_up(ids, turn, set())
        assert plain == {ids[i]: ids[(i + 1 + turn % (n - 1)) % n] for i in range(n)}
        apart = {frozenset((1, 2))}
        got = pair_up(ids, turn, apart)
        assert all(frozenset(p) not in apart and p[0] != p[1] for p in got.items()) and len(set(got.values())) == len(got)
        assert len(got) == (n if n > 3 else {2: 0, 3: 2}[n])


def test_reports_save_only_what_was_visible_and_stay_private(world, monkeypatch, capsys):
    a, b = world.group("Ana", "Ben")
    b.patch(f"/api/goals/{state(b)['goals'][0]['id']}", json=dict(hidden=True))
    b.post("/api/dares", json=dict(to=me(a), text="Eat a worm"))
    world.at(2027, 1, 3, 18)
    post(b, True, False)
    before = state(b), state(a)
    report = lambda who: a.post("/api/report", json=dict(who=who, reason="hateful")).status_code
    assert report(me(b)) == 200 and report(me(a)) == 404
    assert (state(b), state(a)) == before
    seen = lambda: [r.seen for r in world.app.state.engine.connect().execute(select(reports).order_by(reports.c.id))]
    assert "Name: Ben" in seen()[0] and "Eat a worm" in seen()[0] and "Launch my portfolio" in seen()[0]
    assert "Honest note" not in seen()[0] and "Work out" not in seen()[0]  # hidden from Ana, so not copied
    post(a, True, True)
    report(me(b))
    assert "Honest note" in seen()[1]
    monkeypatch.setattr(tool, "create_app", lambda url: world.app)
    tool.main([])
    assert "#1" in capsys.readouterr().out
    tool.main(["remove", "1"]), tool.main(["done", "2"]), tool.main([])
    assert "No open reports" in capsys.readouterr().out
    assert b.get("/api/state").status_code == 401 and "Honest note" in str(state(a))
    world.at(2027, 5, 2, 18)
    state(a)
    assert seen() == []  # cleared after about 90 days


def test_policy_pages(world, monkeypatch):
    c = world.client()
    assert "not set yet" in c.get("/privacy").text
    monkeypatch.setenv("CONTACT_EMAIL", "hi@example.com")
    for path in ("/privacy", "/rules"):
        assert "mailto:hi@example.com" in c.get(path).text and "{{" not in c.get(path).text
