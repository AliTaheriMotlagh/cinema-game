# Handover

Where the game stands, what is left, and how to go on. How it is built is in [Architecture.md](Architecture.md).

## Start on a fresh copy

An older folder called `cinema-game` on a Mac that has no `.git` in it is not this repository. Leave it alone and clone
next to it:

```sh
git clone --single-branch https://github.com/AliTaheriMotlagh/cinema-game.git ~/RollCredits
cd ~/RollCredits && ./install.sh        # opens Xcode; ./install.sh mac puts the game in Applications
```

A normal clone needs about 400 MB and a build another 2 GB. On a Mac with 8 GB of memory run
one thing at a time: package tests, or one simulator, or one build.

`Content/` is finished: nothing in the assets has to be cooked to build the game.

## What works

Seven kinds of lesson, 113 lessons for 31 jobs, the director's road with five shooting days, a working day for each of the
31 jobs, five stories, ten jobs in the film builder with a call to answer after each, premiere, reviews, credits, export and
sharing. All of it in English and in Persian, with one switch on the first screen. The actors speak English in both: no
Persian voice comes with the systems that were looked at. Lines that a player writes in Persian are spoken by the player,
or shown as subtitles.

**A film of your own** goes from the first sentence to a plan for the real set: script and recorded lines, real places built
to their measures and walked through at any hour, clothes, props, storyboard with lens and distance, light plan with watts,
days with call times, a list of what is easily forgotten, what you own, money, and all of it as a PDF to print.

What was run, and where, is in the table below. GitHub's Macs did all of it; simulators are not devices.

| Where | What was run | What came of it |
|---|---|---|
| The engine on a Mac | 126 package tests: film science, every lesson won, every film made and judged, picture, sound | all pass |
| iPhone 17e, iOS 26.5 | 5 runs by touch: first launch to a finished lesson, a board, a shooting day, a film up to its movie file, every station both ways. The game played its five shooting days by itself | all pass, 32 frames a second on GitHub's Mac |
| iPhone, iOS 27.2 | the same without the shooting day, on Xcode 27 | all pass |
| iPhone 17 Pro Max | every lesson opened and photographed | looked at, one by one |
| iPad Pro 11, iOS 26.5 | the same 5 runs by touch, and every kind of screen photographed | all pass, 40 frames a second |
| Mac | 4 runs with a mouse and the keyboard, and the download opened from its zip | all pass, 50 frames a second |
| Apple TV 4K, tvOS 27.2 | 4 runs with the remote alone | all pass, 19 to 26 frames a second |
| Apple Vision Pro, visionOS 26.5 | 3 runs with a pinch, up to the reviews of a film, and every kind of screen photographed | all pass, 23 frames a second. It took GitHub's Mac 15 minutes, so be patient with it |
| Archives for the App Store | iPhone and iPad, Mac, Apple TV, Vision Pro, unsigned | all four complete: version, icons, shaders, sets, privacy and encryption answers |

The frame rates come from simulators on rented Macs without a graphics chip of their own. Real devices should be faster, and
the renderer lowers its resolution when they are not, but nobody has measured one.

## What nobody has checked yet

- A real iPhone, iPad, Apple TV or Vision Pro: installing, the real frame rate, heat, the gyroscope, haptics, the voices of
  the device, and lamps that go past white.
- A real microphone. The own film records lines (`VoiceTape`), and no simulator has anything to say into it.
- The production book on real paper. It was opened as a file and looked at, not printed.
- Dragging on Apple Vision Pro. In its simulator a test cannot even move Apple's own slider, so rings were turned with the
  buttons beside them, and the camera, the floor plan and the colour wheel still have to be pulled by a real hand.
- An Intel Mac cannot run the game: the renderer needs Apple silicon.
- VoiceOver was given labels and values everywhere, but nobody has played a lesson with it.
- The licence of the AgX curve was read in other projects that quote it, because its own page did not open.

## What is left, in order

1. Run it on your own devices, one lesson, one shooting day and one film to the end. Note the frame rate with `-log`.
2. Look at the faces up close. Light, hair, skin and sets are good; the heads are game models from 2020 and show it: stiff
   lids, no wrinkles that come and go, and little play in the cheeks. New heads with more expressions would help most.
3. A small Apple Watch companion, if wanted: 39 of the 113 lessons are questions, boards and mixes that need no set.
   `StudioCore` runs on a watch as it is; `StageEngine` cannot, because watchOS has no Metal.
4. TestFlight, once there is a paid Apple Developer account. See below.
5. Things that also need the paid account: iCloud progress, Game Center, SharePlay for a premiere with friends.

## Ways of working that kept it healthy

- `main` is always playable. A push without `[skip ci]` runs `Check`; if it passes, a release and the download page follow.
- Never weaken a test to get green. The tests play every lesson and every film, so a red one is usually a real fault.
- Scoring stays in `StudioCore`, in pure functions, with tests. Views show; they never decide.
- An answer to a lesson never shows the crew's own lamps and boards (`gearInShot`). The tests look for them.
- Every sentence a player reads goes through `say("…")` or `.said`, in English. Its Persian belongs in
  `Packages/CinemaKit/Sources/Wording/Resources/fa.json`, and a test fails when one is missing. Rows of words get `.reads()`,
  and whatever has a real left and right, like a floor plan, gets `.keepsItsSides()`.
- Persian film terms stay the same everywhere. scene صحنه, shot نما, take برداشت, cut کات, wide نمای باز, close-up نمای نزدیک,
  medium نمای متوسط, cowboy نمای آمریکایی, over the shoulder روی شانه, insert نمای جزئیات, setup چیدمان, frame قاب (never کادر), the line
  خط فرضی, thirds یک‌سوم, blocking میزانسن, breakdown into shots دکوپاژ, iris دیافراگم, stop استاپ, key/fill/back/rim نور اصلی، پرکننده، پشت، لبه,
  flag پرچم, silk سیلک, false colour رنگ کاذب, grade اصلاح رنگ, gaffer سرپرست نور (گفر), key grip سرپرست گریپ, focus puller فوکوس‌پولر, script
  supervisor منشی صحنه, first AD دستیار اول کارگردان, call sheet برگه‌ی آفیش, slate کلاکت, foley فولی, room tone صدای محیط, trailer آنونس, rough
  cut راف‌کات, dailies راش‌ها, subtext زیرمتن, projectionist آپاراتچی. A heading reads «خارجی. … . شب» or «داخلی. … . روز».
- A good decision is seldom free. One answer in `Shifts*.swift` and `FilmCalls.swift` is the wise one, nearly always at a
  price, and tests see to it.
- Anything that can wake slowly, like the voices, stays off the main actor. A picture that stops is worse than a late line.
- What a real place looks like is made by `SetBuilder` while the game runs. It took 0.1 to 0.3 seconds on a
  server, and nobody has timed a phone, so call it when somebody has stopped moving things, not while they do.
- After touching the picture, run `stageshot` and look. After touching a screen, run `Tools/tour.sh` and look.
- Add a line to `Site/news.json` when a player would notice the change.

## Building and testing

| What | How | About |
|---|---|---|
| Engine, lessons, films | `cd Packages/CinemaKit && swift build -c release --build-tests && swift test -c release --skip-build` | 4 min on an M1, then 30 s |
| Screens by touch | `xcodebuild test -project RollCredits.xcodeproj -scheme RollCredits -destination 'platform=iOS Simulator,name=iPhone 17e'` | 10 min |
| Every screen as a picture | `Tools/tour.sh <simulator> <RollCredits.app> <folder>`, with `full` for every lesson, `days` for the shooting days or `own` for a film of one's own, and `fa` for Persian | 6 to 20 min |
| Large stills | `cd Packages/CinemaKit && swift run -c release stageshot living living.png --width 1920 --samples 16` | seconds |
| Style | `swiftlint --strict && swiftformat --lint .` | seconds |

On GitHub, the `Workshop` workflow runs any list of these phases on one Mac and puts logs and pictures on the branch
`workshop-results`, which it makes when it is not there: `ios mac tv vision devices archive package lint shots stills pictures play-small play-pad play-mac play-tv
play-vision tour-small tour-pro tour-large tour-pad tour-mac tour-tv tour-vision tour-days tour-fa tour-fa-small tour-fa-pad
tour-fa-mac tour-fa-days tour-own tour-fa-own tour-fa-own-pad tour-own-mac tour-own-tv tour-own-vision voices install pack`. It works on the branch it was started on. In a commit message `[again lint]` asks
for a phase once more, `[follow next]` sends the Mac to another branch, and `[enough]` sends it home.
The branch holds nothing but those logs and pictures, over a gigabyte by now. Nothing needs it, so delete it whenever you like.

When a run by touch fails with "Failed to get background assertion", the rented Mac was too slow to open the app. That says
nothing about the game: use "Re-run failed jobs" on the run's page.

## TestFlight

The project is ready for it: a name per team, a rising build number, icons for every platform, a privacy manifest that
says nothing is collected, and the answer about encryption. With a paid account:

1. In App Store Connect make an app with the bundle identifier `com.rollcredits.YOURTEAM`. Pick a free name.
2. `Tools/testflight.sh YOURTEAM` builds, signs and uploads. Add `macos`, `tvos` or `visionos` for the others.
3. Under TestFlight fill in what to test, then add people by address, or make a public link. Apple looks at the first build
   for people outside your team before they get it.

`Tools/testflight.sh check` does the same without an account and says whether anything is missing.
