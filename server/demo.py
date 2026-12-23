"""Runs the server with a made-up group on Sunday, January 3, 2027, and prints a sign-in token for each stage.

Data lives in memory and disappears when this stops.
"""
import json
import os
import sys
import tempfile
from datetime import datetime, timedelta, timezone
from pathlib import Path

import uvicorn
from fastapi.testclient import TestClient

from app import create_app

clock = [datetime(2026, 12, 29, 17, tzinfo=timezone.utc)]
folder = tempfile.TemporaryDirectory()
app = create_app(f"sqlite:///{folder.name}/demo.db", now=lambda: clock[0])
web = TestClient(app)


def call(token, method, path, body=None):
    r = web.request(method, path, json=body, headers={"Authorization": f"Bearer {token}"})
    assert r.status_code == 200, r.text
    return r.json()


def crew(people, first="2027-01-03", tz="America/New_York"):
    tokens, code = {}, None
    for name, goals in people.items():
        path, body = ("/api/join", {"code": code, "name": name}) if code else ("/api/groups", {
            "name": name, "group": "The Sunday crew", "stake": "Post a karaoke video", "first_sunday": first, "tz": tz})
        tokens[name] = call("", "POST", path, body)["token"]
        code = code or call(tokens[name], "GET", "/api/state")["group"]["invite"].split("/")[-1]
        for g in goals:
            call(tokens[name], "POST", "/api/goals", {"text": g})
    return tokens


def post(token, note, *kept):
    mine = next(p for p in call(token, "GET", "/api/state")["round"]["people"] if p["mine"])
    call(token, "POST", "/api/checkin", {"note": note, "answers": [
        {"entry": p["entry"], "kept": k, "plan": None if k else "same"} for p, k in zip(mine["promises"], kept)]})


PEOPLE = {
    "Sam": ["Work out every week", "Launch my portfolio"], "Maya": ["Run every week", "Cook at home more", "Learn Spanish"],
    "Theo": ["Stop scrolling in bed", "Read every night"], "Priya": ["Save $5,000", "Finish my novel"], "Jo": ["Run more often", "Read more"],
}


def midweek():
    """Four Sundays in, on the Monday after: it is already Monday in Auckland when the other stages are on Sunday evening."""
    clock[0] = datetime(2026, 12, 8, 17, tzinfo=timezone.utc)
    t = crew(PEOPLE, "2026-12-13", "Pacific/Auckland")
    for day in (datetime(2026, 12, 13, 5), datetime(2026, 12, 20, 5), datetime(2026, 12, 27, 5), datetime(2027, 1, 3, 5)):
        clock[0] = day.replace(tzinfo=timezone.utc)
        for name, goals in PEOPLE.items():
            post(t[name], "", *[i == 0 or name != "Priya" for i in range(len(goals))])
    clock[0] = datetime(2027, 1, 3, 23, tzinfo=timezone.utc)
    ids = {m["name"]: m["id"] for m in call(t["Sam"], "GET", "/api/state")["members"]}
    for friend in ("Maya", "Theo"):
        call(t[friend], "POST", "/api/boost", {"to": ids["Sam"]})
    call(t["Sam"], "POST", "/api/boost", {"to": ids["Jo"]})
    return t["Sam"]


def april(done):
    """The first Sunday of April: a year taking shape, last month to look back on, and a promise missed twice in a row."""
    clock[0] = datetime(2026, 12, 29, 17, tzinfo=timezone.utc)
    t = crew(PEOPLE)
    for week in range(14 if done else 13):
        clock[0] = datetime(2027, 1, 3, 23, tzinfo=timezone.utc) + timedelta(days=7 * week)
        for i, (name, goals) in enumerate(PEOPLE.items()):
            if name == "Sam" and week == 6:
                continue  # one Sunday slipped by
            post(t[name], "", *([week not in (4, 12), week < 11 and week % 4 != 2] if name == "Sam" else [(week + i + k) % 5 > 0 for k in range(len(goals))]))
    clock[0] = datetime(2027, 4, 4, 23, tzinfo=timezone.utc)
    call(t["Sam"], "GET", "/api/state")
    return t["Sam"]


def away():
    """Sam has been silent for two Sundays."""
    clock[0] = datetime(2026, 12, 29, 17, tzinfo=timezone.utc)
    t = crew(PEOPLE)
    for week in range(3):
        clock[0] = datetime(2027, 1, 3, 23, tzinfo=timezone.utc) + timedelta(days=7 * week)
        for name, goals in PEOPLE.items():
            if name != "Sam":
                post(t[name], "", *[True for _ in goals])
    return t["Sam"]


def stage(level):
    if level in ("april", "review"):
        return april(level == "review")
    if level == "away":
        return away()
    if level == "midweek":
        return midweek()
    clock[0] = datetime(2026, 12, 29, 17, tzinfo=timezone.utc)
    t = crew(PEOPLE, "2027-01-10" if level == "before" else "2027-01-03")
    if level == "before":
        return t["Sam"]
    clock[0] = datetime(2027, 1, 3, 23, tzinfo=timezone.utc)
    post(t["Maya"], "Ran twice and cooked at home. Did not open the Spanish app once.", True, True, False)
    post(t["Theo"], "Phone stayed in the kitchen every night. Weirdly easy.", True, True)
    post(t["Priya"], "Saved the $100. Did not touch my novel.", True, False)
    if level == "sunday":
        return t["Sam"]
    post(t["Sam"], "Gym happened. The portfolio lost to a busy week.", True, False)
    if level == "bloom":
        post(t["Jo"], "Rough week. I almost skipped posting, but I did get one run in.", True, False)
        call(t["Priya"], "POST", "/api/dares", {"to": next(m["id"] for m in call(t["Priya"], "GET", "/api/state")["members"] if m["name"] == "Sam"),
                                                "text": "Finish one promise before Wednesday and send proof"})
    mine = next(p for p in call(t["Sam"], "GET", "/api/state")["round"]["people"] if p["mine"])["post"]
    for friend in ("Maya", "Theo"):
        call(t[friend], "POST", "/api/cheer", {"post": mine, "on": True})
    return t["Sam"]


if __name__ == "__main__":
    tokens = {level: stage(level) for level in ("before", "sunday", "posted", "bloom", "midweek", "april", "review", "away")}
    clock[0] = datetime(2027, 1, 3, 23, tzinfo=timezone.utc)
    if len(sys.argv) > 1:
        Path(sys.argv[1]).write_text(json.dumps(tokens))
    print("Sign in from Xcode with the launch arguments: -debugToken <token> -finishedSetup YES")
    for level, token in tokens.items():
        print(f"{level:8} {token}")
    uvicorn.run(app, port=int(os.environ.get("PORT", 8000)), access_log=False)
