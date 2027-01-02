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

**Read first:** `Docs/Handover.md` (what works, what was run and where, what nobody has checked), `Docs/Roadmap.md` (everything
that is not finished, in order, with a design for each part), `Docs/Architecture.md` (how it is built and why), `README.md`
(how to run and test).

**What I asked for, and where it stands**

1. *It has to fit an iPhone 16 Pro, and every other device.* Done for the filming screens (1.1) and for all menus at the top (1.3).
   The set was seen on my own phone with 1.4. The title, a lesson, a premiere and the rental house were not.
2. *No device may get hot, and the picture must not go away when I turn the phone.* Done in 1.3: 40 to 47 % less work for the same
   picture, fewer pictures when nothing moves, and a picture that comes back. Measured on my phone with 1.4: a quarter of an hour at 30
   pictures a second, "slightly warm" and never more.
3. *A complete Persian and a complete English version, in clear sentences, with exact film terms.* Done: about 7300 sentences, all Persian
   written anew in 1.3. Tests fail when a sentence has no Persian. Run with `-log -language fa` and read the lines that begin with
   `unsaid`: English words that a player of the Persian game got to see. Names are fine, anything else is a mistake.
4. *Deeper play for every role: the hard moments and the real decisions of the job.* Done: a working day for each of the 31
   jobs (`Shifts*.swift`), and a call to answer after each job of a film (`FilmCalls.swift`).
5. *Not just menus: a character I can walk about with, who does the work of every role.* Sixteen jobs can be done on the walkable set.
   More roles are wished for (road map, point 2).
6. *Whoever wants to make a real film comes here first and sees every stage as a simulation.* And *a mock-up for every area of a
   film, made from my own data.* Done as "Your own film": script, recorded lines, places built to their measures, clothes and
   props, storyboard, light and power, days, checklist, money, a PDF book. Two people at most stand in a scene.
7. *More control over my own film, and trying out what the equipment does.* Done in 1.4: the camera test with two cameras in front
   of my own scene, and an eye test.
8. *Decisions that change the story, with different endings, and famous scenes with another choice.* Half done: one can walk into a real
   scene, change it and see what that does (road map, point 5). Decisions with endings are open (point 4).
9. *Better sound, and small, realistic voices with a good Persian accent.* Recorded music, steps and rooms, voices made on the
   device, and stress in the right place since 1.3. The accent is still not that of a person.
10. *The interface right and exact on every device, no bugs, best practice throughout.* This never ends. Every screen has to be
    looked at in both languages on iPhone, iPad, Mac, Apple TV and Vision Pro; the handover says which were.
11. *More scenarios, more sets, more locations.* Half of it is done in 1.5: six new places, and 43 things for
    places of one's own. More places are written down in the road map, point 3.
12. *Everything comes from real films: story, words, scenes. No line that a machine has made up. Every film that makes no trouble with
    the law, and real scenes changed on purpose are welcome too.* Done since 2.3: twelve scenes from eight films, word for word, fifteen since 3.0, seventeen since 3.1 and eighteen from nine films since 3.2, nineteen from ten since 3.3, twenty from eleven since 3.5, twenty-one from twelve since 3.6,
    and all lessons and working days stand on them. More scenes are wished for (point 3). **Nothing new is invented.**
13. *The films in colour as well, and like in GTA: walk into the scenes, play, change things, see the different states, learn and understand
    why.* Done for all scenes: several prints of each film, and "Walk into the scene" (`StudioCore/Inside`). What comes next is in point 5.
14. *Voices that are better, more real and more varied.* Open, point 7. The real voices of the three sound films would be the best ones.
15. *Every job and every tool, and a mock-up for some of the work.* Sixteen jobs on the walkable set, 102 things in the rental house. More is wished for.

**Start with this, in this order**

1. `git log -5`, then see on the Actions page of the repository whether the last `Check` on `main` is green. If it is red, read
   its log and fix that before anything else. If it is green, the download page already has this version.
2. Ask me to connect and unlock my phone, put the game on it with `./install.sh phone`, and measure what point 1 of the road map
   says. With a free account the game stops opening after seven days, and this command brings it back.
3. Go on with the road map from the top: build one part, play it, look at it in both languages, and publish it before the next one.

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
  nothing copied out of a course or a book. Words of a film only when nobody has to be asked for it, with the proof in `FilmSource` and the
  whole text in `Docs/Transcripts`.
- No invented story and no invented line. A real scene may be changed on purpose, and then the game says so.
- Ask me before anything that costs money, makes something new public, or deletes what you did not make.
- When a player would notice a change, add a line in Persian and English to `Site/news.json`, under a new `id`.

End with a short, honest report: what you ran, on which device, what you did not, and what is next.
