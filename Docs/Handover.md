# Handover

Where the game stands, what is left, and how to go on. How it is built is in [Architecture.md](Architecture.md), and everything
that is not finished, with a design for each part, in [Roadmap.md](Roadmap.md).

## Start on a fresh copy

An older folder called `cinema-game` on a Mac that has no `.git` in it is not this repository. Leave it alone and clone
next to it:

```sh
git clone --single-branch https://github.com/AliTaheriMotlagh/cinema-game.git ~/RollCredits
cd ~/RollCredits && ./install.sh        # opens Xcode; `mac` behind it puts the game in Applications, `phone` on a connected iPhone
```

A normal clone needs about 400 MB and a build another 2 GB. On a Mac with 8 GB of memory run
one thing at a time: package tests, or one simulator, or one build.

`Content/` is finished: nothing in the assets has to be cooked to build the game.

## What works

**On set** (`App/Floor`, `StudioCore/Floor`) is a studio to walk about in with a body of one's own, on glass, with keys, a mouse or
a controller. Sixteen jobs can be done there in twenty-one real scenes: walking into the scene and changing it, finding the place of the film's own camera, acting, fetching, slate, boom, key
light, camera, pulling focus, watching the picture and bringing the card home, pushing the dolly, getting the set ready and calling the roll, matching the last take, last looks, and directing. Each has its steps, somebody who shows it, a verdict by the crew, dailies on
the monitor, and a way into the film builder.

Seven kinds of lesson, 113 lessons for 31 jobs, the director's road with five shooting days, a working day for each of the
31 jobs, twenty-one stories from twelve real films, ten jobs in the film builder with a call to answer after each, premiere,
reviews, credits, export and sharing. All of it in English and in Persian, with one switch on the first screen. The actors and the crew speak both
languages, with voices that the game brings along and makes on the device (`SoundLab/Speech`, `Content/voices`).

**Real films** (`FilmStories.swift`, `FilmScenes.swift`, `Originals.swift`, `Prints.swift`, `CutGame.swift`) are new since 31 December 2026, and they are what the
owner of the game wants above all: no invented story, no invented line. Twenty-one scenes from twelve films that nobody has to be asked for are played
word for word, with the cards of the silent ones, the places of the camera and the cuts of the film, and for many cuts a sentence on why. The words are
compared with `Docs/Transcripts` by a test. Each film hangs on the projector in several prints (as it was, black and white, the baths of the
twenties, two and three strips, in colour), each with its reason, and the screen says which colours are ours. `CutGame` stops the film at its cuts and
asks what comes next. Which films, and why they are free, is in [Films.md](Films.md); how another one gets in, in
[Architecture.md](Architecture.md). The invented scripts of 2.0 and before gave way to them (`Story.retired`), the last five in 2.3, when the lessons, the working days and the days of directing moved
to real scenes: nobody is offered them any more, and only a film that a player had saved with one of them still opens.

**Mix the sound** (2.9; `StudioCore/Floor/MixerGame.swift`, `FaderStrip` in `App/Floor/FloorDesk.swift`) is the recorder on the set. The levels are real ones: how loud somebody
arrives comes from `FloorWorld.delivery`, which also makes the voices themselves louder and softer, and `world.mix` puts the fader of the player on the voices in `SoundStage`.

**What has been changed?** (2.8; `StudioCore/EyeTraining.swift`, `App/Screens/EyeScreen.swift`) is practice for the eye: a moment of a film, and beside it the same moment with one thing
changed. Five questions make a round, each from another scene, and the number of the round decides them, so nobody runs out of them. The door is on the shelf of famous films; `-openEye` opens
it, `tour-eye-fa-lying-on-small` photographs a round, and the same two pictures (`TwoPictures`) compare one's own version with the film on the set.

**Walk into the scene** (`StudioCore/Inside`, `App/Floor/InsideDesk.swift`, the job `set.inside`). The actors play the scene round the player, again and again. On
the desk lie eight stations: light, camera, lens, movement, hour, colours, acting and cuts (movement and acting since 2.8; `InsideMove.swift`), each with several ways and the reason for every one. A lamp can also be
carried: it goes where the player goes (2.9; `Variation.hand`, `Version.lamp`). Four needles say what it
does to whoever watches. Frank asks for a feeling, one after the other, and there is always more than one way to it. Crosses on the floor show where the camera of
the film stood; whoever steps on one looks through it and reads why. One key changes between the film and one's own version,
and the one beside it lays both next to each other at the same moment, with what has been changed and what it does (2.8; `Beside.swift`, `FloorBeside`).
Another one, "Keep it as a film", makes a film of one's own out of the version (2.2; `InsideKeep.swift`, `KeepKey`): it stands among the films, and can be cut, dubbed and shown.
A small glass, and an iPad that stands, have a desk of their own (`App/Floor/InsidePhone.swift`): it shows one thing at a time, what is wanted at the top, the picture beside it, what to
do next along the lower edge, and the key to begin with glows. The key that glows leads on until the wish is met, also after somebody has changed everything
(`InsideGame.help`). A phone keeps the game on its side, so the upright form of this desk is for an iPad and its narrow windows.

**What would you have done?** (`Crossroads.swift`, `CrossroadScreen.swift`, new in 2.6). Twenty-three things that really had to be decided while the twelve films were made. The player stands in the
place of Keaton or Ohanian, takes one of three ways, and then reads what they did, what came of it, what can be learnt from it and where it was read. `Way.Kind` keeps apart what they
did, what they tried first, and what is only a guess; the screen says which is which. There are no points, only how often somebody went the same way. The doors are on the shelf, on the card of a film
and on the board of a film that is being made. `-openCrossroads general` opens one, and `tour-decisions-fa-standing-on-pro` photographs all of them. Whoever adds one reads the facts at a source first
and names it.

**Find the shot** (`FinderGame.swift`, job `set.finder`, new in 2.7). The scene stands still, a picture of the film hangs in the corner, and the player looks for the place, the height and the
lens of its camera with a finder in the hand. `Gap` measures how far one picture is from the other: where people and walls lie in both of them, and in what they differ. `advice` says the one
thing to do next, and above all the one that everybody has to learn once: a face can be as large as in the film and the picture still be another one, because the feet stand in the wrong place. It is only asked for
places that somebody on two feet can reach; over a table the finder is held out. In the end the scene goes on, and one key changes between the film and one's own picture.

**The famous films** (`Classics.swift`, `ClassicFilms.swift`, `ClassicLessons.swift`, `ClassicScenes.swift`, `App/Screens/ClassicsScreen.swift`) are
new in 2.0. A `Classic` is a film with its title, year, director and a sentence on why people still talk about it. A `Homage` ties one
place in the game to one film: what the film does there, and what to look out for. Every scene, lesson, working day, decision,
job on the set and rule has one, and a test says so. Whoever adds a scene or a lesson adds its homage, with facts read at a source
([Films.md](Films.md)). Of a film that has an owner the game holds no picture, line, music or poster. `Classic.ofTheDay` picks the film on the first
screen.

**Finding one's way** (`RootView.swift`). The title shows every room, and nothing is behind anything. Below the way back stands a
way home as soon as somebody is two rooms in (`BackButton().inCorner()`). A list that leads to pages goes into `Returning`, and then
opens where its player left it (`Game.marks`). On a Mac the menu Go has a key for each room.

**Two rules** came with them. `.still` locks every camera where it holds its people for the longest (`AutoCrew.locked`), and `.apart` never
lets two people share a picture (`CrewApart.swift`): the crew tries places round the partner until nobody walks into the frame,
and otherwise stands where the partner stands. Some stories have a rule of their teacher (`Story.theirRule`), offered as a switch on
the page of the film.

**Eleven places.** Office, living room, alley, desert and studio were there from the beginning. Since 1.5 there are a café, an interview
room, a hospital corridor, a classroom, an old house with a courtyard, and a roof over the city. The scenes of the real films stand in
them, and some stand in a place that is not quite theirs (road map, point 3). 43 things from them can be put into a place of one's own. How to make another one is in
[Architecture.md](Architecture.md), under "Adding a place".

**The rental house** (`App/House`) has 102 models of real equipment: walk round them, take them apart and put them together,
load the van, find what is missing, name them. **The menus of four cameras** can be switched on there, with eleven tasks from
the set (`CameraMenu.swift`). **The dubbing room** (`App/Voice`) has five games for the ears and for the player's own voice:
the game follows a spoken line word by word, hears which word carries it and how it was said (`Ear`, `Heard`,
`VoiceRoom.swift`). Above them stands the work itself: a line of a film, spoken again while its picture runs. The room listens on the
device; what is said in a game is thrown away, and what is said for a film stays with the film.

**The cutting room** (`App/Films/Cutting`, `Cutting.swift`, `SceneSound.swift`, `FilmSound.swift`) is new in 1.6. One scene, one timeline and five
pages: Edit, Dub, Sound, Music, Mix. What can be added stands on the left, the picture in the middle, and what can be done with the
touched thing on the right. Every change can be taken back.

**A film of your own** goes from the first sentence to a plan for the real set: script and recorded lines, real places built
to their measures and walked through at any hour, clothes, props, storyboard with lens and distance, light plan with watts,
days with call times, a list of what is easily forgotten, what you own, money, and all of it as a PDF to print.

**The camera test** (`CameraTestScreen.swift`, `CameraTest.swift`) opens from the page of a film. Two cameras stand in front of the
player's own scene, and each of them can have another sensor, lenses, iris, shutter, ISO, filter, shape and look. The picture stays as
large and as bright as it was, so nothing but the choice is seen, and whole sentences say what it means for the crew. The better one
shoots the film (`SceneWork.package`; the crew frames and exposes with it from then on). Beside it is an eye test: five pairs of
pictures with one difference each (`BlindTest`).

**It stays cool.** `Pace` decides how many pictures a second a screen needs and how finely they are drawn: nothing while nobody can see
the picture, few when nothing moves, and less of both when the device says that it is warm. `StageRenderer` makes the same picture for
40 to 47 % less than in 1.2.

What was run, and where, is in the table below. Up to 1.1 GitHub's Macs did all of it; simulators are not devices.

| Where | What was run | What came of it |
|---|---|---|
| The engine on a Mac | 180 package tests (241 in version 1.2): film science, every lesson won, every working day mended, every film made and judged, own films, both languages, picture, sound | all pass |
| iPhone 17e, iOS 26.5 | 8 runs by touch: first launch to a finished lesson, both languages, a board, a shooting day, a day on the job, a film up to its movie file, an own film up to its book, every station both ways | 7 passed. The one through both languages did not get out of a Persian brief. The way out had been there; the button of the set under it stood in its way (`BackButton`). Repaired on 26 December |
| iPhone 16 Pro, iOS 27.2 | every kind of screen photographed, and the own film in both languages | looked at, one by one |
| iPhone 17e | the Persian game and the Persian own film photographed | looked at, one by one |
| iPhone 17e, iOS 27 (version 1.2) | 11 runs by touch, two of them on the walkable set: a newcomer's first day, and a scene played and put into a film | all pass, pictures looked at in English |
| Mac (version 1.2) | 241 package tests, and all five jobs on the set played by a machine; the acting job in Persian; what is heard written to a file and measured | all pass, nothing distorts, 51 frames a second |
| iPhone 18 Pro, iOS 27 (version 1.3) | 11 runs by touch, and 8 more that turn the phone and leave the game and come back; every top menu looked at on a phone that lies down, in both languages | all pass, and the picture is there after every turn |
| iPhone 18 Pro, iOS 27 (version 1.4) | 6 runs by touch: the camera test with its eye test, both ways to a film, a scene on the set, both languages, every station both ways. The new job played in Persian and in English | all pass, 30 pictures a second in the simulator |
| Mac (version 1.4) | all package tests, and every job on the set played by a machine in all eight scenes, on two to four different days each | all pass. Three jobs got stuck on some days and were repaired |
| A real iPhone 16 Pro (version 1.4) | about 15 minutes on the walkable set and the title, on the cable, somebody playing part of the time; turned on the set; the menus at the top of the set, in Persian | 30 pictures a second throughout. iOS called it "slightly warm" and never more. The picture was there after every turn. 1.2 had made this phone hot, with 60 pictures a second at 15.5 to 17.8 ms each |
| Mac (version 1.5) | all 280 package tests; every job on the set played by a machine in all 17 scenes, on three or four different days each, and the job "Get the set ready" on ten; every film of the six new places shot by the crew | all pass. On the way five things were repaired: people who swung to and fro in front of a narrow gap, a pole holder who walked through the picture, a cable that lay where nobody can get to, a lamp that stood in the picture for ever, and light that stayed when its lamp was carried away |
| iPhone 17e, iOS 27 (version 1.5) | 2 runs by touch: every scene on the board and every script, and new furniture put into a place of one's own and walked round | all pass, pictures looked at in English |
| A real iPhone 16 Pro (version 1.5) | the board of sets, and half a minute each in the courtyard and on the roof, in Persian | 30 pictures a second. It stayed cool in the courtyard, and "slightly warm" on the roof |
| The same phone, a little later | the title, a lesson and the rental house in Persian, another lesson in English and the dubbing room in Persian, each turned to both sides | the picture is there after every turn, the menus at the top are right, 30 pictures a second, cool |
| A real iPad Pro 11 of 2018 (version 1.5) | about five minutes in all: the courtyard, the title, the board of sets, the scripts, a lesson in both languages and the camera test, standing and lying | 39 to 40 pictures a second while walking and 30 otherwise, 10 to 14 ms each, cool all the time. **In a lesson the picture was a stamp in a corner, or cut off, after a turn.** Repaired and looked at on the simulator; the repaired game is on the iPad, but nobody has turned it there yet |
| iPad Pro 11, iPadOS 27 in the simulator (version 1.5) | the 9 tests that turn the device, one of them new: the picture has to be on the glass and large after every turn. A lesson, the rental house, an item, the dubbing room, the title, the set at work and the camera test looked at, standing and lying | all pass, all right |
| iPhone 16 Pro, iOS 26.5 in the simulator (version 1.5.1) | `Tools/away.sh`: the cutting room, the walkable set, a lesson, a mix and the dubbing room, each left twice for another app; pictures before and after compared | the same game with the same number and the same screen every time. It holds 33 to 154 MB while it is away, out of 84 to 294 |
| iPhone 17e, iOS 26.5 in the simulator (version 1.6) | by touch: every page of the cutting room, a line dubbed with the microphone allowed and with it refused, another app in the middle of a recording, a finger on the colour wheel | all pass. A simulator hears nothing, so every take ended with "Nobody was heard" |
| iPhone 16 Pro in English, iPhone SE and iPad Pro 11 in Persian, Mac, Apple TV and Vision Pro in English, all but the Mac in the simulator (version 1.6) | the title, the dubbing room, the board of a film, the colour desk and every page of the cutting room photographed with `Tools/tour.sh … cut` | looked at, one by one. Repaired: Persian lines that showed their end and not their beginning on a clip, names that meant something else in Persian, a heading under the way out on the smallest phone, a mixing lesson that stood above the glass there, and meters in another order than their faders |
| Mac (version 2.1) | all 338 package tests; 5 runs with a mouse and the menu bar; walking into a scene photographed in Persian from the call sheet to the card at the door; what is heard with the music switched off, written to a file and measured | all pass, looked at. With the music off nothing of it is left (−120 dB). The jobs on the set were played by a machine in all twenty scenes |
| iPhone 17e and iPhone 16 Pro, iOS 26.5 in the simulator (version 2.1) | walking into a scene in both languages, photographed step by step, on the side, and with a copy that stands on the narrowest glass there is; the pages of the real films, every print of two of them and the game of cuts in both languages; by touch, every key and every way of the desk, a wish fulfilled, a talk, a hint, a cross, a break and the card at the door (`InsideUITests`, which also says when one thing lies on another or hangs over the edge) | looked at, one by one. Repaired: the wish that nobody could get back to after everything had been changed, a cross that could only be looked from when nobody stood nearby, a row of ways that hid its neighbours, two buttons in the colour of a lamp at once, and words over a title card that nobody could read |
| iPad Pro 11, iPadOS 26.5 in the simulator (version 2.1) | the same walk in both languages, standing and lying, and the touch test in Persian, standing | looked at. An iPad that stands has the calm desk of a phone since then. Repaired on one that lies: words on the keys that were cut off although there was room, the hint for the right thumb over the needles, and an arrow behind the desk |
| Mac (version 2.9) | all 362 package tests, the fifteen jobs on the set played by a machine in every scene; 5 runs with a mouse; walking into a scene, the eye practice, the recorder on the set and the eighteen decisions photographed in Persian | all pass, looked at. Repaired: Persian rows cut off by the room for a scroll bar, a long caption under the needles, and a sound mixer who sat in the picture in the cemetery |
| iPhone 17e and iPhone 16 Pro, iOS 26.5 in the simulator (version 2.9) | the recorder, the eye practice, the decisions and the walk into a scene with moves, acting, the lamp in one's own hand and both versions beside each other, photographed step by step in both languages | looked at. Repaired: strips of scenes that ran into each other on the board, reasons that began below the glass, and a way on that was hidden under a long reason |
| iPad Pro 11, iPadOS 26.5 in the simulator (version 2.9) | the tests that turn the device, the set among them; the eye practice and a walk into a scene standing in Persian, the recorder, the finder and the decisions lying | all pass, looked at |
| Mac (version 3.0) | all 363 package tests, with the three new scenes of *Haji Agha* in every job they can have; each of their shots photographed and laid beside the film; a lamp, a camera on rails and a walk into the new scenes photographed step by step in both languages | all pass, looked at. The crew’s light came from the wrong side in the last scene and was turned round. Repaired as well: beside the open door of the hall the picture grew nearly black, because the eye settled for the day outside, and a premiere stood still in the dark when another film had just been left |
| Mac, and iPhone 17e in the simulator (version 3.1) | all 367 package tests, with the two scenes in the vault of the Phantom in every job they can have; each shot of both photographed and laid beside the film; on the phone the film, a walk into the second scene and the lamp at the organ photographed step by step, in Persian and English | all pass, looked at. The crew’s light came over his shoulder and left the mask dark, and was brought round; light got into two mouths from the inside; a wish of the director could not be met often enough, and asks for something else now |
| iPhone 17e, iOS 26.5 in the simulator (version 3.1) | the two tests by touch that failed once on the way to 3.0: the first day on the set, and a walk into a scene in Persian lying down | both pass. The second looked at a card while it was still moving, and now waits for it; the first failed once and never again, and from now on a fault says what was on the glass |
| Mac, and iPhone 17e in the simulator (version 3.2) | all 371 package tests, with the hall of the castle in every job it can have; each shot of the arrival laid beside the film; a walk into the scene photographed step by step on both, in Persian, lying down | all pass, looked at. The player began up on the landing with the eye in the count’s cape, and begins before the stairs now, where both of them can be seen; with a pillar at one’s back the eye still turns to the scene |
| Mac, and iPhone 17e in the simulator (versions 3.3 and 3.4) | all 375 package tests, with the corner of the flower shop in every job it can have and with the sixteenth job in every scene; each shot of the end of *City Lights* laid beside the film; a walk into the scene, and a whole day at the monitor, photographed step by step in Persian on both; the film behind the first menu in all ten films, standing and lying down | all pass, looked at. The rose goes from one hand to the other; the sun was lowered until it came under the brim of his hat, and her hair was white before it was given its colour; light got into two mouths from the inside; the eye behind the player ran into a lamp; on a phone the heads in the film were hidden behind the buttons, and the picture stands a little lower now |
| Mac, and iPhone 17e in the simulator (version 3.5) | all 377 package tests, with the laboratory in the tower in every job it can have; each shot of “It’s alive” laid beside the film; a walk into the scene photographed step by step in Persian, on both | all pass, looked at. The hand jumped when it began to move; whoever had the camera held it through the wall of the tower; the sound recordist stood in the picture for seconds; the face of the doctor was lost behind his hair, because what somebody looks at from their mark was written down and never done |
| Mac, and iPhone 17e in the simulator (version 3.6) | all 381 package tests, with the premiere in every job it can have; each shot of the end of *A Star Is Born* laid beside the film; a walk into the scene photographed step by step in Persian, on both | all pass, looked at. Under the awning it was night until it got its own lamps, and red was a shout until the print was told to speak; a lamp and a microphone went to the car, where nobody says a word, and wait at the microphone now |
| Apple TV 4K and Apple Vision Pro, 26.5 in the simulator (version 2.8) | every kind of screen and the decisions photographed, the TV and a walk into a scene in Persian, Vision Pro in both languages | looked at. Repaired: the caption under the keys and a row of keys over the column beside it (TV), a label in the wrong order in Persian, and strips that ran into each other (Vision Pro). By remote and by pinch nobody has played the new parts |
| Mac | 5 runs with a mouse and the menu bar, the own film among them. The Persian game and the English own film photographed | all pass, 50 frames a second |
| iPad Pro 11 | the same 8 runs by touch as on the iPhone, and the Persian own film photographed, standing up | 7 passed, and the one through both languages failed as on the iPhone |
| Apple TV 4K, tvOS 27.2 | 5 runs with the remote alone, the own film among them, and every kind of screen photographed in English | all pass, looked at, 18 frames a second. **Nobody has looked at Persian or at the own film there** |
| Apple Vision Pro, visionOS 27.2 | builds, and every kind of screen photographed in English | what could be seen is right. The rented Mac was so slow that eight jobs of the film and the premiere show only the rehearsal, and all 5 runs with a pinch ended because the simulator no longer answered. **They have to be run again. No Persian and no own film looked at yet** |
| Archives for the App Store | iPhone and iPad, Mac, Apple TV, Vision Pro, unsigned | all four complete: version, icons, shaders, sets, privacy and encryption answers |

Most frame rates come from simulators on rented Macs without a graphics chip of their own. Real devices are faster. What the
renderer does when one of them is not is in `Pace.swift` and `Fineness`.

## What nobody has checked yet

- Going to another app and back on a real phone (new in 1.5.1). The simulator does it without fault, but it never runs out of memory and
  has no telephone calls. What the player's phone wrote down when the game was closed was never seen.
- The cutting room (new in 1.6) on any real device: whether a finger finds the yellow ends of a clip on a small phone, and whether the count and
  the picture stay together when a real microphone is open. The delay of a loudspeaker over Bluetooth is not taken into account.
- A real iPhone for longer than a quarter of an hour, without a cable, and in the menus of the cameras and a premiere.
- A real iPad for longer than five minutes, and a lesson there that is turned, with the repair of the lost picture in it.
- Walking into a scene and the colours of the real films (new in 2.1) on any real device: whether two thumbs find everything on the desk, and how warm it gets.
- A real Apple TV or Vision Pro at all, and on any device the gyroscope, haptics, the voices of the device, and lamps that go past white.
- The camera test and the job "Get the set ready" on iPad, Mac, Apple TV and Vision Pro. They were played on an iPhone only.
- A real microphone. The own film and the dubbing room record lines (`VoiceTape`), and no simulator has anything to say into
  it. Only the voices of the game itself were measured, and four that it does not know.
- What the new voices sound like to somebody who speaks Persian or English from childhood.
- The production book on real paper. It was opened as a file and looked at, not printed.
- Dragging on Apple Vision Pro. In its simulator a test cannot even move Apple's own slider, so rings were turned with the
  buttons beside them, and the camera, the floor plan and the colour wheel still have to be pulled by a real hand.
- An Intel Mac cannot run the game: the renderer needs Apple silicon.
- VoiceOver was given labels and values everywhere, but nobody has played a lesson with it.
- The licence of the AgX curve was read in other projects that quote it, because its own page did not open.

- The walkable set with two thumbs at once, with a real controller, and the sound of it in headphones.
  On an Apple TV the jobs that need both hands ask for a game controller.

## What is left, in order

The road map has the details and a design for each of these. In short:

1. **On the real phone:** the screens beside the walkable set, microphone, haptics, half an hour without a cable.
2. **More jobs on the walkable set:** wardrobe, producer. Sixteen are there.
3. **More real films, and the places they need:** more of the eight, one that was made in colour, famous silent ones, and a street that joins all sets.
4. **Decisions change real films:** eighteen real ones can be made since 2.6. Next: playing the way that nobody took.
5. **Walk into the scene, what comes next:** carrying a lamp by hand, another way to play it, two takes side by side.
6. **More for a film of one's own:** more than two people in a scene, several ideas for one scene, genres.
7. **Voices:** the voices of the films themselves, a better Persian accent, real male voices, and more to do with the player's own voice.
8. Menus for more equipment, a real room from the scanner of a phone, practice without an end.
9. New heads with more expressions, a title in front of the picture house, a more artistic typeface.
10. Apple TV and Vision Pro in Persian, `OtherDevicesUITests` on iPad and Mac, large text.
11. What needs a paid Apple Developer account: TestFlight (see below), iCloud, Game Center, SharePlay.

## Ways of working that kept it healthy

- `main` is always playable. A push without `[skip ci]` runs `Check`; if it passes, a release and the download page follow. It takes
  an hour to an hour and a half, and another push without `[skip ci]` in the meantime stops it, so wait until the release is there.
- GitHub builds with an older Xcode than the newest. Its compiler gives up on long sums that mix literals, `Float` and `Double`: take
  short steps with a type for each.
- Never weaken a test to get green. The tests play every lesson and every film, so a red one is usually a real fault.
- Scoring stays in `StudioCore`, in pure functions, with tests. Views show; they never decide.
- An answer to a lesson never shows the crew's own lamps and boards (`gearInShot`). The tests look for them.
- Every sentence a player reads goes through `say("…")` or `.said`, in English. Its Persian belongs in
  `Packages/CinemaKit/Sources/Wording/Resources/fa.json`, and a test fails when one is missing. Rows of words get `.reads()`,
  and whatever has a real left and right, like a floor plan, gets `.keepsItsSides()`.
- Persian is written, not translated. Say what is meant, finish the sentence, and make clear who speaks, what happens and what
  the player has to do: «چون، برای همین، تا». The player is «تو». Whoever speaks aloud says it the way people talk («می‌خوام، بذار، رو، اگه»),
  and whatever stands in «…» in a call is spoken by the caller. A situation ends with a question: «چه کار می‌کنی؟». English sayings
  are never put into Persian word by word. A trade word that comes for the first time is explained in brackets.
- Persian film terms stay the same everywhere. scene of a script سکانس, set صحنه, shot نما, take برداشت, on the slate «سکانس ۵، پلان ۲، برداشت ۱»,
  to print a take نگه داشتن, cut کات, timeline خط زمان, a clip تکه, split برش, a take of a line برداشت, fader فیدر, a mood of the music حال, the company گروه فیلم, preparation/shooting/finishing پیش‌تولید، فیلم‌برداری، پس‌تولید, script فیلمنامه, wide نمای باز, medium نمای متوسط, close-up نمای نزدیک, cowboy نمای آمریکایی, two shot نمای دونفره,
  over the shoulder نمای روی شانه, insert اینسرت (جزئیات), setup چیدمان, frame قاب (never کادر), a still فریم, the line خط فرضی, thirds یک‌سوم,
  eye line خط نگاه, blocking میزانسن, breakdown into shots دکوپاژ, continuity راکورد, iris دیافراگم, stop استاپ, key/fill/back/rim نور اصلی، پرکننده، پشت، لبه,
  flag فلگ (پارچه‌ی سیاه), silk سیلک (پارچه‌ی سفید نازک), diffusion دیفیوژن, gel ژلاتین, haze مه, sandbag کیسه‌ی شن, C-stand سی‌استند, ballast بالاست, false
  colour رنگ کاذب, white balance وایت‌بالانس, a look حالت رنگ, grade اصلاح رنگ, prime لنز فیکس, finder چشمی (ویزور), monitor مانیتور, gain تقویت صدا (گین),
  room tone صدای خالیِ اتاق, foley صدای قدم و وسایل (فولی), a note to an actor راهنمایی, a note in a review نکته, gaffer سرپرست نور (گفر), key grip
  سرپرست گریپ, focus puller فوکوس‌پولر, clapper loader مسئول کلاکت, boom operator متصدی بوم, script supervisor منشی صحنه, first AD دستیار اول کارگردان,
  call sheet برگه‌ی آفیش, slate کلاکت, trailer آنونس, rough cut راف‌کات, dailies راش‌ها, subtext زیرمتن, pitch پیچ (معرفی کوتاه), projectionist آپاراتچی. The calls:
  «صدا!»، «صدا رفت.»، «دوربین!»، «دوربین رفت.»، «حرکت!»، «کات!». A heading reads «خارجی. … . شب» or «داخلی. … . روز».
- The Persian voice says a word as `Speech/PersianStress.swift` stresses it. A word it says wrongly goes into `Content/voices/fa.words`,
  a noun that looks as if an ending leaned on it into `fa.nouns`. A bar at the end of a taught word means that no small e follows it. `stageshot read` shows how a text is read, and
  `stageshot say x.wav "…" --voice parisa --melody yes` how high and how long every vowel is.
- A good decision is seldom free. One answer in `Shifts*.swift` and `FilmCalls.swift` is the wise one, nearly always at a
  price, and tests see to it.
- Anything that can wake slowly, like the voices, stays off the main actor. A picture that stops is worse than a late line.
- What a real place looks like is made by `SetBuilder` while the game runs. It took 0.1 to 0.3 seconds on a
  server, and nobody has timed a phone, so call it when somebody has stopped moving things, not while they do.
- After touching the picture, run `stageshot` and look. After touching a screen, run `Tools/tour.sh` and look.
  `stageshot day SCENE <folder> --task set.X` plays a job on the set and photographs it, and `stageshot eyes <folder>` takes the pairs of the
  eye test. A still with 2 to 8 `--samples` breaks a soft background into copies: take 1, or 32 and more.
- `Tools/persian.py` adds sentences to the dictionary and checks them, and lists the ones that a run of the tests has missed.
- Add a line to `Site/news.json` when a player would notice the change.

## Building and testing

| What | How | About |
|---|---|---|
| Engine, lessons, films | `cd Packages/CinemaKit && swift build -c release --build-tests && swift test -c release --skip-build` | 4 min on an M1, then 30 s |
| Screens by touch | `xcodebuild test -project RollCredits.xcodeproj -scheme RollCredits -destination 'platform=iOS Simulator,name=iPhone 17e'` | 10 min |
| Every screen as a picture | `Tools/tour.sh <simulator> <RollCredits.app> <folder>`, with `full` for every lesson, `days` for the shooting days, `own` for a film of one's own, `house`, `voices`, `menus`, `floor`, `films` or `inside`, `quiet` to measure on the tape that the game is silent when it should be, and `fa` for Persian | 6 to 20 min |
| Large stills | `cd Packages/CinemaKit && swift run -c release stageshot living living.png --width 1920 --samples 16` | seconds |
| Style | `swiftlint --strict && swiftformat --lint .` | seconds |

On GitHub, the `Workshop` workflow runs any list of these phases on one Mac and puts logs and pictures on the branch
`workshop-results`, which it makes when it is not there: `ios mac tv vision devices archive package lint shots stills pictures play-small play-pad play-mac play-tv
play-vision tour-small tour-pro tour-large tour-pad tour-mac tour-tv tour-vision tour-days tour-fa tour-fa-small tour-fa-pad
tour-fa-mac tour-fa-days tour-fa-tv tour-fa-vision tour-own tour-fa-own tour-fa-own-pad tour-own-mac tour-own-tv tour-own-vision voices install pack`. It works on the branch it was started on.
One long walk has a name that says it all: `tour-inside-fa-lying-on-small` is what to walk through (`inside`, `films`, `quiet`, `decisions`, `eye`), the language, `lying` or `standing`, and
`small`, `pro`, `pad` or `mac`. A scene goes behind a dot: `tour-inside.screen1-fa-lying-on-small`, `tour-dolly.cure1-en-lying-on-pro`. One run by touch alone is `try-` and its name: `try-testBothLanguages`, `try-InsideLyingInPersian`. `-on-pad` behind it tries it on an iPad. A
`standing` phone is a copy that may stand, for the upright desk on the narrowest glass. Say `image: macos-26` when a Mac with the newest Xcode does not come: that one starts at once, and has the same compiler as `Check`.
In a commit message `[again lint]` asks
for a phase once more, `[follow next]` sends the Mac to another branch, and `[enough]` sends it home.
Never merge into a branch while a Mac works on it. Its copy has no history, so it reads the messages of the whole other side, finds an old
`[enough]` among them and goes home.
The branch holds nothing but those logs and pictures, over a gigabyte by now. Nothing needs it, so delete it whenever you like.
The same goes for the branches `own`, `next` and `probe`: `main` has everything that was in them and works.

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
