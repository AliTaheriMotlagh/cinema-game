#!/bin/bash
# Works through the phases on one Mac. Each round takes the newest code from its branch and does every phase that has not
# passed yet. After a failure it waits for a new commit. Logs and pictures go to the branch workshop-results.
state=out/state
run=${GITHUB_RUN_ID:-local}
branch=${BRANCH:-${GITHUB_REF_NAME:-main}}

# Macs are hard to come by. "[follow next]" in the newest commit sends this one to another branch, with all it has built.
follow=$(git log -1 --format=%B | sed -n 's/.*\[follow \([^]]*\)\].*/\1/p')
if [ -n "$follow" ] && [ "$follow" != "$branch" ] && git fetch -q origin "$follow"; then
    git reset -q --hard FETCH_HEAD
    exec env BRANCH="$follow" "$0"
fi

limit() { # seconds, command: no simulator may keep the Mac waiting
    "${@:2}" & local work=$!
    { sleep "$1"; kill -9 $work; } > /dev/null 2>&1 & local watch=$!
    wait $work; local result=$?
    kill $watch 2> /dev/null; return $result
}
unfinished() { for phase in $PHASES; do [ -f "$state/$phase" ] || echo "$phase"; done; }

publish() { # folder: what somebody has to look at
    [ -n "${GITHUB_TOKEN:-}" ] || return 0
    if [ ! -d results/.git ]; then
        local url="https://x-access-token:$GITHUB_TOKEN@github.com/$GITHUB_REPOSITORY.git"
        git clone -q --depth 1 --single-branch --branch workshop-results "$url" results 2> /dev/null || { git init -q -b workshop-results results && git -C results remote add origin "$url"; }
        git -C results config user.name "workshop"; git -C results config user.email "workshop@users.noreply.github.com"
    fi
    mkdir -p "results/$run"; cp -R "$1" "results/$run/"
    find results -name "*.log" -size +900k -exec sh -c 'tail -c 300000 "$1" > "$1.t" && mv "$1.t" "$1"' _ {} \;
    # A failed run by touch leaves a film of the screen, and GitHub takes nothing over 100 MB, not even together with the rest.
    find results -name "*.mp4" -size +40M -delete
    git -C results add -A && git -C results commit -qm "$run $(basename "$1") [skip ci]"
    # Another Mac may publish at the same moment.
    for _ in 1 2 3 4; do limit 90 git -C results push -q origin workshop-results && return 0; limit 90 git -C results pull -q --rebase origin workshop-results; done
    echo "The results could not be published."
}

work() {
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
make() { # model: a phone that Xcode did not set up
    xcrun simctl list devices available | grep -q "$1 (" && return
    xcrun simctl create "$1" "$1" > /dev/null 2>&1 || say "This Xcode has no $1."
}
wake() { # simulator: a boot that fails would be waited for without end
    local why; why=$(xcrun simctl boot "$1" 2>&1) || say "$why"
    limit 420 xcrun simctl bootstatus "$1" > /dev/null || say "The simulator is not awake after seven minutes."
}
tour() { # phase, products folder, how long, device names
    local phase=$1 products=$2 length=$3; shift 3
    local found=mac; [ "$1" = mac ] || found=$(device "$@"); local id=${found%%|*}
    say "$phase on ${found#*|}"
    [ "$id" = mac ] || wake "$id"
    local over; touch "$state/before-$phase"
    for try in 1 2; do
        Tools/tour.sh "$id" "build/Build/Products/$products/RollCredits.app" "$out/$phase" "$length" "${spoken:-en}" ${switches[@]+"${switches[@]}"} 2>&1 | tee -a "$out/summary.txt" | tee "$out/$phase.txt"
        over=${PIPESTATUS[0]}
        find "$HOME/Library/Logs/DiagnosticReports" -name "RollCredits*" -newer "$state/before-$phase" -exec cp {} "$out/$phase/" \; 2> /dev/null
        # A game that crashed leaves a report. Without one, a simulator that was still waking up has closed it.
        [ "$over" = 0 ] || [ $try = 2 ] || [ "$id" = mac ] || ls "$out/$phase"/*.ips > /dev/null 2>&1 && break
        say "No crash report. Once more, now that the simulator is awake."; sleep 20
    done
    [ "$id" = mac ] || xcrun simctl shutdown "$id"
    [ "$over" = 0 ] && ! grep -q "CRASHED\|no picture\|^problem" "$out/$phase.txt"
}
stand() { # The game keeps a phone on its side. Its upright desk belongs to an iPad, so for one test on the narrowest glass a phone may stand.
    plutil -replace UISupportedInterfaceOrientations -json '["UIInterfaceOrientationPortrait"]' App/Info.plist; rm -f "$state/made-Release-iphonesimulator"
}
play() { # phase, device names or mac
    local phase=$1 target found signing=CODE_SIGNING_ALLOWED=NO only=(); shift
    [[ $phase = try-* ]] && only=("-only-testing:RollCreditsUITests/RollCreditsUITests/${phase#try-}")
    [[ $phase = try-Inside* ]] && phone=${phase#try-} && only=("-only-testing:RollCreditsUITests/InsideUITests/test${phone%-on-pad}")
    [[ $phase = turn-* ]] && only=("-only-testing:RollCreditsUITests/TurningUITests")
    [[ $phase = try-InsideStanding* && $phase != *-on-pad ]] && stand
    if [ "$1" = mac ]; then
        # The test runner of a Mac has to be signed, if only by this machine. That also tries the game in its sandbox.
        target="platform=macOS,arch=arm64" signing=CODE_SIGN_IDENTITY=-; say "$phase on mac"
    else
        found=$(device "$@"); target="id=${found%%|*}"
        say "$phase on ${found#*|}"
        # A simulator that starts for the first time is too slow for the test runner to wait for.
        wake "${found%%|*}"
        # So is the very first start of the game on it: once it took longer than the minute that the runner gives it. So it starts once before anybody counts.
        if [[ $phase != play-tv && $phase != play-vision ]] && [ -d build/Build/Products/Release-iphonesimulator/RollCredits.app ]; then
            limit 180 xcrun simctl install "${found%%|*}" build/Build/Products/Release-iphonesimulator/RollCredits.app && limit 180 xcrun simctl launch "${found%%|*}" com.rollcredits.game > /dev/null && sleep 20
            limit 60 xcrun simctl terminate "${found%%|*}" com.rollcredits.game > /dev/null 2>&1; limit 60 xcrun simctl uninstall "${found%%|*}" com.rollcredits.game > /dev/null 2>&1
        fi
    fi
    xcodebuild test -project RollCredits.xcodeproj -scheme RollCredits -configuration Release -destination "$target" -derivedDataPath build -resultBundlePath "out/$round-$phase.xcresult" ${only[@]+"${only[@]}"} \
        -collect-test-diagnostics never -test-timeouts-enabled YES -default-test-execution-time-allowance 900 -maximum-test-execution-time-allowance 900 \
        "$signing" CODE_SIGN_STYLE=Manual COMPILER_INDEX_STORE_ENABLE=NO > "$out/$phase.log" 2>&1 &
    # Every two minutes it shows how far it is and what is on the screen.
    local tests=$! beats=0
    while kill -0 $tests 2> /dev/null; do
        sleep 5; beats=$((beats + 1))
        # A simulator that has hung would keep the Mac for hours.
        [ $beats = 1080 ] && { say "$phase was stopped after 90 minutes"; kill -9 $tests; }
        [ $((beats % 24)) = 0 ] && { [ "$1" = mac ] || limit 30 xcrun simctl io "${found%%|*}" screenshot --type=jpeg "$out/$phase-now.jpg" > /dev/null 2>&1; publish "$out"; }
    done
    wait $tests; local result=$?
    git checkout -q -- App/Info.plist
    # A simulator left running slows down everything that comes after it.
    [ "$1" = mac ] || limit 60 xcrun simctl shutdown "${found%%|*}" > /dev/null 2>&1
    grep -E "error:|Test Case .*(passed|failed)|Executed" "$out/$phase.log" | sed "s|$PWD/||g" | tee -a "$out/summary.txt" | tail -80
    limit 300 xcrun xcresulttool export attachments --path "out/$round-$phase.xcresult" --output-path "$out/$phase" > /dev/null 2>&1
    return $result
}

for phase in $left; do
    [ "$phase" = "$(echo $left | cut -d' ' -f1)" ] || publish "$out"
    began=$SECONDS
    # A request for a platform that another Mac builds is not for this one.
    case $phase in tour-mac | tour-fa-mac | tour-own-mac | tour-cut-mac | tour-*-on-mac) made=Release;; tour-tv | tour-fa-tv | tour-own-tv | tour-cut-tv | tour-*-on-tv) made=Release-appletvsimulator;; tour-vision | tour-fa-vision | tour-own-vision | tour-cut-vision | tour-*-on-vision) made=Release-xrsimulator;; tour-* | play-small | play-pad | turn-pad | away) made=Release-iphonesimulator;; play-mac) made=Release;; play-tv) made=Release-appletvsimulator;; play-vision) made=Release-xrsimulator;; *) made=;; esac
    if [ -n "$made" ] && [ ! -d "build/Build/Products/$made/RollCredits.app" ]; then
        case "$made $PHASES " in Release-iphone*" ios "* | Release\ *" mac "* | Release-apple*" tv "* | Release-xr*" vision "*) failed "$phase";; *) say "SKIP $phase"; touch "$state/$phase";; esac
        continue
    fi
    # A tour shows the newest code, so what an earlier round built is built again. xcodebuild test does that by itself.
    if [[ $phase = tour-* || $phase = away ]] && [ "$(cat "$state/made-$made" 2> /dev/null)" != "$(git rev-parse HEAD)" ]; then
        case $made in Release) platform=macOS action=build;; *apple*) platform="tvOS Simulator" action=build;; *xr*) platform="visionOS Simulator" action=build;; *) platform="iOS Simulator" action=build-for-testing;; esac
        if ! build "$platform" "$out/again-$made.log" "$action"; then problems "$out/again-$made.log" | tee -a "$out/summary.txt"; failed "$phase"; continue; fi
        git rev-parse HEAD > "$state/made-$made"; say "built for $platform ($((SECONDS - began)) s)"
    fi
    case $phase in
    ios)
        if build "iOS Simulator" "$out/ios.log" build-for-testing; then passed ios; git rev-parse HEAD > "$state/made-Release-iphonesimulator"; else failed ios; fi
        problems "$out/ios.log" | tee -a "$out/summary.txt"
        [ -f "$state/ios" ] || break;;
    lint)
        # The runner has swiftlint, and Homebrew has the other one.
        command -v swiftlint > /dev/null || brew install -q swiftlint > /dev/null; command -v swiftformat > /dev/null || brew install -q swiftformat > /dev/null
        swiftlint lint --quiet > "$out/lint.log" 2>&1; lint=$?
        swiftformat . --quiet > "$out/format.log" 2>&1; git diff > "$out/format.patch"; git checkout -q .
        say "swiftlint: $(grep -c "warning:" "$out/lint.log") warnings, $(grep -c "error:" "$out/lint.log") errors. swiftformat would change $(grep -c "^diff" "$out/format.patch") files."
        [ $lint = 0 ] && [ ! -s "$out/format.patch" ] && passed lint || failed lint;;
    package)
        ( cd Packages/CinemaKit && swift build -c release --build-tests && swift test -c release --skip-build ) > "$out/package.log" 2>&1 &
        # The slowest part of all, so it shows how far it is, and what it is doing if it takes too long.
        tests=$! beats=0
        while kill -0 $tests 2> /dev/null; do
            sleep 5; beats=$((beats + 1))
            if [ $beats = 300 ]; then
                say "The package tests still run after 25 minutes, so they are stopped."
                # Which of them has begun and not ended, and what its threads wait for.
                python3 Tools/ci/unfinished.py "$out/package.log" | tee -a "$out/summary.txt"
                sample "$(pgrep -f 'swiftpm-testing-helper' | tail -1)" 2 -file "$out/sample-$beats.txt" > /dev/null 2>&1
                grep -E "StudioCore|StageEngine|SoundLab|StageModel|FilmScience|Tests" "$out/sample-$beats.txt" | sed -E 's/^[^0-9]*[0-9]+ //; s/ \[0x.*//' | cut -c1-200 | awk '!seen[$0]++' | head -40 | tee -a "$out/summary.txt"
                pkill -f "swiftpm-testing-helper|swift-test|xctest"
            fi
            [ $((beats % 48)) = 0 ] && { ps -Ao pid,rss,pcpu,etime,comm | sort -k3 -rn | head -6; vm_stat | head -8; } > "$out/busy.txt" && publish "$out"
            [ $beats = 120 ] && sample "$(pgrep -f 'swiftpm-testing-helper' | tail -1)" 4 -file "$out/sample-$beats.txt" > /dev/null 2>&1
        done
        wait $tests && passed package || failed package
        grep -E "error:|✘|↳|recorded an issue|Test run|warning:" "$out/package.log" | cut -c1-900 | sed "s|$PWD/||g" | head -60 | tee -a "$out/summary.txt";;
    shots)
        # Every second of the lessons that need a steady hand, and every cut of the films the company makes.
        mkdir -p "$out/shots"
        ( cd Packages/CinemaKit && swift build -c release --product stageshot && .build/release/stageshot takes "$OLDPWD/$out/shots" && .build/release/stageshot film "$OLDPWD/$out/shots" ) > "$out/shots.log" 2>&1 && passed shots || failed shots
        grep -E "error:|presence" "$out/shots.log" | tail -90 >> "$out/summary.txt";;
    stills)
        # Every stage lesson before and after its answer, and every picture that belongs to a question.
        mkdir -p "$out/stills"
        ( cd Packages/CinemaKit && swift build -c release --product stageshot && .build/release/stageshot lessons "$OLDPWD/$out/stills" && .build/release/stageshot stills "$OLDPWD/$out/stills" ) > "$out/stills.log" 2>&1 && ! grep -q "^FAIL" "$out/stills.log" && passed stills || failed stills
        grep -E "error:|^FAIL|^ok " "$out/stills.log" >> "$out/summary.txt"
        for f in "$out"/stills/*.png; do sips -s format jpeg -s formatOptions 82 "$f" --out "${f%.png}.jpg" > /dev/null 2>&1 && rm "$f"; done;;
    films)
        # Every cut of every film as the company makes it, large enough for a cover.
        mkdir -p "$out/films"
        ( cd Packages/CinemaKit && swift build -c release --product stageshot && .build/release/stageshot film "$OLDPWD/$out/films" --width 1280 ) > "$out/films.log" 2>&1 && passed films || failed films
        grep "error:" "$out/films.log" | tee -a "$out/summary.txt"
        for f in "$out"/films/*.png; do sips -s format jpeg -s formatOptions 84 "$f" --out "${f%.png}.jpg" > /dev/null 2>&1 && rm "$f"; done;;
    films-*)
        # Some of the films, every cut and a picture every four seconds: "films-secret+screen".
        mkdir -p "$out/$phase"; names=${phase#films-}
        ( cd Packages/CinemaKit && swift build -c release --product stageshot && .build/release/stageshot film "$OLDPWD/$out/$phase" ${names//+/ } --width 960 && .build/release/stageshot film "$OLDPWD/$out/$phase" ${names//+/ } --width 640 --every 4 ) > "$out/$phase.log" 2>&1 && passed "$phase" || failed "$phase"
        grep "error:" "$out/$phase.log" | tee -a "$out/summary.txt"
        for f in "$out/$phase"/*.png; do sips -s format jpeg -s formatOptions 82 "$f" --out "${f%.png}.jpg" > /dev/null 2>&1 && rm "$f"; done;;
    look-*)
        # A new place, by day, by night and from above, with the crew's studio round it: "look-cinema".
        mkdir -p "$out/$phase/floor"; place=${phase#look-}; to="$PWD/$out/$phase"
        ( cd Packages/CinemaKit && swift build -c release --product stageshot && shot=.build/release/stageshot && $shot place "$place" "$to/day.jpg" --hour 13 && $shot place "$place" "$to/night.jpg" --hour 21 &&
            $shot floor "$place" "$to/floor" && $shot ground "$place.hall" "$to/ground.png" ) > "$out/$phase.log" 2>&1 && passed "$phase" || failed "$phase"
        grep "error:" "$out/$phase.log" | tee -a "$out/summary.txt";;
    people-*)
        # New faces close up, and all of them in a place: "people-castle-magnus.stairs+felix.moonlight".
        IFS=- read -r _ place who <<< "$phase"; mkdir -p "$out/$phase"; to="$PWD/$out/$phase"; IFS=+ read -ra who <<< "$who"
        ( cd Packages/CinemaKit && swift build -c release --product stageshot && shot=.build/release/stageshot && for one in "${who[@]}"; do $shot "head.${one%.*}" "$to/head-${one%.*}.jpg" --width 900 --samples 12 || exit 1; done &&
            $shot place "$place" "$to/$place.jpg" --hour 22 --samples 8 --who "${who[@]/./:}" && $shot place "$place" "$to/$place-near.jpg" --hour 22 --samples 8 --lens 50 --tall 1 --who "${who[@]/./:}" ) > "$out/$phase.log" 2>&1 && passed "$phase" || failed "$phase"
        grep "error:" "$out/$phase.log" | tee -a "$out/summary.txt";;
    textures)
        # What a computer without TextureConverter has cooked waits in a folder. The textures come back with the results.
        mkdir -p "$out/textures"; good=0 all=0
        { xcrun TextureConverter --help; echo ======; xcrun TextureConverter; echo =====; man TextureConverter | col -b; ls "$(dirname "$(xcrun -f TextureConverter)")"; } > "$out/converter.txt" 2>&1
        while read -r file kind quality size; do
            all=$((all + 1)); flags=(--compression_format="$quality" --file_format=KTX --compression_quality=Production --disable_annotation --wrap_mode=Repeat)
            if [[ "$kind" == levels-* ]]; then
                # Hair comes in every size that it needs, because a picture that is simply made smaller loses its thin strands.
                sizes=() name="${file%.png}"; [ "$kind" = levels-color ] && flags+=(--gamma_in=sRGB --gamma_out=sRGB --srgb_format)
                for ((n = 0; n < size; n++)); do
                    xcrun TextureConverter "${flags[@]}" --output="$out/$name.$n.ktx" "Tools/AssetPipeline/waiting/$name.$n.png" >> "$out/textures.log" 2>&1 && sizes+=("$out/$name.$n.ktx")
                done
                [ ${#sizes[@]} = "$size" ] && python3 Tools/AssetPipeline/levels.py "$out/textures/$name.ktx" "${sizes[@]}" >> "$out/textures.log" 2>&1 && cp "$out/textures/$name.ktx" Content/textures/ && good=$((good + 1))
                rm -f "${sizes[@]}"; continue
            fi
            [ "$kind" = color ] && flags+=(--gamma_in=sRGB --gamma_out=sRGB --srgb_format); [ "$kind" = normal ] && flags+=(--normal_map); [ "${size:-0}" = 0 ] || flags+=(--max_extent="$size")
            xcrun TextureConverter "${flags[@]}" --output="$out/textures/${file%.*}.ktx" "Tools/AssetPipeline/waiting/$file" >> "$out/textures.log" 2>&1 && cp "$out/textures/${file%.*}.ktx" Content/textures/ && good=$((good + 1))
        done < Tools/AssetPipeline/waiting/jobs.txt
        say "$good of $all textures"; [ $good = $all ] && passed textures || failed textures;;
    job-*)
        # One job on the set, played by a machine and photographed every few seconds: "job-match-murder1".
        IFS=- read -r _ what where <<< "$phase"; mkdir -p "$out/$phase"
        ( cd Packages/CinemaKit && swift build -c release --product stageshot && .build/release/stageshot day "$where" "$OLDPWD/$out/$phase" --task "set.$what" --every 6 ) > "$out/$phase.log" 2>&1 && passed "$phase" || failed "$phase"
        grep -E "error:|VERDICT" "$out/$phase.log" | tee -a "$out/summary.txt"
        for f in "$out/$phase"/*.png; do sips -s format jpeg -s formatOptions 82 "$f" --out "${f%.png}.jpg" > /dev/null 2>&1 && rm "$f"; done;;
    scenes)
        # The sets at work, for the board: only those that have no photograph yet.
        mkdir -p "$out/scenes"
        ( cd Packages/CinemaKit && swift build -c release --product stageshot && for scene in $(sed -n 's/.*id: "\([a-z]*[0-9]\)", set:.*/\1/p' Sources/StudioCore/Stories*.swift Sources/StudioCore/Film{Stories,Scenes}.swift); do [ -f "../../Content/scenes/$scene.jpg" ] || .build/release/stageshot scenes "$OLDPWD/$out/scenes" --only $scene || exit 1; done ) > "$out/scenes.log" 2>&1 && passed scenes || failed scenes
        grep "error:" "$out/scenes.log" | tee -a "$out/summary.txt"
        for f in "$out"/scenes/*.png; do sips -s format jpeg -s formatOptions 84 "$f" --out "${f%.png}.jpg" > /dev/null 2>&1 && rm "$f"; done;;
    pictures)
        # The sets, and faces up close, as large as a poster: to judge the picture, and for the page.
        mkdir -p "$out/pictures"
        ( cd Packages/CinemaKit && swift build -c release --product stageshot && for shot in desert alley living office officeclose mirror portrait face body stage; do .build/release/stageshot $shot "$OLDPWD/$out/pictures/$shot.png" --width 1920 --samples 16 || exit 1; done && for actor in theo mara ines ruth walter julian otis sam; do .build/release/stageshot head.$actor "$OLDPWD/$out/pictures/head-$actor.png" --width 900 --samples 12 || exit 1; done ) > "$out/pictures.log" 2>&1 && passed pictures || failed pictures
        grep "error:" "$out/pictures.log" | tee -a "$out/summary.txt"
        for f in "$out"/pictures/*.png; do sips -s format jpeg -s formatOptions 88 "$f" --out "${f%.png}.jpg" > /dev/null 2>&1 && rm "$f"; done;;
    mac) build "macOS" "$out/mac.log" build && passed mac && git rev-parse HEAD > "$state/made-Release" || failed mac; problems "$out/mac.log" 60 | tee -a "$out/summary.txt";;
    tv) build "tvOS Simulator" "$out/tv.log" build && passed tv && git rev-parse HEAD > "$state/made-Release-appletvsimulator" || failed tv; problems "$out/tv.log" 60 | tee -a "$out/summary.txt";;
    devices)
        # Real hardware compiles code that simulators never see.
        good=0
        for platform in iOS tvOS visionOS; do build "$platform" "$out/device-$platform.log" build && good=$((good + 1)) || say "$platform does not build for real devices"; problems "$out/device-$platform.log" 40 | tee -a "$out/summary.txt"; done
        [ $good = 3 ] && passed devices || failed devices;;
    archive)
        # What the App Store would get, unsigned: made and looked into for every kind of device.
        good=0
        for kind in ios macos tvos visionos; do say "archive for $kind"; Tools/testflight.sh check $kind > "$out/archive-$kind.log" 2>&1 && good=$((good + 1)); grep -E "^(ok|MISSING|The archive)|unpacked$|error:" "$out/archive-$kind.log" | tee -a "$out/summary.txt"; done
        [ $good = 4 ] && passed archive || failed archive;;
    pack)
        # The download: whole, zipped, and then opened from the zip the way somebody finds it.
        rm -rf out/pack out/found; mkdir -p out/pack out/found
        app="Roll Credits.app"
        xcodebuild build -project RollCredits.xcodeproj -scheme RollCredits -configuration Release -destination "platform=macOS,arch=arm64" -derivedDataPath build ARCHS=arm64 \
            CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- CURRENT_PROJECT_VERSION="${GITHUB_RUN_NUMBER:-1}" COMPILER_INDEX_STORE_ENABLE=NO -quiet > "$out/pack.log" 2>&1 &&
            ditto build/Build/Products/Release/RollCredits.app "out/found/$app" && ditto -c -k --sequesterRsrc --keepParent "out/found/$app" out/pack/RollCredits-mac.zip &&
            rm -rf "out/found/$app" && ditto -x -k out/pack/RollCredits-mac.zip out/found && codesign --verify --deep --strict "out/found/$app"
        whole=$?
        "out/found/$app/Contents/MacOS/RollCredits" -freshStart YES -openLesson op.closeup -walkOn YES -log > "$out/pack-game.txt" 2> /dev/null & game=$!
        for _ in $(seq 1 30); do sleep 2; grep -q "^frames" "$out/pack-game.txt" && break; done
        screencapture -x -t jpg "$out/pack.jpg"; kill $game 2> /dev/null; rm -rf out/found
        python3 -c "
import json, plistlib, subprocess
run = lambda *a: subprocess.run(a, capture_output=True, text=True).stdout.split()
print(json.dumps({'version': plistlib.load(open('build/Build/Products/Release/RollCredits.app/Contents/Info.plist', 'rb'))['CFBundleShortVersionString'],
                  'system': 'macOS ' + run('sw_vers', '-productVersion')[0] + ', Xcode ' + run('xcodebuild', '-version')[1]}))" > out/pack/facts.json
        [ $whole = 0 ] && grep "^frames" "$out/pack-game.txt" | head -1 | tee -a "$out/summary.txt" | grep -q . && passed pack || failed pack
        cp "$out/summary.txt" out/pack/;;
    install)
        # What somebody does at home: a fresh copy, the script, the game in Applications, and later a newer version.
        home=$PWD/out/home; rm -rf "$home"; git clone -q "file://$PWD" "$home"
        identifier() { ( cd "$home" && xcodebuild -showBuildSettings -project RollCredits.xcodeproj -target RollCredits -configuration Release -sdk iphoneos 2> /dev/null | sed -n 's/^ *PRODUCT_BUNDLE_IDENTIFIER = //p' ); }
        opened() { # seconds: the game is running, and this is what it shows
            sleep "$1"; screencapture -x -t jpg "$out/install-$2.jpg"
            pgrep -f "Roll Credits.app/Contents/MacOS/RollCredits" > /dev/null && say "$2: the game is open" || { say "$2: the game is not running"; false; }
        }
        good=yes
        ROLLCREDITS_STAY_CLOSED=yes "$home/install.sh" > "$out/install.txt" 2>&1 || good=no
        plain=$(identifier); say "without a team: $plain"
        # As if somebody had chosen a team in Xcode, and then ran the script again.
        sed -i '' 's/PRODUCT_NAME = RollCredits;/PRODUCT_NAME = RollCredits; DEVELOPMENT_TEAM = ABCDE12345;/' "$home/RollCredits.xcodeproj/project.pbxproj"
        ROLLCREDITS_STAY_CLOSED=yes "$home/install.sh" >> "$out/install.txt" 2>&1 || good=no
        own=$(identifier); say "with a team: $own"
        [ "$plain" = com.rollcredits.game ] && [ "$own" = com.rollcredits.ABCDE12345 ] || good=no
        rm -f "$home/Team.xcconfig"
        for version in first second; do
            "$home/install.sh" mac >> "$out/install.txt" 2>&1 || good=no
            opened 25 "$version" || good=no
            pkill -f "Roll Credits.app/Contents/MacOS/RollCredits"; sleep 3
            # Another build of the same game has to open the files of the one before.
            ( cd "$home" && echo "let anotherBuild = 1" >> App/Core/LaunchPlan.swift )
        done
        cat "$out/install.txt" >> "$out/summary.txt"
        # How much room the same thing takes for a phone.
        ( cd "$home" && git checkout -q . && xcodebuild build -project RollCredits.xcodeproj -scheme RollCredits -configuration Release -destination "generic/platform=iOS" -derivedDataPath "$home/made" CODE_SIGNING_ALLOWED=NO -quiet ) > "$out/phone.log" 2>&1 || { good=no; problems "$out/phone.log" | tee -a "$out/summary.txt"; }
        say "a build for a phone takes $(du -sm "$home/made" | cut -f1) MB, the game itself $(du -sm "$home/made/Build/Products/Release-iphoneos/RollCredits.app" | cut -f1) MB, the copy of the project $(du -sm "$home/.git" "$home/Content" | awk '{n += $1} END {print n}') MB"
        [ $good = yes ] && passed install || failed install;;
    vision) build "visionOS Simulator" "$out/vision.log" build && passed vision && git rev-parse HEAD > "$state/made-Release-xrsimulator" || failed vision; problems "$out/vision.log" 60 | tee -a "$out/summary.txt";;
    # The way in, the board of a film and the cutting room, on the sizes that matter.
    tour-cut-pro) make "iPhone 16 Pro"; tour tour-cut-pro Release-iphonesimulator cut "iPhone 16 Pro$" "iPhone 17 Pro$" && passed "$phase" || failed "$phase";;
    tour-cut-small) make "iPhone SE (3rd generation)"; spoken=fa tour tour-cut-small Release-iphonesimulator cut "iPhone SE" "iPhone 1[6-9]e" && passed "$phase" || failed "$phase";;
    tour-cut-pad) spoken=fa tour tour-cut-pad Release-iphonesimulator cut "iPad Pro 11" "iPad Pro" && passed "$phase" || failed "$phase";;
    tour-cut-mac) tour tour-cut-mac Release cut mac && passed "$phase" || failed "$phase";;
    tour-cut-tv) tour tour-cut-tv Release-appletvsimulator cut "Apple TV 4K" && passed "$phase" || failed "$phase";;
    tour-cut-vision) tour tour-cut-vision Release-xrsimulator cut "Vision Pro" && passed "$phase" || failed "$phase";;
    # One long walk: "tour-inside-fa-standing-on-pro". What, the language, how the device is held, and which device.
    tour-*-on-*)
        IFS=- read -r _ what spoken held _ kind <<< "$phase"; switches=(-$held YES)
        # A job by its name walks through that job: "tour-match-fa-lying-on-small", or in a scene by its name: "tour-match.screen1-fa-lying-on-small".
        scene=; case $what in *.*) scene=${what#*.} what=${what%%.*};; esac
        case $what in inside) switches+=(-openFloor "${scene:-subject1}" -haste 2);; short | full | days | own | cut | house | voices | menus | films | quiet | floor | decisions | eye) ;; *) switches+=(-bot "set.$what" -openFloor "${scene:-murder1}"); what=floor;; esac
        case $kind in
        mac) switches=("${switches[@]:2}"); tour "$phase" Release "$what" mac;;
        small) tour "$phase" Release-iphonesimulator "$what" "iPhone 1[6-9]e" "iPhone SE";;
        pro) make "iPhone 16 Pro"; tour "$phase" Release-iphonesimulator "$what" "iPhone 16 Pro$" "iPhone 17 Pro$";;
        pad) tour "$phase" Release-iphonesimulator "$what" "iPad Pro 11" "iPad Pro";;
        tv) switches=("${switches[@]:2}"); tour "$phase" Release-appletvsimulator "$what" "Apple TV 4K";;
        vision) switches=("${switches[@]:2}"); tour "$phase" Release-xrsimulator "$what" "Vision Pro";;
        esac && passed "$phase" || failed "$phase"
        unset spoken switches;;
    tour-small) tour tour-small Release-iphonesimulator short "iPhone 1[6-9]e" "iPhone SE" "iPhone 1[67]$" && passed "$phase" || failed "$phase";;
    tour-pro) make "iPhone 16 Pro"; tour tour-pro Release-iphonesimulator short "iPhone 16 Pro$" "iPhone 17 Pro$" && passed "$phase" || failed "$phase";;
    tour-fa) make "iPhone 16 Pro"; spoken=fa tour tour-fa Release-iphonesimulator full "iPhone 16 Pro$" "iPhone 17 Pro$" && passed "$phase" || failed "$phase";;
    tour-fa-days) spoken=fa tour tour-fa-days Release-iphonesimulator days "iPhone 1[6-9]e" "iPhone SE" "iPhone 1[67]$" && passed "$phase" || failed "$phase";;
    tour-fa-small) spoken=fa tour tour-fa-small Release-iphonesimulator short "iPhone 1[6-9]e" "iPhone SE" "iPhone 1[67]$" && passed "$phase" || failed "$phase";;
    tour-fa-pad) spoken=fa tour tour-fa-pad Release-iphonesimulator short "iPad Pro 11" "iPad Pro" && passed "$phase" || failed "$phase";;
    tour-fa-mac) spoken=fa tour tour-fa-mac Release short mac && passed "$phase" || failed "$phase";;
    voices)
        # Which voices a language would find on a fresh system.
        /usr/bin/say -v '?' | grep -iE "fa_IR" | tee -a "$out/summary.txt"; passed voices;;
    tour-large) tour tour-large Release-iphonesimulator full "iPhone 1[78] Pro Max" "Pro Max" && passed "$phase" || failed "$phase";;
    tour-days) tour tour-days Release-iphonesimulator days "iPhone 1[6-9]e" "iPhone SE" "iPhone 1[67]$" && passed "$phase" || failed "$phase";;
    tour-pad) tour tour-pad Release-iphonesimulator short "iPad Pro 11" "iPad Pro" && passed "$phase" || failed "$phase";;
    # Somebody's own film, from the empty page to the plan.
    tour-own) make "iPhone 16 Pro"; tour tour-own Release-iphonesimulator own "iPhone 16 Pro$" "iPhone 17 Pro$" && passed "$phase" || failed "$phase";;
    tour-fa-own) spoken=fa tour tour-fa-own Release-iphonesimulator own "iPhone 1[6-9]e" "iPhone SE" "iPhone 1[67]$" && passed "$phase" || failed "$phase";;
    tour-fa-own-pad) spoken=fa tour tour-fa-own-pad Release-iphonesimulator own "iPad Pro 11" "iPad Pro" && passed "$phase" || failed "$phase";;
    tour-own-mac) tour tour-own-mac Release own mac && passed "$phase" || failed "$phase";;
    tour-own-tv) tour tour-own-tv Release-appletvsimulator own "Apple TV 4K" && passed "$phase" || failed "$phase";;
    tour-own-vision) spoken=fa tour tour-own-vision Release-xrsimulator own "Vision Pro" && passed "$phase" || failed "$phase";;
    tour-mac) tour tour-mac Release short mac && passed "$phase" || failed "$phase";;
    tour-tv) tour tour-tv Release-appletvsimulator short "Apple TV 4K" && passed "$phase" || failed "$phase";;
    tour-fa-tv) spoken=fa tour tour-fa-tv Release-appletvsimulator short "Apple TV 4K" && passed "$phase" || failed "$phase";;
    tour-vision) tour tour-vision Release-xrsimulator short "Vision Pro" && passed "$phase" || failed "$phase";;
    tour-fa-vision) spoken=fa tour tour-fa-vision Release-xrsimulator short "Vision Pro" && passed "$phase" || failed "$phase";;
    # To another app and back, in the middle of everything.
    away)
        make "iPhone 16 Pro"; found=$(device "iPhone 16 Pro$" "iPhone 17 Pro$"); wake "${found%%|*}"; say "away on ${found#*|}"
        Tools/away.sh "${found%%|*}" build/Build/Products/Release-iphonesimulator/RollCredits.app "$out/away" 2>&1 | tee -a "$out/summary.txt"; [ "${PIPESTATUS[0]}" = 0 ] && passed away || failed away
        xcrun simctl shutdown "${found%%|*}" > /dev/null 2>&1;;
    play-small) play play-small "iPhone 1[6-9]e" "iPhone 1[67]$" && passed "$phase" || failed "$phase";;
    # One test alone: "try-testBothLanguages".
    try-*-on-pad) play "$phase" "iPad Pro 11" "iPad Pro" && passed "$phase" || failed "$phase";;
    try-*) play "$phase" "iPhone 1[6-9]e" "iPhone 1[67]$" && passed "$phase" || failed "$phase";;
    play-pad) play play-pad "iPad Pro 11" "iPad Pro" && passed "$phase" || failed "$phase";;
    # A phone only ever lies. An iPad turns, and the picture has to turn with it.
    turn-pad) play turn-pad "iPad Pro 11" "iPad Pro" && passed "$phase" || failed "$phase";;
    turn-small) play turn-small "iPhone 1[6-9]e" "iPhone 1[67]$" && passed "$phase" || failed "$phase";;
    play-mac) play play-mac mac && passed "$phase" || failed "$phase";;
    play-tv) play play-tv "Apple TV 4K" && passed "$phase" || failed "$phase";;
    play-vision) play play-vision "Vision Pro" && passed "$phase" || failed "$phase";;
    esac
done
}

ROUND=${ROUND:-1}
round=$ROUND out=out/round-$ROUND
left=$(unfinished)
mkdir -p "$out"
work
publish "$out"

# One more round when new code comes. "[again tour-small mac]" in a commit message repeats phases that had passed, and
# "[enough]" sends the Mac home.
before=$(git rev-parse HEAD)
for _ in $([ "$ROUND" -lt 30 ] && seq 1 60); do
    git fetch -q origin "$branch" && [ "$(git rev-parse FETCH_HEAD)" != "$before" ] && break
    sleep 10
done
news=$(git log --format=%B "$before..FETCH_HEAD" 2> /dev/null)
if [ "$ROUND" -lt 30 ] && [ "$(git rev-parse FETCH_HEAD)" != "$before" ] && [[ $news != *"[enough]"* ]]; then
    git reset -q --hard FETCH_HEAD
    for phase in $(echo "$news" | sed -n 's/.*\[again \([^]]*\)\].*/\1/p'); do rm -f "$state/$phase"; [[ " $PHASES " == *" $phase "* ]] || PHASES="$PHASES $phase"; done
    exec env ROUND=$((ROUND + 1)) PHASES="$PHASES" "$0"
fi
for phase in $PHASES; do [ -f "$state/$phase" ] && echo "✓ $phase" || { echo "✗ $phase"; missing=1; }; done
exit ${missing:-0}
