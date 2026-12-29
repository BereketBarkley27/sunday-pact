#!/bin/bash
# On a Mac: builds the Mac app, opens it with the sample group, and saves a picture of each screen in shots/mac/.
# The windows open behind yours and close by themselves. A pop-up gets its own picture, ending in -popup.
# Optional: names or parts of names to only take those, for example: ios/mac-screenshots.sh today goal
set -euo pipefail
cd "$(dirname "$0")/.."
out=$PWD/shots/mac
mkdir -p "$out"
xcodebuild -quiet -project ios/SundayPact.xcodeproj -scheme SundayPact -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build/mac-dd COMPILER_INDEX_STORE_ENABLE=NO CODE_SIGNING_ALLOWED=NO build
app="$PWD/build/mac-dd/Build/Products/Debug/New Me.app/Contents/MacOS/New Me"
only=("$@")
shoot() {  # name, sample stage, tab, extra launch arguments
  local want=${#only[@]} one
  for one in ${only[@]+"${only[@]}"}; do [[ $1 == *$one* ]] && want=0; done
  [ "$want" = 0 ] || return 0
  local args=(-demo "$2" -badges off -toured YES -checklistHidden YES -look light -startTab "$3" -menuBar NO -ApplePersistenceIgnoreState YES -shot "$out/$1")
  [ "$2" = none ] || args+=(-finishedSetup YES)
  while [ "$(jobs -rp | wc -l)" -ge 4 ]; do sleep 0.2; done
  "$app" "${args[@]}" "${@:4}" >/dev/null 2>&1 &
}
shoot 01-welcome none today
shoot 02-before before today
shoot 02-alone alone friends
shoot 03-sunday sunday today
shoot 04-today midweek today
shoot 04-today-dark midweek today -look dark
shoot 04-today-small midweek today -small YES
shoot 05-dare bloom today
shoot 06-tree bloom tree
shoot 06-tree-dark bloom tree -look dark
shoot 07-hidden sunday tree
shoot 08-past april tree -open past
shoot 09-friends midweek friends
shoot 09-friends-dark midweek friends -look dark
shoot 10-buddy bloom friends -open buddy
shoot 11-friend bloom friends -open friend
shoot 12-you april you
shoot 12-you-dark april you -look dark
shoot 13-goal april you -open goal
shoot 13-goal-dark april you -open goal -look dark
shoot 14-review review today -reviewed none
shoot 15-away away today
shoot 16-settings bloom settings
shoot 16-settings-dark bloom settings -look dark
shoot 17-group bloom tree -open group
shoot 18-explain bloom tree -open tree
shoot 19-checkin sunday today -open checkin
shoot 30-card april you -open card
shoot 31-season april you -open season
shoot 32-habit april you -open habit
shoot 33-tiny april you -open small
shoot 34-add bloom you -open add
shoot 40-menu midweek today -open menu
shoot 40-menu-dark midweek today -open menu -look dark
for stop in 0 1 2 3 4; do shoot "41-tour-$stop" midweek today -toured NO -tourStop "$stop" -after 4.5; done
shoot 41-tour-days-dark midweek today -toured NO -tourStop 1 -after 4.5 -look dark
shoot 42-checklist midweek today -checklistHidden NO -tried "mark tree"
for part in 0 1 2 3; do shoot "50-practice-$part" none today -practiced NO -onboardingStep practice -practicePart $part; done
shoot 51-resolution none today -onboardingStep resolution
shoot 52-promise none today -onboardingStep promise
shoot 53-start none today -onboardingStep group
shoot 54-join none today -onboardingStep join -onboardingInvite 'sundaypact://join#AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'
shoot 55-share before today -finishedSetup NO -onboardingStep share
shoot 56-remind before today -finishedSetup NO -onboardingStep remind
wait
