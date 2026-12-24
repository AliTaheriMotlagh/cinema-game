#!/bin/bash
# Lets the game walk through its screens on a booted simulator and photographs each one when it says it is ready.
#
#     Tools/tour.sh <simulator name or id> <RollCredits.app> <folder for the pictures> [full]
set -uo pipefail
device=$1 app=$2 out=$3 flag=-tour
[ "${4:-short}" = full ] && flag=-fullTour
id=com.rollcredits.game
mkdir -p "$out"
xcrun simctl install "$device" "$app" || exit 1
log="$PWD/$out/tour.log"
: > "$log"
xcrun simctl launch --terminate-running-process --stdout="$log" --stderr="$log.err" "$device" "$id" -freshStart $flag || { echo "The game did not launch"; exit 1; }

notes=$(xcrun simctl get_app_container "$device" "$id" data)/tmp
mkdir -p "$notes"

seen=0 quiet=0
while [ $quiet -lt 150 ]; do
    total=$(grep -c "" "$log")
    if [ "$total" -gt "$seen" ]; then
        quiet=0
        while IFS= read -r line; do
            case $line in
            "shoot "*)
                name=${line#shoot }
                xcrun simctl io "$device" screenshot --type=jpeg "$out/$name.jpg" > /dev/null 2>&1 || echo "$name has no picture"
                touch "$notes/shot-$name";;
            "tour over"*) quiet=1000;;
            esac
        done < <(sed -n "$((seen + 1)),${total}p" "$log")
        seen=$total
    else
        sleep 0.4; quiet=$((quiet + 1))
        # Asked for as a whole: grep leaving early would look like a crash.
        running=$(xcrun simctl spawn "$device" launchctl list 2> /dev/null)
        case $running in *"$id"* | "") ;; *) echo "The game CRASHED after: $(tail -1 "$log")"; break;; esac
    fi
done
[ $quiet -ge 150 ] && [ $quiet -lt 1000 ] && echo "The game went quiet after: $(tail -1 "$log")"
echo "$(ls "$out" | grep -c jpg) pictures"
grep -E "^(voices|mix|problem)" "$log" | sort -u | head -20
grep "^frames" "$log" | sed 's/[^0-9 ]//g' | awk '{n++; s+=$1; if (min == "" || $1 < min) min = $1} END {if (n) printf "frames: %.0f a second on average, %d at worst\n", s / n, min}'
xcrun simctl terminate "$device" "$id" > /dev/null 2>&1
exit 0
