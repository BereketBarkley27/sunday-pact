#!/bin/bash
# On a Mac: builds the app, runs it in the simulator against the demo server, and saves a picture of each main screen in shots/.
# Optional: PHONE=<simulator id> picks the simulator, PYTHON=<path> the Python (3.11 or later) that runs the demo.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p shots build
xcodebuild -quiet -project ios/SundayPact.xcodeproj -scheme SundayPact -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build build  # signed to run locally, which the keychain needs
token_for() { python3 -c "import json,sys; print(json.load(open('build/tokens.json')).get(sys.argv[1],''))" "$1"; }
if curl -s http://127.0.0.1:8000/healthz >/dev/null; then  # use a demo that is already running, if we have its tokens
  curl -fs -H "Authorization: Bearer $(token_for bloom 2>/dev/null)" http://127.0.0.1:8000/api/state >/dev/null || {
    echo "Port 8000 is taken by a server without a matching build/tokens.json. Stop it, or restart the demo in server/ with: python demo.py ../build/tokens.json" >&2
    exit 1
  }
else
  "${PYTHON:-python3}" -m venv build/venv && build/venv/bin/pip -q install -r server/requirements-dev.txt
  (cd server && exec ../build/venv/bin/python demo.py ../build/tokens.json) & server=$!
  trap 'kill $server' EXIT
  for _ in $(seq 60); do curl -fs http://127.0.0.1:8000/healthz >/dev/null && break; sleep 1; done
fi
phone=${PHONE:-$(xcrun simctl list devices available -j | python3 -c "
import json, sys
phones = [d for r, ds in reversed(json.load(sys.stdin)['devices'].items()) if 'iOS' in r for d in ds if d['name'].startswith('iPhone')]
print(next((d for d in phones if d['state'] == 'Booted'), phones[0])['udid'])")}
xcrun simctl bootstatus "$phone" -b >/dev/null  # starts it unless it is already open
xcrun simctl install "$phone" build/Build/Products/Debug-iphonesimulator/SundayPact.app
shoot() {  # name, demo stage, tab, extra launch arguments
  local token; token=$(token_for "$2")
  local args=(); [ -n "$token" ] && args=(-debugToken "$token" -finishedSetup YES -badges off -look light -startTab "$3")
  args+=("${@:4}")
  xcrun simctl launch --terminate-running-process "$phone" app.sundaypact.ios ${args[@]+"${args[@]}"} >/dev/null
  sleep 3.5  # the app takes a moment to open, and the tree to grow
  xcrun simctl io "$phone" screenshot "shots/$1.png" >/dev/null
}
code=$(curl -fs -H "Authorization: Bearer $(token_for before)" http://127.0.0.1:8000/api/state | python3 -c "import json,sys; print(json.load(sys.stdin)['group']['invite'].split('/')[-1])")
shoot 0-warmup none week
shoot 1-welcome none week
shoot 2-before before week
shoot 3-sunday sunday week
shoot 4-posted posted week
shoot 5-buddy posted buddy
shoot 6-bloom bloom week
shoot 7-me bloom me
shoot 8-resolution none week -onboardingStep resolution
shoot 9-promise none week -onboardingStep promise
shoot 10-group none week -onboardingStep group
shoot 11-join none week -onboardingStep join -onboardingInvite "$code"
shoot 12-share before week -finishedSetup NO -onboardingStep share
shoot 13-remind before week -finishedSetup NO -onboardingStep remind
shoot 14-midweek midweek week
shoot 15-streak midweek buddy
shoot 16-year april me -open goal
shoot 17-review review week -reviewed none
shoot 18-away away week
shoot 19-friend bloom week -open friend
shoot 20-tree bloom week -open tree
shoot 21-group bloom me -open group
shoot 22-settings bloom me -open settings
shoot 23-dark-week bloom week -look dark
shoot 24-dark-me april me -look dark
rm shots/0-warmup.png
