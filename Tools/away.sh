#!/bin/bash
# Goes to another app in the middle of something and comes back, on every heavy screen, and says what the game held before,
# meanwhile and afterwards. A game that was closed on the way would be a new one, with another number.
#
#     Tools/away.sh <booted simulator> <RollCredits.app> <folder for the pictures>
set -uo pipefail
device=$1 app=$2 out=$3
mkdir -p "$out"
id=$(plutil -extract CFBundleIdentifier raw "$app/Info.plist") || exit 1
xcrun simctl install "$device" "$app" || exit 1
good=yes
number() { xcrun simctl spawn "$device" launchctl list 2> /dev/null | awk -v id="$id" 'index($3, id) {print $1}' | head -1; }
shoot() { xcrun simctl io "$device" screenshot --type=jpeg "$out/$1.jpg" > /dev/null 2>&1; }
try() { # name, seconds to get there, arguments
    local name=$1 wait=$2; shift 2
    xcrun simctl terminate "$device" "$id" > /dev/null 2>&1
    local log; log=$(xcrun simctl get_app_container "$device" "$id" data)/tmp/away.log
    : > "$log"
    xcrun simctl launch --terminate-running-process --stdout="$log" --stderr="$log.err" "$device" "$id" -freshStart -hush YES -log "$@" > /dev/null
    sleep "$wait"; shoot "$name-1-before"
    local before; before=$(number)
    xcrun simctl launch "$device" com.apple.Preferences > /dev/null; sleep 6
    xcrun simctl launch "$device" "$id" > /dev/null; sleep 5; shoot "$name-2-after"
    # And twice in a row, as somebody does who copies a code from a message.
    xcrun simctl launch "$device" com.apple.Preferences > /dev/null; sleep 1
    xcrun simctl launch "$device" "$id" > /dev/null; sleep 4
    local after; after=$(number)
    grep -E "^(away|back|problem)" "$log" | sed "s/^/$name: /"
    if [ -z "$before" ] || [ "$before" != "$after" ] || [ "$(grep -c "^back" "$log")" -lt 2 ]; then echo "$name: the game did not stay ($before, then ${after:-nothing})"; good=no; fi
}
try editing 90 -openFilm inventory -openJob editing
try set 60 -openFloor reel1 -walkOn
try lesson 25 -openLesson op.closeup -walkOn
try mix 40 -openLesson sd.mix -walkOn
try voice 25 -openVoice ear
xcrun simctl terminate "$device" "$id" > /dev/null 2>&1
[ $good = yes ]
