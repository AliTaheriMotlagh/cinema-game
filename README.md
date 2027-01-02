# Roll Credits

A cinema simulation for iPhone, iPad, Mac, Apple TV and Apple Vision Pro. Pick any job on a film crew, learn it by doing
it on a live set, then make a whole film with every job at once.

![A wet alley at night with a picture house at its end](Site/pictures/alley.jpg)

| | |
|---|---|
| ![A take is rolling on the shooting day](Site/pictures/day.jpg) | ![A note for one line of the script](Site/pictures/note.jpg) |
| ![A woman in front of a mirror](Site/pictures/mirror.jpg) | ![Two people and a covered car in the desert](Site/pictures/desert.jpg) |
| ![The crew at work in the courtyard of an old house](Site/pictures/yard.jpg) | ![The crew at work on a roof, in the light of a hotel sign](Site/pictures/roof.jpg) |

- **Go on set:** walk about eleven sets with a body of your own, talk to the crew and do their work: play a part, hold the boom,
  carry the camera, pull the focus, set the key light, mark the take, fetch what is missing, find what is wrong before the camera does, match the last take,
  see to a face just before the camera rolls, and direct. Every take is judged by whoever knows the trade, plays on the monitor, and can be cut into your film.
- **Learn:** 31 jobs and 113 lessons, from the first idea to letting the film go: story, writing, directing, camera, focus,
  light, grip, sound, editing, archive pictures, design, colour and more. Pass every lesson of a job and your name appears
  in the credits.
- **Play real films:** twenty-one scenes from twelve films that nobody has to be asked for, from Haji Agha, the Cinema Actor (Tehran 1933) and
  The General to City Lights, Dracula and Night of the Living Dead. Every word is the word of the film, a silent film has its cards, and the company shoots
  and cuts each scene the way the film did, until you do it in your own way. Watch them as they were, or in colour, and read why they looked as
  they did. A game stops the film at its cuts and asks what comes next.
- **What would you have done?** Twenty-three things that really had to be decided while these films were made: drop a real train into the river, once, or film a small one?
  Decide, and read what they did, what came of it and where it was read.
- **Walk into a scene:** the actors play it round you, as often as you like. Move the light under a face, look up at somebody, let the rain
  come, take the colour away, cut on the one who listens. Four needles show what it does to whoever watches, every choice says why, and
  a director asks you for a feeling and never for a button. On the floor lie crosses where the camera of the film stood.
  One press makes a film of your own out of what you have changed.
- **From famous films:** every lesson, scene, working day and job names the film that did it first, how it was done there, and what
  to look out for when you watch it: 155 films from 1902 to 2019, 32 of them Iranian, from Close-Up and The Cow to Citizen Kane
  and Parasite. The list says [which of them the game may play and why](Docs/Films.md); of all the others it holds no pictures, lines or music.
- **Work a day:** every job has a day of its own. Three people want something from you while the clock runs, and once you
  have to mend a set that somebody has spoilt. There is seldom one right answer: everything costs time, money, the crew or
  the film, and what came of it is told after the wrap.
- **Direct:** the director's road runs through twelve chapters and ends on the floor: five shooting days with a scene, two
  actors, a clock and things that go wrong. Give every line a verb, choose the angle, watch the take, print it or go again.
- **Make a film:** twenty-one scenes of real films, and ten jobs, from casting to release. The
  company does every job you leave open. Decide whose scene it is, and give the film a rule of its own: one lens, a camera that
  never moves, two people who never share a picture, no music, or three cuts a scene. After every job of
  yours somebody telephones, and wants a decision. Before you shoot, put two cameras in front of your own scene: change the
  sensor, the lenses, the iris, the filter or the look, see at once what becomes of the picture, and take the better one.
- **Make your own film, before you make it:** write your scenes, build the real flat or street to its measures and walk
  through it with a lens and an hour of the day, then cast, light, shoot and cut it like any other film here. The game
  turns it into a plan for the real set: storyboard, lighting plans, power, clothes and props, days, money, a list of what
  people forget, and a warning for whatever does not work with the lenses, lamps and hands that you have. It fits into one
  PDF. Speak the lines yourself if you like; the recordings stay on the device.
- **Premiere:** the film plays with its titles and rolling credits, the papers review what they could measure, and the
  film can be saved as a movie file.

- **The rental house:** 102 things that stand on a set. Walk round them, put them together, load the van, and switch on the
  menus of four cameras while the crew waits.
- **The cutting room:** one timeline with picture, voices, noises and music, as in any real program. Split, take out, bring back,
  pull the ends, undo. Lay a telephone under the picture, choose the music by its mood, and mix it all on four faders. The
  game tells you in plain words what a cut is called and what is wrong with a mix.
- **The dubbing room:** speak a line of your film again while its picture runs, three beeps before it, and choose the best take.
  Five exercises for the ear and the voice stand beside it, and the game follows you word by word.

The whole game is in English and in Persian, from right to left, with the words that are used on a Persian set. The actors
and the crew speak both, with voices that are made on the device. Lines of your own film can be spoken in your voice.

Nothing is prerendered. The sets, the light, the lenses, the voices and the music are all worked out on the device, by a
Metal renderer and a sound engine written for this game. Recorded instruments play the notes. There is no account and no network use. The game answers to Siri,
Shortcuts and Spotlight, a game controller, a keyboard and a mouse, moves the camera with the device in your hands, and
lets lamps shine past white on screens that can.

## Run it

You need a Mac with Apple silicon, Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`). Only want to play on a Mac? Take the finished game from the
[download page](https://alitaherimotlagh.github.io/cinema-game/).

```sh
git clone --depth 1 https://github.com/AliTaheriMotlagh/cinema-game.git ~/RollCredits
~/RollCredits/install.sh          # makes the project and opens it in Xcode
~/RollCredits/install.sh mac      # or builds the game and puts it in this Mac's Applications folder
~/RollCredits/install.sh phone    # or builds it and puts it on every iPhone and iPad that is connected
```

Run the script again later and it brings the newest version along.

**On your own iPhone, iPad, Apple TV or Vision Pro** a free Apple Account is enough. Sign in under Xcode > Settings > Apple
Accounts, choose your team once under Signing & Capabilities, connect the device, turn on Developer Mode on it, pick it at
the top of the window and press Run. The first time, the device asks you to trust yourself under Settings > General > VPN &
Device Management. With a free account the game [runs for seven days](https://developer.apple.com/support/compare-memberships/);
press Run again to go on, or use `install.sh phone`, which also keeps your progress. The game asks for no capability that
needs a paid account, and gives itself a name of its own for every team.

| Controls | Look | Move |
|---|---|---|
| iPhone and iPad | drag the picture, or hold the camera with the gyroscope button | thumb stick, pinch to push in |
| Mac | drag, or arrow keys | W A S D, Q and E for height, scroll to push in |
| Apple TV | press Operate, then swipe | Play/Pause switches between aiming, walking and lifting |
| Vision Pro | pinch and drag | thumb stick |
| On set | drag on the right half, mouse, or right stick | left thumb, W A S D, or left stick; tap the floor to walk there; E or the white button to act |
| Game controller, anywhere | right stick | left stick, triggers for height |

## Test it

```sh
cd Packages/CinemaKit
swift build -c release --build-tests && swift test -c release --skip-build   # engine, lessons, films
```

```sh
xcodebuild test -project RollCredits.xcodeproj -scheme RollCredits -destination 'platform=iOS Simulator,name=iPhone 17e'
```

The same command plays the game with a mouse on `platform=macOS`, with a remote on
`platform=tvOS Simulator,name=Apple TV 4K (3rd generation)`, and with a pinch on `platform=visionOS Simulator,name=Apple Vision Pro`.

`swift run -c release stageshot takes <folder>` photographs the lessons that need a steady hand, `stageshot stills <folder>`
every picture that belongs to a question, and `stageshot film <folder>` every cut of the films the company makes.

`Tools/tour.sh <simulator> <RollCredits.app> <folder>` lets the game walk through its screens and photographs each one. The launch arguments it uses are listed in
`App/Core/LaunchPlan.swift`.

## Read on

- [How it is built](Docs/Architecture.md)
- [Where it stands and what is left](Docs/Handover.md), and [a prompt to go on with](Docs/Continue.md)
- [Work by others](THIRD_PARTY.md)
