#!/bin/bash
# Gets the newest game ready to run on your own devices.
#
#     ./install.sh          takes the newest version, makes the Xcode project and opens it
#     ./install.sh mac      builds the game and puts it in the Applications folder of this Mac
#     ./install.sh phone    builds the game and puts it on every iPhone and iPad that is connected to this Mac
#
# It never throws away anything you changed in this folder, and it installs nothing but the game.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
say() { printf '%s\n' "$*"; }
stop() { printf '\n%s\n' "$*" >&2; exit 1; }

# What this Mac needs.
[ "$(uname -m)" = arm64 ] || stop "The game needs a Mac with Apple silicon."
version=$(xcodebuild -version 2> /dev/null | sed -n 's/^Xcode \([0-9]*\).*/\1/p')
[ -n "$version" ] || stop "Xcode is not ready. Open Xcode once, let it finish, and run this again."
[ "$version" -ge 26 ] || stop "This is Xcode $version. The game needs Xcode 26 or later."
command -v xcodegen > /dev/null || stop "One tool is missing. Install it with:  brew install xcodegen  and run this again."

# The newest version, unless something here has changed.
if [ -d .git ]; then
    if [ -n "$(git status --porcelain 2> /dev/null)" ]; then
        say "You have changes of your own in this folder, so I leave the files as they are."
    else
        # Only the branch this folder is on. Another one holds more than a gigabyte of logs and pictures.
        git pull -q --ff-only origin "$(git symbolic-ref -q --short HEAD)" 2> /dev/null && say "This is the newest version." || say "I could not fetch a newer version, so this one stays."
    fi
fi

# Your team: what you chose in Xcode last time, or the only one Xcode knows. It stays on this Mac.
team=$(sed -n 's/.*DEVELOPMENT_TEAM = "*\([A-Z0-9]\{10\}\)"*;.*/\1/p' RollCredits.xcodeproj/project.pbxproj 2> /dev/null | head -1)
[ -n "$team" ] || team=$(sed -n 's/^DEVELOPMENT_TEAM = \([A-Z0-9]\{10\}\)$/\1/p' Team.xcconfig 2> /dev/null)
if [ -z "$team" ]; then
    teams=$({ defaults read com.apple.dt.Xcode IDEProvisioningTeamByIdentifier; defaults read com.apple.dt.Xcode IDEProvisioningTeams; } 2> /dev/null | sed -n 's/.*teamID = "*\([A-Z0-9]\{10\}\)"*;.*/\1/p' | sort -u)
    [ "$(printf '%s' "$teams" | grep -c .)" = 1 ] && team=$teams
fi
if [ -n "$team" ]; then printf 'DEVELOPMENT_TEAM = %s\n' "$team" > Team.xcconfig; else rm -f Team.xcconfig; fi

xcodegen generate --quiet || stop "The project could not be made."

if [ "${1:-}" = mac ]; then
    work=$(mktemp -d) || exit 1
    trap 'rm -rf "$work"' EXIT
    say "Building. This takes a few minutes."
    # Signed by this Mac for this Mac: no Apple Account, no limit in time.
    xcodebuild build -project RollCredits.xcodeproj -scheme RollCredits -configuration Release -destination "platform=macOS,arch=arm64" -derivedDataPath "$work" \
        CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= COMPILER_INDEX_STORE_ENABLE=NO -quiet > "$work/build.log" 2>&1 \
        || { grep -E "error:" "$work/build.log" | sort -u | head -20; stop "The build failed."; }
    target="/Applications/Roll Credits.app"
    [ -w /Applications ] || { mkdir -p "$HOME/Applications"; target="$HOME/Applications/Roll Credits.app"; }
    rm -rf "$target" && ditto "$work/Build/Products/Release/RollCredits.app" "$target" || stop "The game could not be copied to $target."
    say "Done: $target"
    open "$target"
    exit
fi

if [ "${1:-}" = phone ]; then
    [ -n "$team" ] || stop "First run ./install.sh alone, choose your team in Xcode under Signing & Capabilities, and then try this again."
    work=$(mktemp -d) || exit 1
    trap 'rm -rf "$work"' EXIT
    xcrun devicectl list devices --json-output "$work/devices.json" > /dev/null 2>&1
    devices=$(python3 -I -c '
import json, sys
for device in json.load(open(sys.argv[1]))["result"]["devices"]:
    kind, link = device["hardwareProperties"], device["connectionProperties"]
    if kind.get("platform") == "iOS" and kind.get("reality") == "physical" and link.get("pairingState") == "paired" and link.get("transportType"):
        print(kind["udid"], kind.get("marketingName") or "device", sep="\t")' "$work/devices.json" 2> /dev/null)
    [ -n "$devices" ] || stop "I see no iPhone or iPad. Connect it with a cable, unlock it, tap Trust, and turn on Developer Mode in its settings."
    app=$work/Build/Products/Release-iphoneos/RollCredits.app
    permit() { security cms -D -i "$app/embedded.mobileprovision" 2> /dev/null; }
    build() {
        local device=$1
        shift
        xcodebuild build -project RollCredits.xcodeproj -scheme RollCredits -configuration Release -destination "id=$device" -derivedDataPath "$work" \
            COMPILER_INDEX_STORE_ENABLE=NO "$@" -quiet > "$work/build.log" 2>&1
    }
    failed=0
    while IFS=$'\t' read -r device name; do
        # One build serves every device that Apple's permission names.
        if ! permit | grep -q "$device"; then
            say "Building for the $name. This takes a few minutes."
            # A free account signs for seven days. As long as they last, nobody has to ask Apple. After that, and for a device that is
            # new, a new permission is fetched.
            build "$device" || { grep -qiE "provisioning|signing" "$work/build.log" && build "$device" -allowProvisioningUpdates -allowProvisioningDeviceRegistration; } \
                || { grep -E "error:" "$work/build.log" | sort -u | head -20; stop "The build failed. If it says something about signing: open Xcode > Settings > Apple Accounts, sign in, and try again."; }
        fi
        if xcrun devicectl device install app --device "$device" "$app" > "$work/install.log" 2>&1; then
            say "Version $(plutil -extract CFBundleShortVersionString raw "$app/Info.plist") is on the $name. Your progress in the game is still there."
        else
            grep -iE "error|reason" "$work/install.log" | head -5
            say "The game could not be put on the $name. Unlock it, leave it connected, and try again."
            failed=1
        fi
    done <<< "$devices"
    ends=$(permit | plutil -extract ExpirationDate raw - 2> /dev/null)
    [ -n "$ends" ] && say "Apple lets it run until $ends. After that, run this again."
    exit $failed
fi

free=$(df -g . | awk 'NR == 2 {print $4}')
say "The project is ready."
[ -n "$team" ] && say "Team: $team" || say "First time: choose your team under Signing & Capabilities."
[ "$free" -ge 12 ] || say "Only $free GB are free on this Mac. Xcode copies several GB from each iPhone or iPad the first time you connect it."
[ "${ROLLCREDITS_STAY_CLOSED:-}" = yes ] || open RollCredits.xcodeproj
