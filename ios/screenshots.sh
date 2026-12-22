#!/bin/bash
# On a Mac: builds the app, runs it in the simulator against the demo server, and saves a picture of each main screen in shots/.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p shots
[ -d build/Build ] || xcodebuild -quiet -project ios/SundayPact.xcodeproj -scheme SundayPact -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
python3 -m venv build/venv && build/venv/bin/pip -q install -r server/requirements-dev.txt
(cd server && exec ../build/venv/bin/python demo.py ../build/tokens.json) & server=$!
trap 'kill $server' EXIT
for _ in $(seq 60); do curl -fs http://127.0.0.1:8000/healthz >/dev/null && break; sleep 1; done
phone=$(xcrun simctl list devices available -j | python3 -c "
import json, sys
print(next(d['udid'] for r, ds in reversed(json.load(sys.stdin)['devices'].items()) if 'iOS' in r for d in ds if d['name'].startswith('iPhone')))")
xcrun simctl boot "$phone" && xcrun simctl bootstatus "$phone" >/dev/null
xcrun simctl install "$phone" build/Build/Products/Debug-iphonesimulator/SundayPact.app
shoot() {  # name, demo stage, tab
  local token; token=$(python3 -c "import json,sys; print(json.load(open('build/tokens.json')).get('$2',''))")
  local args=(); [ -n "$token" ] && args=(-debugToken "$token" -finishedSetup YES -startTab "$3")
  xcrun simctl launch --terminate-running-process "$phone" app.sundaypact.ios ${args[@]+"${args[@]}"} >/dev/null
  sleep 5
  xcrun simctl io "$phone" screenshot "shots/$1.png" >/dev/null
}
shoot 0-warmup none week
shoot 1-welcome none week
shoot 2-before before week
shoot 3-sunday sunday week
shoot 4-posted posted week
shoot 5-buddy posted buddy
shoot 6-bloom bloom week
shoot 7-me bloom me
rm shots/0-warmup.png
