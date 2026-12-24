#!/bin/bash
# Opens every kind of screen on a booted simulator and photographs it.
#
#     Tools/tour.sh <simulator name or id> <RollCredits.app> <folder for the pictures> [short]
#
# "short" visits one of each kind. Without it every lesson is opened.
set -uo pipefail
device=$1 app=$2 out=$3 length=${4:-full}
id=com.rollcredits.game
mkdir -p "$out"
xcrun simctl install "$device" "$app" || exit 1

# name, seconds to wait, arguments
visit() {
    local name=$1 wait=$2; shift 2
    xcrun simctl launch --terminate-running-process --stdout="$PWD/$out/$name.log" --stderr="$PWD/$out/$name.err" "$device" "$id" -freshStart -log "$@" > /dev/null || { echo "$name did not launch"; return; }
    sleep "$wait"
    xcrun simctl io "$device" screenshot --type=jpeg "$out/$name.jpg" > /dev/null 2>&1 || echo "$name has no picture"
    xcrun simctl spawn "$device" launchctl list 2> /dev/null | grep -q "$id" || echo "$name CRASHED"
    grep -hE "^(frames|voices|mix|problem)" "$out/$name.log" 2> /dev/null | tail -3 | sed "s/^/$name: /"
}

visit 00-title 14
visit 01-crew 3 -openCareer
visit 02-role 3 -openRole dp
visit 03-brief 5 -openLesson op.closeup
if [ "$length" = short ]; then
    lessons="op.closeup dp.nd gf.three pd.palette vx.key cl.balance di.block op.pan fp.rack so.boom gr.dolly ac.clap fo.steps ad.day pr.budget sd.mix cm.score st.fall wr.subtext di.coverage"
else
    lessons=$(grep -v '^#' "$(dirname "$0")/lessons.txt")
fi
for lesson in $lessons; do visit "lesson-$lesson" 6 -openLesson "$lesson" -walkOn; done
visit 10-films 4 -openFilms
visit 11-film 4 -openFilm reel
for job in casting design direction; do visit "job-$job" 9 -openFilm reel -openJob "$job"; done
for job in lighting camera; do visit "job-$job" 45 -openFilm inventory -openJob "$job"; done
for job in editing sound music colour release; do visit "job-$job" 70 -openFilm inventory -openJob "$job"; done
visit 20-premiere 90 -openFilm inventory -openPremiere
xcrun simctl terminate "$device" "$id" > /dev/null 2>&1
exit 0
