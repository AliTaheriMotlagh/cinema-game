#!/bin/bash
# Sends the game to TestFlight. Needs a paid Apple Developer account, signed in under Xcode > Settings > Apple Accounts, and
# an app made once in App Store Connect with the name the game has for your team (com.rollcredits.YOURTEAM).
#
#     Tools/testflight.sh YOURTEAM [ios|macos|tvos|visionos]   builds, signs and uploads one version
#     Tools/testflight.sh check [ios|macos|tvos|visionos]      builds the same package without signing and looks inside
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
stop() { printf '%s\n' "$*" >&2; exit 1; }
team=${1:-} kind=${2:-ios}
[ -n "$team" ] || { sed -n '2,7p' "$0"; exit 2; }
case $kind in
ios) platform=iOS inside=Applications/RollCredits.app;;
macos) platform=macOS inside=Applications/RollCredits.app/Contents;;
tvos) platform=tvOS inside=Applications/RollCredits.app;;
visionos) platform=visionOS inside=Applications/RollCredits.app;;
*) stop "Unknown platform: $kind";;
esac
command -v xcodegen > /dev/null || stop "Install XcodeGen first: brew install xcodegen"
xcodegen generate --quiet || stop "The project could not be made."

# Apple wants a higher number every time. The count of commits only goes up.
[ "$(git rev-parse --is-shallow-repository)" = false ] && build=$(git rev-list --count HEAD) || build=$(date -u +%Y%m%d%H%M)
work=build/testflight archive=build/testflight/$kind.xcarchive
rm -rf "$archive"; mkdir -p "$work"
common=(-project RollCredits.xcodeproj -scheme RollCredits -configuration Release -destination "generic/platform=$platform" -archivePath "$archive" CURRENT_PROJECT_VERSION="$build" ARCHS=arm64 COMPILER_INDEX_STORE_ENABLE=NO -quiet)

if [ "$team" = check ]; then
    xcodebuild archive "${common[@]}" CODE_SIGNING_ALLOWED=NO || stop "The archive could not be made."
    app=$archive/Products/$inside plist=$archive/Products/$inside/Info.plist
    good=0
    want() { if [ "$2" "$3" ]; then echo "ok   $1"; else echo "MISSING $1"; good=1; fi; }
    value() { /usr/libexec/PlistBuddy -c "Print :$1" "$plist" 2> /dev/null; }
    want "a version and a build number: $(value CFBundleShortVersionString) ($(value CFBundleVersion))" -n "$(value CFBundleVersion)"
    want "a name of its own: $(value CFBundleIdentifier)" -n "$(value CFBundleIdentifier)"
    want "an answer about encryption: $(value ITSAppUsesNonExemptEncryption)" -n "$(value ITSAppUsesNonExemptEncryption)"
    resources=$app; [ $kind = macos ] && resources=$app/Resources
    want "the privacy manifest" -f "$resources/PrivacyInfo.xcprivacy"
    want "the icons" -f "$resources/Assets.car"
    want "the shaders" -f "$resources/default.metallib"
    want "the sets and actors" -d "$resources/Content"
    du -sh "$app" | sed 's/[[:space:]].*/ unpacked/'
    exit $good
fi

xcodebuild archive "${common[@]}" DEVELOPMENT_TEAM="$team" -allowProvisioningUpdates || stop "The archive could not be made."
cat > "$work/options.plist" << END
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>upload</string>
<key>teamID</key><string>$team</string>
</dict></plist>
END
xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$work/options.plist" -exportPath "$work/$kind" -allowProvisioningUpdates || stop "The upload did not go through."
echo "Build $build is on its way. App Store Connect shows it under TestFlight in a few minutes."
