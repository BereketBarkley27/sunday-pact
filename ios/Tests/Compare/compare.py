"""Plays the same random group histories through the Python server and the app's Swift rules, and compares what every person
sees after every step. Needs the server's test requirements:  server/.venv/bin/python ios/Tests/Compare/compare.py [histories] [seed]"""
import hashlib
import inspect
import json
import random
import subprocess
import sys
import tempfile
from collections import Counter
from concurrent.futures import ProcessPoolExecutor
from datetime import datetime, timedelta, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "server"))
from fastapi.testclient import TestClient  # noqa: E402

from app import create_app  # noqa: E402

TEXTS = ["Run every week", "Read more", "Save $500", "Finish my novel", "Stop scrolling", "Zzz"]
SMALL = ["Do it once", "Ten pages", "Do it twice"]


def play(seed):
    rnd, folder = random.Random(seed), tempfile.TemporaryDirectory()
    clock = [datetime(2026, 12, 28, 18, tzinfo=timezone.utc)]
    web = TestClient(create_app(f"sqlite:///{folder.name}/t.db", now=lambda: clock[0]))
    auth, ids, goals, dares, steps, outs, code = [], [], [], [], [], [], None

    def call(i, method, path, **body):
        return web.request(method, path, json=body or None, headers={"Authorization": f"Bearer {auth[i]}"})

    def see(i):
        r = call(i, "GET", "/api/state")
        return r.json() if r.status_code == 200 else None

    def add(op, who=0, **more):
        nonlocal code
        clock[0] += timedelta(seconds=rnd.choice([5, 60, 3600]) if op in ("join", "goal") and len(steps) < 30 else rnd.choice([20, 600, 9000, 40000, 100000, 200000]))
        before = [see(i) for i in range(len(auth))]  # someone opens the app, so the Sunday is under way
        s = dict(t=clock[0].timestamp(), op=op, who=who, **more)
        to = ids[more["to"]] if "to" in more else None
        now = before[who] if before else None
        mine = next((p for p in (now or {}).get("round", None) and now["round"]["people"] or [] if p["mine"]), None)
        def post_of(i):
            return next((p["post"] for b in before if b and b["round"] for p in b["round"]["people"] if p["id"] == ids[i]), 999999)
        if op == "join":
            body = dict(name=more["text"])
            r = (web.post("/api/join", json=body | {"code": code}) if code else
                 web.post("/api/groups", json=body | dict(group="Us", stake="Karaoke", first_sunday="2027-01-03", tz="America/New_York")))
            if r.status_code == 200:
                auth.append(r.json()["token"]); goals.append([])
                st = see(len(auth) - 1); ids.append(st["me"]["id"]); code = code or st["group"]["invite"].split("/")[-1]
        elif op == "goal":
            r = call(who, "POST", "/api/goals", **{k: v for k, v in more.items() if v is not None})
            if r.status_code == 200: goals[who].append(r.json()["id"])
        elif op == "edit":
            r = call(who, "PATCH", f"/api/goals/{goals[who][more['goal']]}", **{k: more[k] for k in ("weekly", "hidden", "status") if more.get(k) is not None})
        elif op == "rest": r = call(who, "POST", "/api/break", on=more["on"])
        elif op == "checkin":
            es = [p["entry"] for p in mine["promises"]] if mine else []
            r = call(who, "POST", "/api/checkin", note=more["note"], answers=[
                dict(entry=e, kept=k, plan=p, weekly=more["weekly"]) for e, k, p in zip(es, more["kept"], more["plans"])])
        elif op == "nudge": r = call(who, "POST", "/api/nudge", text=more["text"])
        elif op == "boost": r = call(who, "POST", "/api/boost", to=to)
        elif op == "cheer": r = call(who, "POST", "/api/cheer", post=post_of(more["to"]), on=more["on"])
        elif op == "reply": r = call(who, "POST", "/api/reply", post=post_of(more["to"]), text=more["text"])
        elif op == "dare":
            r = call(who, "POST", "/api/dares", to=to, text=more["text"])
            if r.status_code == 200:
                dares.append(max(d["id"] for d in see(who)["dares"]))
        elif op == "answer": r = call(who, "POST", f"/api/dares/{dares[more['dare']]}", status=more["status"])
        elif op == "block": r = call(who, "POST", "/api/block", who=to, on=more["on"])
        elif op == "remove": r = call(who, "DELETE", f"/api/members/{to}")
        steps.append(s)
        outs.append(dict(ok=r.status_code == 200, error=r.text, states={str(i): x for i in range(len(auth)) if (x := see(i))}))

    n = rnd.randint(1, 7)
    for i in range(n):
        add("join", text=f"{'ABCDEFGHIJKL'[i]}nn{i}")
        for _ in range(rnd.randint(0, 3)):
            add("goal", len(auth) - 1, text=rnd.choice(TEXTS), weekly=rnd.choice([None, *SMALL]))
    for _ in range(90):
        who, to = rnd.randrange(len(auth)), rnd.randrange(len(auth))
        op = rnd.choices(["checkin", "goal", "edit", "rest", "nudge", "boost", "cheer", "reply", "dare", "answer", "block", "remove", "join"],
                         [38, 4, 8, 2, 8, 8, 9, 7, 6, 8, 3, 1, 2])[0]
        if op == "goal": add(op, who, text=rnd.choice(TEXTS), weekly=rnd.choice([None, *SMALL]))
        elif op == "edit" and goals[who]:
            add(op, who, goal=rnd.randrange(len(goals[who])), weekly=rnd.choice([None, *SMALL]), hidden=rnd.choice([None, None, True, False]),
                status=rnd.choice([None, None, "active", "paused", "dropped"]))
        elif op == "rest": add(op, who, on=rnd.random() < .4)
        elif op == "checkin":
            for w in rnd.sample(range(len(auth)), rnd.randint(1, len(auth))):
                add(op, w, note=rnd.choice(["", f"Note {len(steps)}"]), weekly=rnd.choice(SMALL), kept=[rnd.random() < .65 for _ in range(3)],
                    plans=[rnd.choices(["same", "shrink", "pause", "drop"], [8, 3, 1, 1])[0] for _ in range(3)])
        elif op in ("nudge",): add(op, who, text=f"Hey {len(steps)}")
        elif op == "boost": add(op, who, to=to)
        elif op == "cheer": add(op, who, to=to, on=rnd.random() < .8)
        elif op in ("reply", "dare"): add(op, who, to=to, text=f"Words {len(steps)}")
        elif op == "answer" and dares: add(op, who, dare=rnd.randrange(max(0, len(dares) - 4), len(dares)), status=rnd.choice(["accepted", "accepted", "passed", "done"]))
        elif op == "block": add(op, who, to=to, on=rnd.random() < .6)
        elif op == "remove": add(op, who, to=to)
        elif op == "join" and len(auth) < 12: add(op, text=f"{'ABCDEFGHIJKL'[len(auth)]}nn{len(auth)}")
    return steps, outs, ids, goals, dares


def played(seed):
    """The server's half is slow and rarely changes, so it is kept in build/ until the server or the script does."""
    source = inspect.getsource(play) + "".join((ROOT / "server" / f).read_text("utf-8") for f in ("app.py", "db.py", "words.py"))
    kept = ROOT / "build/compare-cache" / f"{hashlib.sha256(source.encode()).hexdigest()[:12]}-{seed}.json"
    if not kept.exists():
        kept.parent.mkdir(parents=True, exist_ok=True)
        kept.write_text(json.dumps(play(seed)))
    return json.loads(kept.read_text())


def plain(state, people):
    """The same facts, without ids that the two sides make up differently."""
    def walk(x, key=None):
        if isinstance(x, dict):
            return {k: ("made" if k in ("post", "entry", "invite") else walk(v, k)) for k, v in x.items() if v is not None}
        if isinstance(x, list): return [walk(v, key) for v in x]
        return people.get(x, "?") if key in ("id", "sent") else x
    out = walk(state)
    for k in ("goals", "dares"):
        for i, g in enumerate(out[k]): g["id"] = i
    for g in (out.get("review") or {}).get("goals", []): g["id"] = 0
    for s in out["streak"]: s.pop("kept", None), s.pop("total", None)
    return out


def differ(a, b, path=""):
    if isinstance(a, dict) and isinstance(b, dict):
        return next((d for k in sorted(a.keys() | b.keys()) if (d := differ(a.get(k), b.get(k), f"{path}.{k}"))), None)
    if isinstance(a, list) and isinstance(b, list) and len(a) == len(b):
        return next((d for i, (x, y) in enumerate(zip(a, b)) if (d := differ(x, y, f"{path}[{i}]"))), None)
    return None if a == b else f"{path}: server {a!r}, app {b!r}"


if __name__ == "__main__":
    count, seed = (int(x) for x in (sys.argv[1:] + ["24", "1"][len(sys.argv) - 1:]))
    binary = ROOT / "build/compare"
    binary.parent.mkdir(exist_ok=True)
    source = ROOT / "ios/SundayPact"
    subprocess.run(["swiftc", "-O", *(str(source / f"{f}.swift") for f in ("Models", "Records", "Words", "Rules")), str(Path(__file__).with_name("main.swift")), "-o", str(binary)], check=True)
    with ProcessPoolExecutor(4) as pool:
        games = list(pool.map(played, range(seed, seed + count)))
    got = json.loads(subprocess.run([binary], input=json.dumps([g[0] for g in games]), capture_output=True, text=True, check=True).stdout)
    bad, done, seen, tally = 0, 0, 0, Counter()
    for n, ((steps, outs, ids, _, _), mine) in enumerate(zip(games, got)):
        theirs, ours = {x: i for i, x in enumerate(ids)}, {f"p{i:02}": i for i in range(len(ids))}
        for i, (s, a, b) in enumerate(zip(steps, outs, mine)):
            done += 1; tally[s["op"], a["ok"]] += 1
            nothing = s["op"] == "edit" and not any(s[k] is not None for k in ("weekly", "hidden", "status"))  # the server calls this an error
            if not any(x["me"]["creator"] for x in a["states"].values()):  # everyone left, then someone came back: the app picks a new creator
                for x in [*a["states"].values(), *b["states"].values()]: x["me"]["creator"] = False
            problem = None if a["ok"] == b["ok"] or nothing else f"allowed? server {a['ok']} {a['error']}, app {b['ok']} {b['error']}"
            for who in sorted(a["states"].keys() | b["states"].keys()):
                seen += 1
                x, y = a["states"].get(who), b["states"].get(who)
                problem = problem or (differ(plain(x, theirs), plain(y, ours), f"person {who}") if x and y else f"person {who} is signed in on one side only")
            if problem:
                bad += 1
                print(f"history {seed + n}, step {i}: {json.dumps(s)}\n    {problem}")
                break
    print(f"{count} histories, {done} steps, {seen} views compared, {bad} histories differ")
    print("  ".join(f"{op} {tally[op, True]}/{tally[op, True] + tally[op, False]}" for op in sorted({o for o, _ in tally})), "(allowed/tried)")
    sys.exit(bool(bad))
