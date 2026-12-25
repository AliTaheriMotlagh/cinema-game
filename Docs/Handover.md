# Handover

Where the game stands, what is left, and how to go on. How it is built is in [Architecture.md](Architecture.md).

## Start on a fresh copy

An older folder called `cinema-game` on a Mac that has no `.git` in it is not this repository. Leave it alone and clone
next to it:

```sh
git clone https://github.com/AliTaheriMotlagh/cinema-game.git ~/RollCredits
cd ~/RollCredits && ./install.sh        # opens Xcode; ./install.sh mac puts the game in Applications
```

A normal clone needs about 400 MB and a build another 2 GB. On a Mac with 8 GB of memory run
one thing at a time: package tests, or one simulator, or one build.

`Content/` is finished: nothing in the assets has to be cooked to build the game.

## What works

Everything in the plan: seven kinds of lesson, 113 lessons for 31 jobs, the director's road with five shooting days, five
stories, ten jobs in the film builder, premiere, reviews, credits, export and sharing, on iPhone, iPad, Mac, Apple TV and
Apple Vision Pro.

What was run, and where, is in the table below. GitHub's Macs did all of it; simulators are not devices.

STATUS_TABLE

## What nobody has checked yet

- A real iPhone, iPad, Apple TV or Vision Pro: installing, the real frame rate, heat, the gyroscope, haptics, the voices of
  the device, and lamps that go past white.
- An Intel Mac cannot run the game: the renderer needs Apple silicon.
- VoiceOver was given labels and values everywhere, but nobody has played a lesson with it.
- The licence of the AgX curve was read in other projects that quote it, because its own page did not open.

## What is left, in order

1. Run it on your own devices, one lesson, one shooting day and one film to the end. Note the frame rate with `-log`.
2. Look at the faces up close. Light, hair and sets are good; the faces are from 2020 and show it (skin without pores,
   stiff lids). New head textures or a pore map in `cook_actor.py` would help most.
3. A small Apple Watch companion, if wanted: 39 of the 113 lessons are questions, boards and mixes that need no set.
   `StudioCore` runs on a watch as it is; `StageEngine` cannot, because watchOS has no Metal.
4. TestFlight, once there is a paid Apple Developer account. See below.
5. Things that also need the paid account: iCloud progress, Game Center, SharePlay for a premiere with friends.

## Ways of working that kept it healthy

- `main` is always playable. A push without `[skip ci]` runs `Check`; if it passes, a release and the download page follow.
- Never weaken a test to get green. The tests play every lesson and every film, so a red one is usually a real fault.
- Scoring stays in `StudioCore`, in pure functions, with tests. Views show; they never decide.
- After touching the picture, run `stageshot` and look. After touching a screen, run `Tools/tour.sh` and look.
- Add a line to `Site/news.json` when a player would notice the change.

## Building and testing

| What | How | About |
|---|---|---|
| Engine, lessons, films | `cd Packages/CinemaKit && swift build -c release --build-tests && swift test -c release --skip-build` | 4 min on an M1, then 30 s |
| Screens by touch | `xcodebuild test -project RollCredits.xcodeproj -scheme RollCredits -destination 'platform=iOS Simulator,name=iPhone 17e'` | 10 min |
| Every screen as a picture | `Tools/tour.sh <simulator> <RollCredits.app> <folder>`, with `full` for every lesson or `days` for the shooting days | 6 to 20 min |
| Large stills | `cd Packages/CinemaKit && swift run -c release stageshot living living.png --width 1920 --samples 16` | seconds |
| Style | `swiftlint --strict && swiftformat --lint .` | seconds |

On GitHub, the `Workshop` workflow runs any list of these phases on one Mac and puts logs and pictures on the branch
`workshop-results`: `ios mac tv vision devices archive package lint shots stills pictures play-small play-pad play-mac play-tv
play-vision tour-small tour-large tour-pad tour-mac tour-tv tour-vision tour-days install pack`.

## TestFlight

The project is ready for it: a name per team, a rising build number, icons for every platform, a privacy manifest that
says nothing is collected, and the answer about encryption. With a paid account:

1. In App Store Connect make an app with the bundle identifier `com.rollcredits.YOURTEAM`. Pick a free name.
2. `Tools/testflight.sh YOURTEAM` builds, signs and uploads. Add `macos`, `tvos` or `visionos` for the others.
3. Under TestFlight fill in what to test, then add people by address, or make a public link. Apple looks at the first build
   for people outside your team before they get it.

`Tools/testflight.sh check` does the same without an account and says whether anything is missing.
