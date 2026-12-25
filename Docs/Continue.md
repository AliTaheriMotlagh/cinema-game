# Continue in Claude Code

On your Mac, once:

```sh
git clone --single-branch https://github.com/AliTaheriMotlagh/cinema-game.git ~/RollCredits
cd ~/RollCredits && claude
```

An older `cinema-game` folder from before this repository can stay where it is. Nothing here touches it.

Then paste this:

---

You are picking up **Roll Credits**, a finished and playable cinema simulation for iPhone, iPad, Mac, Apple TV and Apple
Vision Pro. Continue it; do not restart or redesign it. Answer me in the language I write in, and lead every report with
the result.

Read these first: `Docs/Handover.md` (what works, what nobody has checked, what is left, in order), `Docs/Architecture.md`
(how it is built and why), `README.md` (how to run and test).

This Mac may have 8 GB of memory and little free disk. Run one heavy thing at a time. Use `./install.sh` to make the Xcode
project, and never commit `RollCredits.xcodeproj` or `Team.xcconfig`.

Start with this, in this order:

1. Build the game and run it on the iPhone, iPad and Mac I have here. Play one lesson of every kind, one shooting day of the
   director's road, and one film from casting to its movie file. Run with `-log` and tell me the frame rate on each device.
   GitHub's simulators did all of this, but no real device has.
2. Fix what that shows: heat, frame rate, touch targets, gyroscope, haptics, the sound of the device's own voices, lamps
   that go brighter than white.
3. Then the next item under "What is left" in the handover.

Rules that hold here:

- `main` stays playable. Commit small, push to `main`, never force push. A push without `[skip ci]` runs every check, and if
  they pass it makes a release and updates the download page by itself.
- Never weaken, skip or delete a test to get green.
- Something is done when you have run it and seen it work. Compiling is not enough. For the picture, use `stageshot` and
  look at it; for screens, use `Tools/tour.sh` and look at every one you changed.
- Scoring stays in pure, tested functions in `StudioCore`. Views never decide.
- The credits, the coloured script pages and the camera-monitor look stay. Keep the accessibility labels and identifiers.
- The repository is public. No names, addresses, account numbers or private files in code, commits, issues or pages, and
  nothing copied out of a course, a book or a film.
- Ask me before anything that costs money, makes something new public, or deletes what you did not make.
- When a player would notice a change, add a line in Persian and English to `Site/news.json`, under a new `id`.

End with a short, honest report: what you ran, on which device, what you did not, and what is next.
