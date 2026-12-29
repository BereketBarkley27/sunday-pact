# New Year, New Me

An iPhone and Mac app for keeping New Year's resolutions with friends. Everyone promises something small each week. On Sunday you post how it went, and only then see how your friends did. Every kept promise grows a leaf on the group's tree.

- `ios/` is the SwiftUI app (iOS 17+ and macOS 14+, one target for both). Open `ios/SundayPact.xcodeproj` in Xcode 16 or later.
- `docs/` holds the public pages: the privacy policy and the group rules.
- `server/` is the first version's Python API. The app no longer uses it. It stays because the rules in the app are checked against it.

## How sharing works

There is no server. Groups are kept in the app's own iCloud storage (the CloudKit public database), so they use nobody's iCloud plan. Anyone signed in to iCloud could ask for those records, so each phone encrypts them first, with a key that is only in the invite link (`GroupKey.swift`). iCloud lets only the person who made a record change it. Each phone writes only its own person's record, and works out the rest (buddies, the tree, streaks, badges) by the same rules, in `ios/SundayPact/Rules.swift`.

Everyone in a group has the key to all of it. "Hidden until you post" is kept by the app, not by a lock.

## iPhone and Mac

Both run the same screens. `Device.swift` holds what differs, and `MacApp.swift` is the Mac's window, menus and menu bar card. `Tour.swift` shows a new person around that window, and `Checklist.swift` is the short list on Today that follows it. The Mac finds the group by itself, because the group's key is in iCloud Keychain. Marked days and goal plans are private, so they go through the person's own iCloud instead (`Linked.swift`). Each device writes only its own copy, and `Ledger.swift` puts them together so the last change to each day or field wins.

## Try it

Run the app from Xcode with the launch arguments `-demo sunday -finishedSetup YES` (Product > Scheme > Edit Scheme > Run > Arguments). That opens a made-up group in memory, with no iCloud. Other stages: `before`, `posted`, `bloom`, `midweek`, `april`, `review`, `away`. `-demo none` starts at the welcome screen.

`ios/screenshots.sh` takes a picture of each main screen on iPhone, and `ios/mac-screenshots.sh` on the Mac.

## Check the rules

```bash
mkdir -p build
swiftc ios/SundayPact/{Models,Records,Words,Rules,GroupKey,DayMarks,GoalPlan,Ledger}.swift ios/Tests/Rules/main.swift -o build/rules && build/rules
swiftc ios/SundayPact/ReminderPlan.swift ios/Tests/Reminders/main.swift -o build/plan && build/plan
```

To replay made-up histories through the old server and the app and compare what everyone sees:

```bash
cd server && python3 -m venv .venv && .venv/bin/pip install -r requirements-dev.txt && cd ..
server/.venv/bin/python -W ignore ios/Tests/Compare/compare.py
```

## Before it goes on real phones

1. In Xcode, choose your team for both targets, `SundayPact` and `SundayPactWidgets`, under Signing & Capabilities. This registers the iCloud container `iCloud.app.sundaypact.ios` and the App Group `group.app.sundaypact.ios`.
2. In CloudKit Console, import `ios/schema.ckdb` into Development, give your own account the `owner` role, then deploy the schema to Production (done on 2026-12-23). Roles are given separately in each environment: once you have started or joined a group in a TestFlight build, give your own account the `owner` role in Production too, or you can't read reports there.
3. Try a group on two phones with two Apple Accounts. The simulator checks everything except iCloud.
4. Put the contact email in `docs/privacy.html` and `docs/rules.html`, read both pages, and turn on GitHub Pages for the `docs` folder. The app links to them there, and invite links open `docs/join.html`.

## Reports

People can report someone from the three dots next to a name. Reports go only to you, the app's owner. In CloudKit Console, open the public database in Production and query `Report`. Nothing alerts you to a new one, so check often.

- The report has the person's iCloud ID for this app. To remove them, create a record of type `Ban` named `ban-` followed by that ID (leave off an ending like `.2`). The next time their app opens, it takes them out of their group and erases their words.
- Delete each report within 90 days. The privacy policy promises it, and nothing does it for you.
