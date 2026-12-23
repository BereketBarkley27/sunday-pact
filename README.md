# Sunday Pact

An iPhone app for keeping New Year's resolutions with friends. Everyone promises something small each week. On Sunday you post how it went, and only then see how your friends did. Every kept promise grows a leaf on the group's tree.

- `ios/` is the SwiftUI app (iOS 17+). Open `ios/SundayPact.xcodeproj` in Xcode 16 or later.
- `server/` is the Python API that friends' phones share. It uses SQLite on your computer and Postgres when hosted.

## Try it

Start the demo server, which fills in a made-up group:

```bash
cd server
python3 -m venv .venv && .venv/bin/pip install -r requirements-dev.txt
.venv/bin/python demo.py
```

Then run the app in the simulator from Xcode. To sign in as someone from the demo, add the launch arguments that `demo.py` prints (Product > Scheme > Edit Scheme > Run > Arguments). For an empty server, run `app.py` instead.

Run the server tests with `.venv/bin/pytest`. They also run on Postgres if you set `TEST_DATABASE_URL`, and they **delete everything** in that database.

Reminders are set on each phone, never by the server. The rules for them are in `ReminderPlan.swift`, and you can check them without a phone:

```bash
mkdir -p build && swiftc ios/SundayPact/ReminderPlan.swift ios/Tests/main.swift -o build/plan && build/plan
```

## Before it goes on real phones

1. Host `server/` (it has a Dockerfile) with a Postgres database, and set `DATABASE_URL`.
2. Set `CONTACT_EMAIL` on the server. The privacy policy and group rules (`/privacy`, `/rules`) show it. Read both pages before publishing them.
3. Put the server's `https://` address in the Release `API_BASE_URL` build setting. It is a placeholder now.
4. Choose your team for both targets, `SundayPact` and `SundayPactWidgets`, under Signing & Capabilities. They share the App Group `group.app.sundaypact.ios`. If you change the bundle identifier, change the group in both `.entitlements` files and in `WidgetSnapshot.swift`.

## Reports

People can report someone from the three dots next to a name. Reports go only to you, the app's owner. In `server/`, with `DATABASE_URL` set as on the host:

```bash
.venv/bin/python reports.py            # list open reports
.venv/bin/python reports.py done 3     # close one
.venv/bin/python reports.py remove 3   # remove the person and erase their words
```

Nothing alerts you to a new report yet, so check often. Reports are deleted after about 90 days.
