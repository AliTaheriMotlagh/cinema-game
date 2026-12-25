#!/bin/bash
# Lets the game walk through its screens and photographs each one when it says it is ready.
#
#     Tools/tour.sh <booted simulator, or "mac"> <RollCredits.app> <folder for the pictures> [short|full|days|own] [en|fa]
set -uo pipefail
device=$1 app=$2 out=$3 flag=-tour language=${5:-en}
case ${4:-short} in full) flag=-fullTour;; days) flag=-dayTour;; own) flag=-ownTour;; esac
id=com.rollcredits.game
mkdir -p "$out"
log="$PWD/$out/tour.log"
: > "$log"

if [ "$device" = mac ]; then
    notes=${TMPDIR:-/tmp}
    rm -f "$notes"/shot-*
    # Tests sign the game with its sandbox, and from in there it would never see the photographer's notes.
    copy=$(mktemp -d)/RollCredits.app
    cp -cR "$app" "$copy" 2> /dev/null || cp -R "$app" "$copy"
    codesign --force --sign - "$copy" 2> /dev/null
    app=$copy
    "$app/Contents/MacOS/RollCredits" -freshStart $flag -language "$language" > "$log" 2> "$log.err" &
    game=$!
    shoot() { screencapture -x -t jpg "$1"; }
    runs() { kill -0 $game 2> /dev/null; }
    stop() { kill $game 2> /dev/null; }
else
    xcrun simctl install "$device" "$app" || exit 1
    # Notes from the last tour would let the game run ahead of the photographer.
    xcrun simctl terminate "$device" "$id" > /dev/null 2>&1
    notes=$(xcrun simctl get_app_container "$device" "$id" data)/tmp
    mkdir -p "$notes"; rm -f "$notes"/shot-*
    xcrun simctl launch --terminate-running-process --stdout="$log" --stderr="$log.err" "$device" "$id" -freshStart $flag -language "$language" > /dev/null || { echo "The game did not launch"; exit 1; }
    shoot() { xcrun simctl io "$device" screenshot --type=jpeg "$1" > /dev/null 2>&1; }
    # Asked for as a whole: grep leaving early would look like a crash.
    runs() { local all; all=$(xcrun simctl spawn "$device" launchctl list 2> /dev/null); case $all in *"$id"* | "") true;; *) false;; esac; }
    stop() { xcrun simctl terminate "$device" "$id" > /dev/null 2>&1; }
fi

seen=0 quiet=$SECONDS state=walking
while [ $state = walking ]; do
    total=$(grep -c "" "$log")
    if [ "$total" -gt "$seen" ]; then
        quiet=$SECONDS
        while IFS= read -r line; do
            case $line in
            "shoot "*)
                name=${line#shoot }
                shoot "$out/$name.jpg" || echo "$name has no picture"
                touch "$notes/shot-$name";;
            "movie "*) cp "${line#movie }" "$out/film.mov";;
            "book /"*) cp "${line#book }" "$out/book.pdf";;
            "tour over"*) state=over;;
            esac
        done < <(sed -n "$((seen + 1)),${total}p" "$log")
        seen=$total
    elif [ $((SECONDS - quiet)) -gt 5 ] && ! runs; then
        state=gone; echo "The game CRASHED after: $(tail -1 "$log")"
    elif [ $((SECONDS - quiet)) -gt 240 ]; then
        state=stuck; echo "The game went quiet after: $(tail -1 "$log")"
    else
        sleep 0.3
    fi
done
echo "$(find "$out" -name "*.jpg" | wc -l | tr -d ' ') pictures"
grep -E "^(voices|mix|problem)" "$log" | sort -u | head -20
grep "^unsaid" "$log" | sort -u | head -60
grep "^frames" "$log" | sed 's/[^0-9 ]//g' | awk '{n++; s+=$1; if (min == "" || $1 < min) min = $1} END {if (n) printf "frames: %.0f a second on average, %d at worst\n", s / n, min}'
echo "graphics memory: $(sed -n 's/^frames.* \([0-9]*\) MB.*/\1/p' "$log" | sort -n | tail -1) MB at most"
stop
[ $state = over ]
