# How Roll Credits is built

## The layers

```
App            SwiftUI screens, one target for every platform
  Screens      title, crew list, lesson frame
  Stations     the seven kinds of lesson
  Films        the film builder: ten jobs and the premiere
  House        the rental house: equipment to walk round, put together and switch on
  Floor        the walkable set: a body of one's own, the crew, their jobs, and the desk for whoever walks into a scene
  Films/Cutting  the cutting room: one timeline with a page each for picture, dubbing, sound, music and mix
  Voice        the dubbing room: the way to a film's lines, and games for the ears and for the player's own voice
  Core         the game's memory, the live stage, sound, playback, export
  Kit          controls and the look
  Platform     the few places where platforms differ
CinemaKit      a Swift package with no user interface
  StudioCore   lessons, goals, scoring, film projects, the automatic crew, the critics
  StageEngine  the Metal renderer
  StageModel   what stands on a set: camera, lamps, actors, performances
  SoundLab     voices, recorded and made sounds, music, mixing, loudness
  Wording      every sentence, in English and in Persian
  FilmScience  optics, exposure, colour, composition: pure maths
```

A layer only knows the ones below it. Everything from StudioCore down can be tested without a screen, and most of it
without a GPU.

## Ideas that hold it together

**A film is a list of decisions, not a picture.** `FilmProject` stores who was cast, where the lamps stand, what the
operator's hands did and where the cuts fall. The picture is made from those every time it is shown, so any job can be
reopened at any moment, graded again, or exported at a higher quality.

**A take is a recording of the hands.** `CameraTake` keeps seven numbers thirty times a second. All takes of a scene share
one `Performance`, so any two of them cut together.

**The renderer measures, the rules judge.** `StageReading` collects what instruments would read: stops on a face, where
the eyes sit, how sharp they are. A `Goal` compares a reading with a range. `Scoring`, `Review` and `Critics` are pure
functions of those numbers, with tests. No view decides whether something is good.

**The crew can do everything.** `AutoCrew` and `CrewCall` light, shoot and cut a scene from the script alone. That is what
lets a player take one job and leave nine, and it is also how the tests prove that every lesson can be won and every film
finished.

**Directing is verbs.** A `Reading` gives lines a verb (to beg, to corner, to brush off), and the verb decides the voice, the
face and the pauses. Films, lessons and shooting days all play a scene from the same reading, so a note changes what is
seen and heard, and the critics judge how the scene turns.

**A shooting day is a machine without a screen.** `ShootingDay` knows the clock, the actors' tempers, what goes wrong and
what is in the can. `FloorStation` only shows it and acts it out. The tests play whole days in milliseconds, well and badly.

**A road can pass through many jobs.** `DirectorsPath` gives the director twelve chapters whose lessons partly belong to
other jobs. A lesson passed there is passed everywhere.

**A day on the job is a list of calls.** `Shift` gives every role one day: three `Dilemma`s and one piece of work, which is
a lesson that something has happened to (`Mishap`). `DayBook` keeps what is left of time, money, crew and film, and scores
the day against the best and the worst one possible. `FilmCalls` uses the same calls while the player makes a film. The
tests play every day well, badly and not at all, and prove that every spoilt set can be mended.

**Somebody's own film is a film like any other.** A `Story` with faces is one that the player wrote. `OwnFilm.swift` holds
what only such a story has, and `FilmProject.rewrite` changes a film that is already lit and shot: a new line keeps the
lamps, a new place starts the scene again. All ten jobs, the crew and the critics work on it without knowing the difference.

**A real film is its words, its places and its cuts.** A `Story` with a `FilmSource` is taken from a film that nobody has to be asked for,
and the source says why, who wrote it and where the words were read or heard. `FilmStories.swift` holds the script, `FilmScenes.swift`
an `Original` for each scene: the places where the camera stood, the cuts, how long the cards stay, and for many cuts a sentence on why
the film cuts there. The crew shoots a scene in this way when nobody else does. Every line is compared with `Docs/Transcripts` by a
test, so nobody can put a better sentence into the mouth of a film. In a silent film nobody is heard: the words stand on cards
(`TitleCard`), in the language of the film, until the player asks for voices. `CutGame` stops the film at its cuts and asks for the next picture.

**A real decision is a fact with a source.** A `Crossroad` belongs to a `Classic` and holds who had to decide, the question, three ways and a lesson. The first way is the one they
took, `order` mixes them for the screen, and `Way.Kind` says whether something was done, tried or never tried. Only the last kind may guess.

**One film, several prints.** A `FilmPrint` is a look and the reason for it: black and white, the yellow and blue baths of the twenties, two
strips, three strips, and the colours of our set. Only the first of them is the film (`isOriginal`), and beside every other one the
screen says that the colours are ours. A print changes what hangs on the projector (`FilmProject.shown`). It does not change the film,
its reviews or its files.

**A real place is a few numbers.** `Location` is a room or a street in metres: walls, openings, furniture from `PropStore`,
marks, compass, day and fuse. `SetBuilder` makes geometry and a `SetManifest` out of it while the game runs, borrowing
furniture and surfaces from the cooked sets, and `Bounce` bakes the light that the walls throw back. Its name is
`family~key`: whatever has to know what kind of place it is, like the sound, asks `setFamily`.

**The plan is measured, not typed.** `ProductionPlan` reads the finished film (lenses, distances, stops, lamps, walks) and
works out setups, days, calls and power. Its warnings compare that with the `Kit`, which is what the player really owns.
`Breakdown`, `Budget` and `Checklist` are made from the same plan, and `ProductionBook` prints all of it.

**The English sentence is the key.** Source code says things in English. `say("…")` and `.said` look the sentence up in
`fa.json` when the player reads Persian, blanks included. A word with two meanings carries a note after a bar
(`"Cut|the command"`). `CompletenessTests` reads the source and fails when a sentence has no Persian, or the dictionary has
one that nobody says any more. `.reads()` turns a screen round for Persian; `.keepsItsSides()` keeps anything that shows a
place, a time or a dial the way it is.

**Sounds are recorded where a recording is better.** `SoundKit` reads `Content/sounds` when somebody asks for a sound, and
makes it by hand when there is no file. `Score` writes notes; `Orchestra` plays them from recorded instruments, and the
desk brings every piece to the same loudness, so a mix never depends on who played.

**A voice is made, and heard, here.** `Speaker` turns a sentence into speech sounds (`EnglishReader`, `PersianReader`), gives
them time, melody and strength (`Acting`, `Delivery`), and sings them with two small networks that run on the processor
(`Throat`). The same speech sounds move the lips. The way back is `Ear`: `Speaker.follow` lays a recording along the line that
was asked for, says when each word began and which one was leaned on, and tells whether it was that line at all. `Manner`
measures how it was said, against the player's own plain take and never against a stranger.

**Equipment is catalogue, model and rules.** `Equipment*.swift` say what a thing is for and what goes on what; the models are
built by code in `StageEngine/Equipment`; `RentalHouse` and `CameraMenu` hold the games and their marks. A menu is a list of
settings with values, and the settings know what they do to each other: a larger picture takes speed away.

**One stage.** There is one `Stage`, one renderer and one sound stage in the app (see `Game`). A screen opens a setup on
the stage when it appears. Nothing heavy waits behind the screen in front.

**The walkable set is a world that needs no screen.** `FloorWorld` holds the people, their orders, the lamps, the tape on the
floor and what the player is told; `SetFloor` moves the crew round obstacles, and lets whoever is stuck squeeze past them. A job is
a `FloorGame` (`ActingGame`, `BoomGame`, `FrameGame`, `SlateGame`, `DirectGame`, `LampGame`, `RunGame`, `CallGame`, `MatchGame`,
`LooksGame`, `FocusGame`, `DollyGame`, `FinderGame`, `MixerGame`, `InsideGame`) on top of
`SceneRun`, which rolls sound and camera and plays the scene. `SetDay` ties them together and turns presses into acts. Every game
has an expert: `FloorBot` plays with it, which is how "Show me how" works and how the tests finish every job in every scene. An
expert names the thing that a press is meant for (`FloorMove.on`), and the hand waits until that thing is on offer. The verdict is a
`TakeSheet` of measured things. What was shot
leaves as a `FloorPrint`, and `CrewCall` makes a scene of a film out of it. `FloorHost` in the app only draws, listens and
speaks. In a studio `HallBuilder` puts the hall round the cooked set.

**Whoever walks into a scene gets the same scene in another version.** A `Version` says what was chosen at each of eight stations: light,
camera, lens, movement, hour, print, acting and cuts. Nothing chosen means: as in the film. `InsideScene` turns a version and a moment into a camera, lamps, a
sky and a grade (`setup`), so a sheet of pictures, a test and the game all see the same. `Impression` reads four things from where the
camera and the lamps stand: how strong somebody looks, how near we are, how secret it is and how restless. An `InsideWish` is what a
director wants people to feel, as a range on those needles. It is never the name of a button, and a wish that has only one answer is not asked;
`stageshot wishes` lists every wish with all its answers. `LivingScene` plays the actors round the player, who can stop them, slow them down and begin
again, and `InsideGame` ties it together as one more job (`set.inside`). The world is seen in colour, and the finder and the monitor show the print of
the film. A version that somebody wants to keep is a `Keepsake`, and `InsideScene.kept` makes a `SceneWork` out of it: one camera for each view, which runs
through the whole scene, a cut wherever the picture went to somebody else, and the lamps of that hour. `FilmProject(_:_:story:title:manifests:)` puts it into a film.

**On the set every sound has a place.** `SoundStage` puts noises and voices round the ears of the player, or at the end of the
boom for whoever wears the headphones. `StudioLife` says what goes on elsewhere between two takes. Everything meets at one
desk with a limiter behind it. `-tape YES` writes what is heard to a file.

**A camera belongs to a film.** `CameraPackage` is a sensor, lenses, exposure, filter, shape and look. A film keeps one
(`SceneWork.package`), and the crew frames and exposes with it. `CameraTest` compares two of them and `BlindTest` asks for the
difference; both are pure functions in `StudioCore`.

**A scene has two clocks.** The performance has one: shots, lines, steps and noises are written down in it. The film has the other, in
which the pieces that an editor took out are missing (`SceneWork.outs`). `Cutting.swift` turns one into the other (`stageTime(at:)`,
`filmTime(of:)`) and holds everything an editor does: `split`, `show`, `takeOut`, `bringBack`, `moveEdge`, `moveStart`, `moveEnd`. `join(before:)`
knows what a cut is called. So a noise stays with its moment when the picture is cut again.

**The sound of a film is a list of decisions too.** `SceneSound` says what happened to each line, which noises lie where and which place is
heard; `MusicCue` where the music comes and goes. `FilmSound` makes the four tracks (`Reel.Stem`) out of it and `Reel.mix` the finished
film. In the cutting room `SceneDesk` keeps the four tracks apart, plays them together (`SoundStage.Programme`) and makes only the track
again whose decisions changed. A fader is only the volume of a player, so it is heard at once.

**A dubbed line keeps its place.** `DubBooth` rolls the tape before the picture runs and asks the recorder where it stands when the actor
begins. `DubTake` finds the voice in what was heard, cuts it out and says how late it came; that becomes `LineWork.shift`. The files lie in
the folder of the voices, their names begin with the film, and they go when the film goes.

**Whoever goes to another app finds everything again.** A phone closes a game that lies behind another app and holds much memory, and
says nothing. So `Game.leave()` (`Core/Away.swift`) lets every screen put its work away (`.keepsWork`), gives back all memory that can
be filled again (`StageRenderer.rest()`, `SoundStage.rest()`), draws nothing, and writes down the path of screens (`Place`). `comeBack()`
wakes it, and a new start within three hours opens the same screen. Work that needs the GPU waits in `whenPresent()`; the exporter
renders shot by shot and repeats the piece that an absence broke. `AVAudioPlayerNode.play()` raises an exception when the system has
just stopped the engine, and nothing in Swift can catch it, so every player starts through `startPlayer` (`Sources/SystemCalls`).

**A finger in a panel belongs to the panel.** Only the mark of a colour wheel, a lamp on the plan or the ring of a dial takes a touch
(`Kit/Handles.swift`). Everything else scrolls. A `DragGesture(minimumDistance: 0)` over something large in a scrolling panel takes
every touch, and the panel stands still.

**A picture that nobody needs is only warmth.** `Pace` says how many pictures a second are wanted and how finely they are drawn, from
what happens in the picture and from how warm the device is. `Fineness` then watches whether the device keeps up. The graphics of a
phone choose their own speed and are about 70 % busy whatever they draw, so the time that a picture takes tells nothing: only
pictures that come too late one after another, without a pause between them, make the next ones coarser.

## Time

`FilmPlayer` follows the sound card: `SoundStage.programmeTime` is the moment being heard, corrected for output delay, and
the picture is drawn for that moment. Without sound it uses the wall clock.

## Concurrency

Swift 6 with complete checking. The app target runs on the main actor unless it says otherwise. Work that takes long and
needs no GPU (shooting angles, mixing, judging) gets a value and runs in a detached task. Work that needs the renderer
stays on the main actor and yields between steps, so progress can be drawn.

## Platforms

Screens never ask which platform they are on, with a few exceptions for gestures that do not exist everywhere. They ask
`Device`: can the player point at things, can they hold the camera, how large is a point. `px()` turns a size drawn for a
phone at arm's length into one for the machine in front of the player. On Apple TV every drag has a pair of buttons beside
it, and `OperateButton` lends the remote to the camera.

The space a screen has is measured once, at the root, and handed down as `room`. Screens choose their layout from it:
shallow (a phone on its side), narrow, or tall. `SetScreen` lays the tools round the picture, and under it when the screen
stands up.

## Checks

`Tools/tour.sh` lets the game walk through its own screens (`Tour`) and photographs each one, on any simulator or on the Mac: all kinds of
screens, or only the `days`, the `own` film, the `house`, the `voices`, the `menus`, the `floor`, the `films`, or one scene from `inside`
(`… inside fa -openFloor ring1 -haste 2`). The
`Check` workflow runs the package tests and the UI tests on every push. The `Workshop` workflow keeps one Mac busy with
everything else: every platform, every tour, and another round whenever new code arrives. Its results land on the branch
`workshop-results`.

Suites of package tests run at the same moment, and only the tests within a `.serialized` suite come one after another. So a suite never uses the
bench (`StageBench`) or any other store of another one: each opens its own. Two suites at one bench stood still together now and then, each holding
pictures that the other one waited for (`StageRenderer.waitUntilIdle`), and held up a release. When the tests stand still on a Mac, `Tools/ci/round.sh` writes down which of them have not ended (`Tools/ci/unfinished.py`).

## Picture

`StageRenderer` draws in this order: bodies and sky, shadows, bounce light, the captured room, the looking glass, surfaces,
screen effects, lens, lab. Things worth knowing before changing it:

- Light is in real units all the way. A lamp has lumens, the lab has stops, and the meters read what the picture shows.
- Hair is lit strand by strand (`strandResponse`). Which way it lies comes from `*_surface` textures that `cook_hair.py`
  works out from the photographs.
- `MATERIAL_BACKING` is the painted view beyond a set, lit by the hour of the day. `MATERIAL_MIRROR` reads a second
  picture of the room, drawn only while the glass can be seen.
- `StageFrame.headroom` lets lamps go past white on screens that can. Meters, scopes and movie files never see it.

## The ways in

`Doors` takes a wish from outside, such as a shortcut, Siri, the system's search or the menu bar, and the game goes there
once it has a window. `Shortcuts` holds the App Intents.

## The download page

`Site/` makes one page in Persian and English. A push that passes `Check` becomes a release with the Mac app in it, and the
page follows by itself. What is new comes from `Site/news.json`, in a player's words: add an entry with the next id when
something changes that a player would notice. `Site/tested.json` says what was seen on which device.

## Content

`Content/` holds compiled assets: meshes and set manifests, ASTC textures and one file of animation clips.
`Tools/AssetPipeline` makes them from the sources named in `manifest.json` with Blender: `cook_actor.py`, then `cook_hair.py`
and `cook_mouths.py` for people (`cook_all_actors.sh` runs all three; without `astcenc` the hair waits as pictures in every size, and the phase `textures`
puts them together), `cook_set.py` for sets, `paint_backings.py` and
`hang_backings.py` for the views beyond them. The layouts of the sets are in `set_layouts.py` and `places.py`.
`Tools/Icon/make_icon.py` draws the icons. `Content/gear` holds a photograph of every model (`Tools/gear.sh`), and
`Content/voices` the networks and word lists of the voices (`Tools/Voices`); where they come from is in `THIRD_PARTY.md`.

## Adding a place

1. **Build it** as a class in `Tools/AssetPipeline/places.py`: walls with holes in them, furniture by its Poly Haven name, marks, and
   not more than five practicals, because 16 lights have to be enough for the set and for everything that the crew brings. A room gets
   an item "wild wall" towards the camera; the studio round it comes by itself (`HallBuilder`). A lamp that stands for many flames or
   bulbs is `many=True`, so that it makes no highlight of its own. New models and surfaces go into `manifest.json` and
   `THIRD_PARTY.md`. A model whose source is not at hand comes out of a place that is cooked already:
   `b.borrow("living", "dining chairs", x, z, yaw=78, only=[0])`. A surface needs its source only once: what lies in `Content/textures` is used as it is.
   Three things that no picture shows and that stop a whole day on the set: the item `floor` lies under all of the room, also where a stage stands on it, because
   the studio is built round that; what spans the room (an arch, a rib) is laid in pieces, because a lens and a lamp are kept away from the box round each mesh; and a chair has the
   name of its mark (`FloorPlan.furniture`), or nobody can sit down on it. Stairs are told step by step in `treads` of the layout (see the castle): then whoever
   walks there takes them one foot at a time (`Stairs.swift`), the crew as well, and lamps and rails keep off them (`Ground.isLevel`). A mark on stairs lies in
   the middle of a step.
2. **Cook it:** `Blender --background --factory-startup --disable-autoexec --python Tools/AssetPipeline/cook_set.py -- <cache> <content> <id>`. It
   takes about six seconds, with the light that the walls throw back. It runs on any computer. Only a new texture needs a Mac: elsewhere its picture goes
   to `Tools/AssetPipeline/waiting`, and the phase `textures` of the workshop gives back what belongs into `Content/textures`.
3. **Look at it:** `stageshot place <id> x.jpg --hour 21 --who theo:0.5,0,90` with people in it, `stageshot ground <id>.hall x.png` for where
   a body fits, `stageshot floor <id> <folder>` for the studio round it. The phase `look-<id>` of the workshop does all of it, and
   `people-<id>-<actor>.<mark>+…` puts people in it and photographs their heads from near by.
4. **Tell the game what it is:** room tone, echo and steps in `SoundLab` (`Ambience`, `Room`, `Foley`, `SoundKit`), chairs in
   `FloorPlan.furniture` and flat tops in `FloorPlan.surfaces`, both measured in the cooked set. A place in the open needs a plan of its
   own in `FloorPlan`, because no hall stands round it.
5. **Write a scene for it:** a `ScriptScene` in a `Story`, with a mark for each part. `stageshot scenes --only <scene>` takes its picture for
   `Content/scenes`, and `stageshot film <story> <folder>` lets the crew shoot the whole film.
6. **Work there:** play every job on several days with `stageshot day <scene> <folder> --task set.X --every 0 --seed 1`, and look at the last
   line. It names everybody who was in the picture and did not belong there.
7. **Give it to the players:** a line in `PropStore` for each thing that they can put into a place of their own. `stageshot store <folder>`
   photographs all of them, with somebody beside each.

## Adding a scene of a real film

1. **Prove that it is free.** The pictures, the script, and whatever the script was made from (a play, a novel, a song), in the country of the
   film and in the United States, each with a second source. An American film is free 95 years after it came out, earlier when it carried no
   copyright notice or was never renewed. A film that anybody can watch on the internet is not free because of that. Write the reason
   down in `FilmSource.freedom`; the player reads it.
2. **Write down the words.** A file in `Docs/Transcripts`, one line for each sentence or card, with its time in the copy that was used and one
   word on its state: read, heard, or not sure. Cards are read from the picture and compared with a printed text if there is one. A word that nobody is
   sure of stays marked, and does not go into the game.
3. **The script** goes into `FilmStories.swift` in the language of the film. The Persian of an English film is a translation and says so; the
   Persian of a Persian film is its own card, letter by letter.
4. **The pictures.** Look at every shot of the scene, measure where the camera stands, and write the views and the cuts into
   `FilmScenes.swift`, with the second of the film for each. A cut gets a `why` when it teaches something. The words are for somebody who has
   never cut a film. Two views of a scene that look alike make a question that nobody can answer.
   What bodies do lies in `Staging`: an `Act` for a beat, and one for as long as somebody stays at a mark (`rests`). A rest with a motion keeps the
   body in it whatever is said, and `wander` keeps hands moving on keys. Somebody can have a second face: an actor with the same body and another
   head, named in `Act.faces`. `Act(wears:)` shows it from that beat on, and `Staging.wears` from the beginning. Put the cut on the same moment.
   Everybody turns to the other one at their mark. Where the film wants a back, the mark goes into `Staging.backs`.
   `gaits` says who walks slowly, `together` during which walk the next beat begins, and `noises` what is heard in the film besides words and steps.
   A mark with the posture `lie` is for somebody who lies on their back: the feet are at the mark, the head is behind them, and `left`, `up` and `ahead` of an
   `Act` go with the body, so `ahead` is the ceiling. They do not breathe, and an arm that they lift goes up slowly.
   Somebody without a part can walk too: `Staging.Extra(goes:)` names the mark for the beat in which a part walks, and both are as fast. An `Act` for a beat
   in which somebody walks is for the arms and the eyes. A camera that moved in the film moves here as well: `View(travels:)` says when, for how long and where to.
   A crowd is a part of the set: whatever is called `crowd` or `waving crowd` rocks on its feet by itself (`Onlookers.swift`), and its shadow does not.
   Something that an actor always has in the right hand belongs to the costume: `CARRIES` in `costumes.py` says where the hand holds it, and where its flame is.
5. **Compare.** `stageshot film <folder> <story>` shoots it. Lay its pictures beside those of the film, shot by shot. The crew lights from
   the side where there is more room. When the faces are dark from where the film stood, `isLitForViews` brings the light round to its cameras.
6. **Its looks and its lesson:** a reason in `Prints.swift` for the way it looked, and a homage in `ClassicScenes.swift`.
7. **Walk into it.** Give the scene marks that leave room round the actors, then `stageshot inside <folder> <scene>` for every version of it, and
   `stageshot wishes <scene>` for what the director can ask. `stageshot day <scene> <folder> --task set.inside --board` lets a machine play it.

## Adding a job on the set

1. **The game:** a `FloorGame` in `StudioCore/Floor` (`CheckGame.swift` is the newest, `MixerGame.swift` the one with a hand on something during a whole take, `FocusGame.swift` one of the shortest, `MatchGame.swift` the one with things to carry, `LooksGame.swift` the one that is done with the hands
   in a large picture). It needs a line in `SetDay.make`, at least three steps in `FloorTask.steps`, symbols in `FloorScreen.symbol(for:)`, a homage in
   `ClassicScenes.swift` to a film that lives from this job, and its Persian.
2. **Its expert** plays it for "Show me how" and for the tests, and a careless player gets a rule in `FloorBot`. `FloorTests` then plays it in every scene, well and
   carelessly.
3. **Many days.** `stageshot day <scene> <folder> --task <job> --every 0 --seed 21`, `22`, …: every job here was stuck on some day until that was done.
4. **Look at it** with `--every 8`, at small things from near by with `--near <name>`, and on a phone with the phase `tour-<job>-fa-lying-on-small` of the workshop.

## Adding a lesson

Add it to one of the `Curriculum` files with a goal for everything the review should talk about, and give it a `solve`
that meets the goals. The tests then play it, photograph it and check that the answer is reachable. Put its id in
`Curriculum.path` order by giving it to a role.
