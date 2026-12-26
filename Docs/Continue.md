# Continue in Claude Code

On your Mac, once:

```sh
git clone --single-branch https://github.com/AliTaheriMotlagh/cinema-game.git ~/RollCredits
cd ~/RollCredits && claude
```

If `~/RollCredits` is there already: `cd ~/RollCredits && git pull && claude`. An older `cinema-game` folder without a `.git`
in it can stay where it is. Nothing here touches it.

Then paste this:

---

You are picking up **Roll Credits**, a cinema simulation for iPhone, iPad, Mac, Apple TV and Apple Vision Pro. It is
playable from beginning to end. Continue it; do not restart or redesign it. You have no other conversation to look at:
everything you need is in this repository. Answer me in the language I write in, and lead every report with the result.

**Read first:** `Docs/Handover.md` (what works, what was run and where, what nobody has checked, what is left, in order),
`Docs/Architecture.md` (how it is built and why), `README.md` (how to run and test).

**What I asked for, and where it stands**

1. *The game has to fit an iPhone 16 Pro.* The filming screen was cut off at the top. Done: a button that only real phones
   have made a column too tall. Simulators do not show that button, so look at every filming screen on my own phone first.
2. *A complete Persian and a complete English version, with exact film terms everywhere.* Done: about 4400 sentences, a
   switch on the first screen, right to left, Persian figures. Tests fail when a sentence has no Persian. Run with
   `-log -language fa` and read the lines that begin with `unsaid`: English words that a player of the Persian game got to
   see. Names are fine, anything else is a mistake. The actors speak Persian in the Persian game and English in the English one.
3. *Deeper play for every role: the hard moments and the real decisions of the job.* Done: a working day for each of the 31
   jobs (`Shifts*.swift`), and a call to answer after each job of a film (`FilmCalls.swift`).
4. *Better, more professional sound.* Done with recorded music, steps, telephone, thunder and rooms, all under free
   licences (`THIRD_PARTY.md`). Nobody has listened to it on a real device.
5. *Easy to start and to use.* The first screen offers three ways: the next lesson, a day on a job, a film.
6. *Whoever wants to make a real film comes here first and sees every stage as a simulation, with everything that has to be
   thought of.* And *a mock-up for every area of a film, made from my own data, that I can look at, check and walk through
   before the day of the shoot.* Done as "Your own film" (`App/Films/Own`, `OwnFilm.swift`, `Plan.swift`, `Breakdown.swift`,
   `Kit.swift`, `Checklist.swift`, `Location.swift`, `SetBuilder.swift`): script, recorded lines, places built to their
   measures, clothes and props, storyboard, light and power, days, checklist, what I own, money, a PDF book. This is the
   newest part and has had the least use. Two people at most stand in a scene, there are eight faces and about 45 props.
7. *The interface right and exact on every device, no bugs, best practice throughout.* This never ends. Every screen has to be
   looked at in both languages on iPhone, iPad, Mac, Apple TV and Vision Pro; the handover says which were.

**What is not finished or not tested**

- No real device has run any of this version. Everything was seen on simulators and on GitHub's Macs.
- Nobody has looked at Persian or at the own film on Apple TV and Vision Pro. On Apple TV the own film was played to its end by
  a test. The runs by pinch on Vision Pro (`AppUITests`) ended because the rented simulator no longer answered, and have to be
  run again. The commands are under "Building and testing" in the handover.
- **The last `Check` on `main` (December 25) was red because of one test, so the download page still has the older version.** All
  180 package tests, the Mac, the zip and 7 of 8 runs on the iPhone passed. `testBothLanguages` in `RollCreditsUITests.swift`
  switches to Persian on the first screen, opens the first lesson and touches the X of its brief at the top right. The brief
  stayed open. Nobody knows yet whether that is the test or the game. Try it by hand first, in both languages, and also with
  `-openLesson op.closeup -language fa`. In Persian that X lies exactly over the "steps" button of the set underneath
  (`SetScreen` in `LookPad.swift` keeps its sides), in English over the set's own X. The set is meant to be out of reach then
  (`isCovered` in `LessonScreen.swift`), but its X still turned up in the accessibility tree with an infinite frame.
- The faces are game models from 2020 and do not reach the rest of the picture. That is the largest gap to an AAA game.

**Start with this, in this order**

1. `git log -5`, then see on the Actions page of the repository whether the last `Check` on `main` is green. If it is red, read
   its log and fix that before anything else; what was known is above. If it is green, the download page already has this version.
2. Build with `./install.sh` and run on the iPhone, iPad and Mac I have here. In Persian and in English: one lesson of every
   kind, one day on a job, one film from casting to its movie file, and "Your own film" from the example to the PDF. On the
   filming screens press every button along the edges. Record one line with the microphone and hear it in the film. Turn
   the camera by moving the phone. Run with `-log` and tell me the frame rate on each device.
3. Fix what that shows, then go on under "What is left" in the handover.

This Mac may have 8 GB of memory and little free disk. Run one heavy thing at a time. `./install.sh` makes the Xcode project;
never commit `RollCredits.xcodeproj` or `Team.xcconfig`.

**Rules that hold here**

- `main` stays playable. Commit small, push to `main`, never force push. A push without `[skip ci]` runs every check, and if
  they pass it makes a release and updates the download page by itself. Nothing is released before all tests pass.
- Never weaken, skip or delete a test to get green.
- Something is done when you have run it and seen it work. Compiling is not enough. For the picture, use `stageshot` and
  look at it; for screens, use `Tools/tour.sh` and look at every one you changed, in both languages.
- Every new sentence goes through `say("…")` or `.said` and gets its Persian in `fa.json` in the same commit, in the film
  words that the glossary in the handover fixes.
- Scoring stays in pure, tested functions in `StudioCore`. Views never decide.
- The credits, the coloured script pages and the camera-monitor look stay. Keep the accessibility labels and identifiers.
- The repository is public. No names, addresses, account numbers or private files in code, commits, issues or pages, and
  nothing copied out of a course, a book or a film.
- Ask me before anything that costs money, makes something new public, or deletes what you did not make.
- When a player would notice a change, add a line in Persian and English to `Site/news.json`, under a new `id`.

End with a short, honest report: what you ran, on which device, what you did not, and what is next.
