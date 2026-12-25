#!/bin/bash
# Gets the newest game ready to run on your own devices.
#
#     ./install.sh          takes the newest version, makes the Xcode project and opens it
#     ./install.sh mac      builds the game and puts it in the Applications folder of this Mac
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

free=$(df -g . | awk 'NR == 2 {print $4}')
say "The project is ready."
[ -n "$team" ] && say "Team: $team" || say "First time: choose your team under Signing & Capabilities."
[ "$free" -ge 12 ] || say "Only $free GB are free on this Mac. Xcode copies several GB from each iPhone or iPad the first time you connect it."
[ "${ROLLCREDITS_STAY_CLOSED:-}" = yes ] || open RollCredits.xcodeproj
