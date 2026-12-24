# How Roll Credits is built

## The layers

```
App            SwiftUI screens, one target for every platform
  Screens      title, crew list, lesson frame
  Stations     the six kinds of lesson
  Films        the film builder: ten jobs and the premiere
  Core         the game's memory, the live stage, sound, playback, export
  Kit          controls and the look
  Platform     the few places where platforms differ
CinemaKit      a Swift package with no user interface
  StudioCore   lessons, goals, scoring, film projects, the automatic crew, the critics
  StageEngine  the Metal renderer
  StageModel   what stands on a set: camera, lamps, actors, performances
  SoundLab     voices, foley, ambience, music, mixing, loudness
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

**One stage.** There is one `Stage`, one renderer and one sound stage in the app (see `Game`). A screen opens a setup on
the stage when it appears. Nothing heavy waits behind the screen in front.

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

`Tools/tour.sh` lets the game walk through its own screens (`Tour`) and photographs each one, on any simulator. The
`Check` workflow runs the package tests and the UI tests on every push. The `Workshop` workflow keeps one Mac busy with
everything else: every platform, every tour, and another round whenever new code arrives. Its results land on the branch
`workshop-results`.

## Content

`Content/` holds compiled assets: meshes and set manifests, ASTC textures and one file of animation clips.
`Tools/AssetPipeline` makes them from the sources named in `manifest.json` with Blender. `Tools/Icon/make_icon.py` draws
the icons.

## Adding a lesson

Add it to one of the `Curriculum` files with a goal for everything the review should talk about, and give it a `solve`
that meets the goals. The tests then play it, photograph it and check that the answer is reachable. Put its id in
`Curriculum.path` order by giving it to a role.
