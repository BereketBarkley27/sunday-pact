#!/bin/bash
# On a Mac: builds the app, runs it in the simulator with the sample group, and saves a picture of each main screen in shots/.
# Optional: PHONE=<simulator id> picks the simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p shots build
xcodebuild -quiet -project ios/SundayPact.xcodeproj -scheme SundayPact -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build build
phone=${PHONE:-$(xcrun simctl list devices available -j | python3 -c "
import json, sys
phones = [d for r, ds in reversed(json.load(sys.stdin)['devices'].items()) if 'iOS' in r for d in ds if d['name'].startswith('iPhone')]
print(next((d for d in phones if d['state'] == 'Booted'), phones[0])['udid'])")}
xcrun simctl bootstatus "$phone" -b >/dev/null  # starts it unless it is already open
xcrun simctl install "$phone" build/Build/Products/Debug-iphonesimulator/SundayPact.app
shoot() {  # name, sample stage, tab, extra launch arguments
  local args=(-demo "$2" -badges off -look light -startTab "$3")
  [ "$2" = none ] || args+=(-finishedSetup YES)
  xcrun simctl launch --terminate-running-process "$phone" app.sundaypact.ios "${args[@]}" "${@:4}" >/dev/null
  sleep 3.2  # the app takes a moment to open, and the tree to grow
  xcrun simctl io "$phone" screenshot "shots/$1.png" >/dev/null
}
shoot 0-warmup none today
shoot 1-welcome none today
shoot 2-before before today
shoot 3-sunday sunday today
shoot 4-midweek midweek today
shoot 5-dare bloom today
shoot 6-bloom bloom tree
shoot 7-hidden sunday tree
shoot 8-past april tree -open past
shoot 9-friends midweek friends
shoot 10-buddy bloom friends -open buddy
shoot 11-friend bloom friends -open friend
shoot 12-you april you
shoot 13-goal april you -open goal
shoot 30-card april you -open card
shoot 31-season april you -open season
shoot 32-habit april you -open habit
shoot 33-small april you -open small
shoot 34-dark-goal april you -open goal -look dark
shoot 14-review review today -reviewed none
shoot 15-away away today
shoot 16-settings bloom you -open settings
shoot 17-group bloom tree -open group
shoot 18-tree bloom tree -open tree
shoot 19-checkin sunday today -open checkin
for part in 0 1 2 3; do shoot "19-practice-$part" none today -practiced NO -onboardingStep practice -practicePart $part; done
shoot 20-resolution none today -onboardingStep resolution
shoot 21-promise none today -onboardingStep promise
shoot 22-start none today -onboardingStep group
shoot 23-join none today -onboardingStep join -onboardingInvite 'sundaypact://join#AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'
shoot 24-share before today -finishedSetup NO -onboardingStep share
shoot 25-remind before today -finishedSetup NO -onboardingStep remind
shoot 26-dark-today midweek today -look dark
shoot 27-dark-tree bloom tree -look dark
shoot 28-dark-friends midweek friends -look dark
shoot 29-dark-you april you -look dark
shoot 35-how-it-works bloom you -open practice
rm shots/0-warmup.png
