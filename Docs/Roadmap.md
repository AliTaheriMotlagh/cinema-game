# Road map

Everything that was wished for and is not finished, with what is known about how to build it. What works already, how to build
and test, and the words that Persian uses are in [Handover.md](Handover.md); how the game is made is in
[Architecture.md](Architecture.md). Take a part out of this page when it is done, and put it into the handover.

The parts are in the order in which they would help a player most. **1 and 2 come first**: they are short, and the rest stands
on them.

## 1. See it on a real phone and a real Mac

Version 1.2 made an iPhone 16 Pro hot. It took 15.5 to 17.8 ms of the graphics chip for every picture, sixty times a second.
Since 1.3 the same picture costs 40 to 47 % less, the game asks for fewer pictures when nothing moves, and it draws less when
the device says that it is warm (`Pace`). In 1.4 that was measured on the phone itself: 30 pictures a second for a quarter of an hour,
"slightly warm" and never more.

What was learnt there: the graphics of a phone choose their own speed. They are about 70 % busy whatever is drawn, and take seconds
to go faster, so the time that a picture takes says nothing about being too slow. `Fineness` therefore only draws less when pictures
come late for five seconds.

- **Longer, and other screens.** Half an hour without a cable, a lesson, the rental house, a premiere. The phone has to be unlocked and
  in nobody's hand. Put the game on it with `./install.sh phone`, then:

  ```sh
  xcrun devicectl device process launch --console --terminate-existing --device <id> <bundle id> -- \
      -openFloor reel1 -walkOn -log
  ```

  Every line that begins with `frames` tells the pictures a second, the milliseconds and the heat. `-heat 0` to `-heat 3` acts as
  if the device were cool or hot. Never use `-freshStart` or `-bot` on somebody's own phone: they change what the player has
  reached. A phone may show 40 pictures a second while somebody walks, and 30 when it is warm. Whoever would rather have 60
  could get a switch: `Stage.isSmooth` is there, and nothing sets it yet.
- **Turning.** On the set the picture is there after every turn, on the real phone too. Still to be turned there: the title, a lesson, a
  premiere, the rental house. On the title the photographs were black after a while, most likely because the phone had switched its
  screen off; set Auto-Lock to "Never" and look again. Eight tests turn the simulator (`TurningUITests`), and all of them pass.
- **The menus at the top**, lying to both sides, next to the camera of the phone, in both languages.
- **The rest that a simulator does not have:** the microphone, moving the camera with the phone, two thumbs at once, what the
  hand feels, and the sound in headphones.
- **The Mac:** the frame time of the app itself, also with `-heat 2`.

## 2. Two more jobs on the set

`FloorTask.all` names them already, `FloorTask.ready` hides them. A job needs a `FloorGame` (the newest and clearest example is
`CallGame.swift`), a line in `SetDay.make`, at least three steps in `FloorTask.steps`, symbols in `FloorScreen.symbol(for:)`,
and its Persian. `FloorTests` then plays it in every scene, well and carelessly. Look at it with `stageshot day reel1 <folder>
--task set.match --every 8`, and at every thing whose name begins with `match.` from near by with `--near match.`. Play it on many days
(`--every 0 --seed 21`, `22`, …) before you believe in it: every job here was stuck on some day until that was done.

**`set.match`, "Match the last take", for Anna.** Since the last take somebody has moved things. Anna hands over a photograph
from the film camera, taken while everything was right.

- Three to five things are different, all of them in the picture and never two in one place: moved by 20 cm or more, turned by
  40° or more, gone (it lies on one of the two tables), one too many, or in another state (a full cup, a short candle, a lamp).
  `FloorPlan.shelves` has measured places on the furniture of the office, the living room and the alley. In the other sets things lie
  on the ground. A piece of a thing can be missing (`Exhibit.missing`, like the sandbag of a stand).
- The player holds the photograph up with the button of the viewfinder, small in a corner or as large as half the screen, and
  walks. A thing is taken, carried and put down like the box in `CallGame`, and the wheel turns it. Within 6 cm and 10° it is
  right, within 15 cm it is half right.
- After 40 seconds without a find Anna says where to look, after 60 an arrow shows it, and then it counts half.
- Her marks: found 3, how exactly 2, nothing else touched 1.5, in time 1. In the end both takes are cut together on the monitor.
  Whatever is still wrong jumps, and the player sees why this job exists.
- The craft: first the people (which hand, which sleeve), then what they touched, then what stands behind them.

**`set.looks`, "Last looks", for Helen.** Thirty seconds near a face, between "Last looks!" and "First positions!".

- The picture is the close-up of the film camera, large. Round buttons: puff, tissue, comb, lint roller.
- Two or three of these are wrong: the forehead shines, a strand of hair hangs into an eye, there is lint on a shoulder, a
  collar stands up. One thing belongs to the scene and has to stay: a scar, or the sweat of a hot day.
- `ActorState.powder` takes the shine off skin already. Too much of it looks like chalk, and that is a mistake too.
- The actor is nervous. One of three sentences helps, and it is not the one about the scene.
- Her marks: what the lens sees 3, not too much 2, what had to stay 1.5, a calm actor 1, in time 1.

**After these:** focus puller, dolly grip, sound mixer, digital imaging, wardrobe, producer, and the rooms of the editors. A
mirror, a make-up table and folding chairs in the hall. Speaking to the crew with one's own voice (hold a button, `Ear`
listens). A free set where the player puts up whatever is in the rental house. A power cut.

## 3. A story that remembers what you decided

The wish: a story like in the great interactive dramas, in which decisions on the set change the people, the film and the end.
Working title **"The Lantern"**. All of it is our own.

- **The story.** At the end of the wet alley stands a picture house that has been closed for years, the Lantern. It is to be
  torn down. Frank and his crew want to shoot a film for it and show it there on its last evening. The player begins as a runner
  and gets the work of whoever drops out, chapter after chapter.
- **A chapter** is one scene on the walkable set: people who want something, one job whose verdict counts, and one or two
  decisions with a clock of 8 to 12 seconds. To say nothing is an answer too.
- **Four things change:** the trust of every single person, the money, the days, and the film. Nobody sees a number. People show
  it: who trusts you stays after the bell, and who does not goes home in the middle of a set-up.
- **At least five endings.** A full house, and the Lantern stays. A good film, shown on a wall of the alley, because the house
  is gone. The house is saved by somebody who has cut the film anew, without your name. The crew has left, and you show what
  there is to one single person, who stays to the end. The film is never finished, and you clap the slate for the first one of
  Mina.
- **How to build it.** Data and pure functions in `StudioCore`: a node has a set, people, lines, a job or none, and choices with
  their effects; a state holds trust, money, days, the film and what was said. The tests walk through all of it: every node can
  be reached, every ending too, no way ends nowhere, and every decision comes back later. `SetDay` can play a node as it is.
- A page with the road behind the player and the turnings that were not taken, like the pages of `DirectorsPath`.

## 4. The same moment in two ways

The wish: take a famous technique, try it, change it (a two-shot into a point of view, a dolly into a zoom) and compare.

- The camera test (`CameraTestScreen.swift`) puts two pictures of one scene side by side already, but they are stills. The next
  step is two takes that run at the same moment of the same `Performance`, beside each other, or switched while they run.
- Candidates: dolly zoom, long take, low angle, crossing the line, whip pan, tilted frame, match cut, jump cut, slow push-in,
  walk and talk, silhouette, one lamp from below, one-point symmetry.
- Staged with our own actors, sets and words. A film may be named as the place where a technique became famous. Nothing of it is
  copied: no line, no music, no picture.

## 5. More for a film of one's own

- More than two people in a scene. `ScriptScene`, `AutoCrew` and `Performance` think of `a` and `b` in many places; the walkable
  set can already hold everybody.
- Several ideas for one scene side by side, and one of them goes into the film.
- Genres as a contract with the audience: what each of them promises, which light, lenses, pace and sounds belong to it, and
  what happens when it is broken on purpose. Mixtures and parodies too.
- Pictures for the lessons that are only questions or boards.

## 6. Voices

- **A better Persian accent.** Stress is right since 1.3 (`PersianStress.swift`). Still open: the short *e* that joins two words
  where the writing leaves it out, words that are written alike and said differently, the rhythm of long sentences, and breaths.
  Somebody who speaks Persian from childhood has to listen: `stageshot say x.wav "…" --voice parisa`.
- **Voices of real men in Persian.** They have to be small, run on the device, and have a licence that allows them here.
- **More to do with one's own voice:** call "Action!" and "Cut!" aloud, give an actor a note and hear the next take, cast by
  ear, make the noises of a scene with hands and mouth, read one's own script with the actors.

## 7. More equipment to switch on

Menus like those of the four cameras for a recorder, a lamp, a light meter, a monitor, a wireless link, a gimbal and a slate
with time code. They are of our own design and copy nobody's. A test bench: take a thing out of the rental house and try it on
the set. A tool box for real shoots: slate, depth of field, field of view, viewfinder, storage and power, the way of the sun,
teleprompter.

## 8. A real place from the camera of the phone

Walk through a real room with an iPhone that has a LiDAR scanner, and get a `Location` that can be lit and filmed: walls,
openings, furniture. Without such a scanner a photograph becomes the view behind a set. Import of USDZ and OBJ. It needs the
permission for the camera, a text that explains it, and somebody with the phone.

## 9. Practice without an end

Guess the lens, match a frame, match a light, cut on the breath, the shot of the day. Seeded with `Dice`, scored in
`StudioCore`, like the eye test (`BlindTest`).

## 10. How it looks

- **The faces.** They are game models from 2020: stiff lids, no wrinkles that come and go, little play in the cheeks. That is
  the largest gap to a large production. New heads with more expressions would help most.
- A title screen in the alley in front of the Lantern, with the name of the game over its doors and the player's own posters in
  the cases. Cards with pictures in the menus. A more artistic typeface for titles, under a free licence, for both languages.

## 11. Every device

- **Apple TV and Vision Pro:** nobody has looked at Persian, at the own film or at anything newer than 1.0 there. In the
  `Workshop` workflow: `play-vision tour-fa-pad tour-fa-tv tour-fa-vision tour-own-tv tour-own-vision`. The rented Vision Pro
  was so slow that its five runs have to be done again.
- **iPad and Mac:** `OtherDevicesUITests`, and the camera test, the eye test and the newest jobs on the set.
- **Large text**, and VoiceOver for one whole lesson.
- **Saving a film** (`App/Core/Exporter.swift`) should wait when the player leaves the game, and go on afterwards.
- A small companion for Apple Watch, if wanted: 39 of the 113 lessons are questions, boards and mixes that need no set.
  `StudioCore` runs on a watch as it is; `StageEngine` cannot, because watchOS has no Metal.

## 12. What needs a paid Apple Developer account

TestFlight (the way is in the handover), progress in iCloud, Game Center, and SharePlay for a premiere with friends. Without it
the game runs seven days on a phone and then has to be put on it again with `./install.sh phone`.

## Small things

- A name typed in Persian on a Mac, the boom lesson, and the days in the PDF of one's own film have not been looked at.
- Very long lists in that PDF could run over the edge of a page.
- `Tools/ci/round.sh` has no tours for `house`, `voices`, `menus` and `floor`.
- Motions that nobody uses can be taken out of `Content/clips.*`.
