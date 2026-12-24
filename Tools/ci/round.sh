#!/bin/bash
# One round: takes the newest code from main and does every phase that has not passed yet. See workshop.yml.
round=$1 state=out/state
if [ "$round" = verdict ]; then
    for phase in $PHASES; do [ -f "$state/$phase" ] && echo "✓ $phase" || { echo "✗ $phase"; missing=1; }; done
    exit ${missing:-0}
fi
left=$(for phase in $PHASES; do [ -f "$state/$phase" ] || echo "$phase"; done)
[ -z "$left" ] && { echo "Everything passed."; exit 0; }
[ -f "$state/stop" ] && exit 0
out=out/round-$round; mkdir -p "$out"

# After a failure only a new commit can help.
if [ "$round" != 1 ]; then
    before=$(git rev-parse HEAD)
    for _ in $(seq 1 60); do
        git fetch -q origin main && [ "$(git rev-parse FETCH_HEAD)" != "$before" ] && break
        sleep 10
    done
    if [ "$(git rev-parse FETCH_HEAD)" = "$before" ]; then echo "No new code came."; touch "$state/stop"; exit 0; fi
    git reset -q --hard FETCH_HEAD
fi
git log -1 --format='%h %s' | tee "$out/summary.txt"
xcodegen generate --quiet

say() { echo "$@" | tee -a "$out/summary.txt"; }
passed() { touch "$state/$1"; say "PASS $1 ($((SECONDS - began)) s)"; }
failed() { say "FAIL $1 ($((SECONDS - began)) s)"; }
problems() { grep -E "(error|warning):" "$1" | grep -v "appintentsmetadataprocessor" | sort -u | sed "s|$PWD/||g" | head -${2:-150}; }
build() { # platform name, log, action
    xcodebuild "$3" -project RollCredits.xcodeproj -scheme RollCredits -configuration Release -destination "generic/platform=$1" -derivedDataPath build \
        ARCHS=arm64 ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO -IDEBuildingContinueBuildingAfterErrors=YES -quiet > "$2" 2>&1
}
device() { # first available simulator whose name matches, by preference
    xcrun simctl list devices available -j | python3 -c "
import json, re, sys
found = [(r, d) for r, l in json.load(sys.stdin)['devices'].items() for d in l]
for want in sys.argv[1:]:
    hits = [(r, d) for r, d in found if re.search(want, d['name'])]
    if hits:
        r, d = max(hits, key=lambda h: [int(n) for n in re.findall(r'\d+', h[0].split('.')[-1])]); print(d['udid'] + '|' + d['name'] + ', ' + r.split('.')[-1]); break" "$@"
}
tour() { # phase, products folder, how long, device names
    local phase=$1 products=$2 length=$3; shift 3
    local found=$(device "$@"); local id=${found%%|*}
    say "$phase on ${found#*|}"
    xcrun simctl boot "$id" 2> /dev/null; xcrun simctl bootstatus "$id" > /dev/null
    Tools/tour.sh "$id" "build/Build/Products/$products/RollCredits.app" "$out/$phase" "$length" 2>&1 | tee -a "$out/summary.txt" | tee "$out/$phase.txt"
    xcrun simctl shutdown "$id"
    find "$HOME/Library/Logs/DiagnosticReports" -name "RollCredits*" -newer "$out/summary.txt" -exec cp {} "$out/$phase/" \; 2> /dev/null
    grep -q "CRASHED\|did not launch" "$out/$phase.txt" && return 1 || return 0
}
play() { # phase, device names
    local phase=$1; shift
    local found=$(device "$@"); local id=${found%%|*}
    say "$phase on ${found#*|}"
    xcodebuild test -project RollCredits.xcodeproj -scheme RollCredits -configuration Release -destination "id=$id" -derivedDataPath build -resultBundlePath "out/$round-$phase.xcresult" \
        CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO > "$out/$phase.log" 2>&1
    local result=$?
    grep -E "error:|Test Case .*(passed|failed)|Executed" "$out/$phase.log" | sed "s|$PWD/||g" | tee -a "$out/summary.txt" | tail -30
    xcrun xcresulttool export attachments --path "out/$round-$phase.xcresult" --output-path "$out/$phase" > /dev/null 2>&1
    return $result
}

for phase in $left; do
    began=$SECONDS
    case $phase in
    ios)
        if build "iOS Simulator" "$out/ios.log" build-for-testing; then passed ios; else failed ios; fi
        problems "$out/ios.log" | tee -a "$out/summary.txt"
        [ -f "$state/ios" ] || break;;
    package)
        ( cd Packages/CinemaKit && swift build -c release --build-tests && swift test -c release --skip-build ) > "$out/package.log" 2>&1 && passed package || failed package
        grep -E "error:|✘|recorded an issue|Test run|warning:" "$out/package.log" | sed "s|$PWD/||g" | head -60 | tee -a "$out/summary.txt";;
    mac) build "macOS" "$out/mac.log" build && passed mac || failed mac; problems "$out/mac.log" 60 | tee -a "$out/summary.txt";;
    tv) build "tvOS Simulator" "$out/tv.log" build && passed tv || failed tv; problems "$out/tv.log" 60 | tee -a "$out/summary.txt";;
    vision) build "visionOS Simulator" "$out/vision.log" build && passed vision || failed vision; problems "$out/vision.log" 60 | tee -a "$out/summary.txt";;
    tour-small) tour tour-small Release-iphonesimulator short "iPhone 1[6-9]e" "iPhone SE" "iPhone 1[67]$" && passed "$phase" || failed "$phase";;
    tour-large) tour tour-large Release-iphonesimulator full "iPhone 1[78] Pro Max" "Pro Max" && passed "$phase" || failed "$phase";;
    tour-pad) tour tour-pad Release-iphonesimulator short "iPad Pro 11" "iPad Pro" && passed "$phase" || failed "$phase";;
    tour-tv) tour tour-tv Release-appletvsimulator short "Apple TV 4K" && passed "$phase" || failed "$phase";;
    tour-vision) tour tour-vision Release-xrsimulator short "Vision Pro" && passed "$phase" || failed "$phase";;
    play-small) play play-small "iPhone 1[6-9]e" "iPhone 1[67]$" && passed "$phase" || failed "$phase";;
    play-pad) play play-pad "iPad Pro 11" "iPad Pro" && passed "$phase" || failed "$phase";;
    esac
done
exit 0
