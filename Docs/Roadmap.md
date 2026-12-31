# Road map

Everything that was wished for and is not finished, with what is known about how to build it. What works already, how to build
and test, and the words that Persian uses are in [Handover.md](Handover.md); how the game is made is in
[Architecture.md](Architecture.md). Take a part out of this page when it is done, and put it into the handover.

The parts are in the order in which they would help a player most. **1 and 2 come first**: they are short, and the rest stands
on them.

**One rule stands above all of it since 31 December 2026: no invented stories and no invented lines.** What is played, said and shown comes from real
films that nobody has to be asked for, with their own words. A real scene may be changed on purpose, and then the game says so. The five
films to practise on (*The Last Reel*, *Inventory*, *Salt Road*, *Dead Man, With Notes* and *The Reading Chair*) are older than this rule; the lessons
still stand on them, and they go one by one (part 4).

## 1. See it on a real phone and a real Mac

Version 1.2 made an iPhone 16 Pro hot. It took 15.5 to 17.8 ms of the graphics chip for every picture, sixty times a second.
Since 1.3 the same picture costs 40 to 47 % less, the game asks for fewer pictures when nothing moves, and it draws less when
the device says that it is warm (`Pace`). In 1.4 that was measured on the phone itself: 30 pictures a second for a quarter of an hour,
"slightly warm" and never more.

What was learnt there: the graphics of a phone choose their own speed. They are about 70 % busy whatever is drawn, and take seconds
to go faster, so the time that a picture takes says nothing about being too slow. `Fineness` therefore only draws less when pictures
come late for five seconds.

- **Longer, and other screens.** Half an hour without a cable, the menus of the cameras, a premiere. The iPad of 2018 was measured for
  five minutes only: 30 to 40 pictures a second, cool. The device has to be unlocked and
  in nobody's hand. Put the game on it with `./install.sh phone`, then:

  ```sh
  xcrun devicectl device process launch --console --terminate-existing --device <id> <bundle id> -- \
      -openFloor reel1 -walkOn -log
  ```

  Every line that begins with `frames` tells the pictures a second, the milliseconds and the heat. `-heat 0` to `-heat 3` acts as
  if the device were cool or hot. Never use `-freshStart` or `-bot` on somebody's own phone: they change what the player has
  reached. A phone may show 40 pictures a second while somebody walks, and 30 when it is warm. Whoever would rather have 60
  could get a switch: `Stage.isSmooth` is there, and nothing sets it yet.
- **Turning.** On the real phone the set, the title, a lesson, the rental house and the dubbing room keep their picture. On the real iPad a
  lesson lost it: while a device turns, the outgoing layout still reports where its picture is, and it speaks last. So every layout
  writes its place under a key of its own (`SetScreen.gaps`), and the picture follows the one that is shown. Look at that once on the real
  iPad: open a lesson and turn it. Still to be turned on both: a premiere. Nine tests turn the simulator (`TurningUITests`), and
  the check on GitHub now does it on every push.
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

## 3. More real films, and the places they need

Twelve scenes from eight films are in the game ([Films.md](Films.md)). How another one gets in is in [Architecture.md](Architecture.md), "Adding a scene
of a real film"; the proof that it is free comes first. Look for many kinds: silent and sound, comedy and horror, Iran and the world.

- **More of the films that are here already**, so that somebody can walk through a whole film: *Haji Agha*: Parvin and Parviz (16:29), the fakir
  (53:59), the end in the cinema (62:35 to 69:01); the transcript has them. *The General*: the end. *The Phantom*: the cellar and the mask. *Girl Shy*:
  the train. *Safety Last!*: the complaint in the shop. *D.O.A.*: Paula. *Night of the Living Dead*: the house.
- **One that was made in colour**, so that the player can take the colour away and see what is lost: *A Star Is Born* (1937) is said to be free. Prove
  it, together with the story it was made from.
- **Silent films with famous pictures:** *Nosferatu* (the supper), *The Cabinet of Dr. Caligari*, *Sherlock Jr.*, *Sunrise*, *The Freshman*, *Steamboat Bill, Jr.*,
  *It*, *The Mark of Zorro*, *Greed*. In the United States they are free. A film from Germany or France has to be free there too, seventy years
  after the last of its makers has died, so Lang, Dreyer and the French ones wait.
- **Early sound:** *The Jazz Singer* (1927), *Anna Christie*, *All Quiet on the Western Front*, *Animal Crackers* (all 1930). With every new year one more year of
  films becomes free in the United States: 1931 on 1 January 2027 (*Dracula*, *Frankenstein*, *The Public Enemy*).
- **Later films without a copyright:** *Meet John Doe*, *The Stranger*, *The Hitch-Hiker*, *Carnival of Souls*, *House on Haunted Hill*, *The Little Shop of
  Horrors*. Doubtful, and not taken: *Charade*, *Detour*, *My Man Godfrey*, *Scarlet Street*.
- **Open films** under a licence that allows it: *Sintel*, *Tears of Steel*, *Elephants Dream* (CC BY). *The House Is Black* (1963) is old enough by the
  law of Iran for its pictures; whether its text is, has to be proved.
- **Not free, whatever stands on YouTube:** *The Lor Girl* (no whole copy with a licence is known), and every Iranian film that people know. Their
  makers could be asked. Until then the game names them, says what can be learnt from them, and holds nothing of them.

**Places that these films need** and that are not there yet, each about half a day: a train and its engine, a shop, a street of the twenties, a cemetery, a
living room of 1968, a cellar with water, a cinema hall. Some scenes stand in a place that is not the one of the film: *Annabelle* and *Under the
Tree* in the courtyard, *The Cemetery* in the desert. The game says so in the action of the scene, and they move when their place is built.

Six more places were designed before the new rule, and their models and surfaces are still a good start (all CC0 from Poly Haven; put them into
`Tools/AssetPipeline/manifest.json` and `THIRD_PARTY.md`, and `fetch.py` brings them). Not more than five practicals, about 5 MB for a set.

- **`hall`, a candle-lit hall.** Indoors, 8 by 7 m and 4.2 m high. A wide door, a fireplace of our own, tall windows with moonlight. For *Nosferatu*.
  Models: `Chandelier_01`, `Chandelier_03`, `chess_set`, `brass_goblets`, `brass_candleholders`, `wooden_candlestick`, `GothicCabinet_01`,
  `GothicCommode_01`, `dining_table`, `WoodenChair_01`, `large_castle_door`, `kite_shield`, `antique_estoc`, `ornate_war_hammer`, `bull_head`, `lion_head`,
  `horse_head`, `gothic_statue`, `wooden_bowl_02`, `treasure_chest`. Surfaces: `medieval_blocks_03`, `monastery_stone_floor`.
- **`jetty`, a jetty in the mist.** In the open, at dawn, so it needs a plan of its own. A pier like a T: 3 by 10 m, and a head of 9 by 4.5 m, so
  that the crew has room. The sea is the one mirror. Models: `modular_wooden_pier`, `wooden_lantern_01`, `Lantern_01`, `lifebuoy`, `life_jacket`,
  `rubber_boots`, `wooden_barrels_01`, `wine_barrel_01`, `ocean_buoy`, `lateral_sea_marker`, `rock_moss_set_01`, `wooden_bucket_01`,
  `dutch_ship_medium`, `fish_knife`, `fishermans_hat`. Surfaces: `weathered_planks`, `clean_pebbles`.
- **`workshop`.** Indoors, 5 by 4.5 m. One caged lamp hangs low over a table with a plan drawn on it; a bench with a vice, a wall of tools, a drill,
  tyres, a radio. Models: `caged_hanging_light`, `bench_vice_01`, `drill_press_01`, `steel_frame_shelves_01`, `tool_cart`, `metal_tool_chest`,
  `metal_toolbox`, `metal_stool_02`, `old_tyre`, `boombox`, `oil_tin`, `small_oil_can_01`, `metal_jerrycan`, `handsaw_wood`, `rusted_hacksaw`,
  `screwdrivers_02`, `combination_wrench`, `cross_pein_hammer`, `crowbar_01`, `bolt_cutters_01`, `tongue_groove_pliers`, `vintage_hand_drill`,
  `hand_plane_no4`, `measuring_tape_01`, `rollershutter_door`. Surfaces: `white_bricks`, `garage_floor`, `plywood`, `corrugated_iron`.
- **`platform`, a railway or underground platform.** It is as wide as a studio, so it gets a plan of its own and no hall round it: a far platform with
  tiles, a bench and a clock, the track in a pit that nobody walks into, and a near platform for the crew. Models:
  `modular_street_seating`, `mounted_fluorescent_lights`, `metal_trash_can`, `security_camera_01`,
  `modular_electric_cables`, `street_rat`. Surfaces: `rounded_square_tiled_wall`, `dashed_anti_skid_tiles`, `granite_tile_03`, `gravel_stones`, `concrete_slab_wall`.
- **`ship`, a spaceship.** Indoors: ribs, panels, pipes, a window with stars, a console, two seats. Models: `vintage_spacecraft_instrument`,
  `modern_arm_chair_01`, `modular_airduct_circular_01`, `modular_airduct_rectangular_01`, `modular_industrial_pipes_01`, `circuit_board`,
  `utility_box_01`, `power_box_01`, `vintage_radio_transceiver`, `industrial_caged_sconce`. Surfaces: `blue_metal_plate`, `rubber_tiles`, `metal_grate_rusty`, `painted_metal_shutter`, `rusty_metal_grid`, all of them painted over.
- **`kitchen`.** Indoors, 4.8 by 4.6 m. A window over the worktop, a stove, a table, pots, onions, one lemon, a clock. For *D.O.A.* and *Night of the
  Living Dead*. Models: `electric_stove`,
  `painted_wooden_cabinet`, `painted_wooden_cabinet_02`, `painted_wooden_shelves`, `painted_wooden_table`, `painted_wooden_chair_01`,
  `pot_enamel_01`, `brass_pan_01`, `carved_wooden_plate`, `tea_set_01`, `lemon`, `food_ginger_01`, `sweet_potato`, `wall_clock`. Surfaces: `old_linoleum_flooring_01`, `kitchen_wood`, `square_tiled_wall`.

**A street that joins them all.** The doors of all sets in one studio street, so that one walks from film to film without a menu. The halls exist
(`HallBuilder`), and `FloorHost` can change the set; what is missing is the street and a door that loads the next hall while one opens it.

## 4. The last invented films go, and decisions change real ones

- **Lessons, days, the title and the camera test stand on five invented films.** Give each of them a real scene that teaches the same: who uses them is
  found with `grep -rn "reelOffice\|reelAlley\|inventoryRoom\|saltDay\|saltDusk\|notesStage\|chairNight\|chairMorning"`. The numbers of a lesson (where the lamps
  stand, which answer is right) are measured on its scene, so every one of them has to be solved again, and the tests say when that is done.
- **Decisions that change the film.** The wish: decisions on the set change the people, the film and its end, as in the great interactive dramas. The
  stories for it are written already, by life: the bridge of *The General* could fall only once; the cloak of the Phantom was
  painted red by hand; nobody put a copyright notice on *Night of the Living Dead*, and everybody could show it without paying. The player stands in the place of the ones who decided:
  a clock of 8 to 12 seconds, two or three answers, what happened then, and what would have happened. Every fact with a source, and every "what if" named as one.
- **How to build it.** Data and pure functions in `StudioCore`: a node has a set, people, a job or none, and choices with their effects; a state
  holds trust, money, days, the film and what was said. The tests walk through all of it: every node can be reached, every ending too, no
  way ends nowhere, and every decision comes back later. `SetDay` can play a node as it is.

## 5. Walk into the scene: what comes next

The mode is there since 2.1 (`StudioCore/Inside`, `App/Floor/InsideDesk.swift`): seven stations, reasons for every choice, a director with a wish, a switch
between the film and one's own version. Still open:

- **By hand.** Carry a lamp round the face and see the shadow go; take the camera to a place of one's own and keep it as a version.
- **Another way to play it.** The actors rehearse the same lines louder, smaller, faster (`intensity` of a `Reading`), and the needles answer.
- **Two takes side by side.** The film left, one's own version right, in the same moment of the same `Performance`. Now they can be switched, not compared.
- **Match the shot.** A picture of the film's own shot, and the player looks for the place, the height and the lens. Every cross on the floor is an answer.
- **Keep it.** A version becomes a film of the player's own (`FilmProject`) with one press.
- **Moves.** Dolly zoom, slow push-in, whip pan, one long take: the stations know only cameras that stand still.
- **What the film itself did**, one sentence for each station of each scene, after looking at the original again.

## 6. More for a film of one's own

- More than two people in a scene. `ScriptScene`, `AutoCrew` and `Performance` think of `a` and `b` in many places; the walkable
  set can already hold everybody.
- Several ideas for one scene side by side, and one of them goes into the film.
- Genres as a contract with the audience: what each of them promises, which light, lenses, pace and sounds belong to it, and
  what happens when it is broken on purpose. Mixtures and parodies too.
- Pictures for the lessons that are only questions or boards.

## 7. Voices

- **A better Persian accent.** Stress is right since 1.3 (`PersianStress.swift`). Still open: the short *e* that joins two words
  where the writing leaves it out, words that are written alike and said differently, the rhythm of long sentences, and breaths.
  Somebody who speaks Persian from childhood has to listen: `stageshot say x.wav "…" --voice parisa`.
- **Voices of real men in Persian.** They have to be small, run on the device, and have a licence that allows them here.
- **The voices of the films themselves.** Three of the films have sound (*His Girl Friday*, *D.O.A.*, *Night of the Living Dead*), and they are free with everything
  that is heard in them; read once more about the rights of performers before it is done. Cut out each line, take away the noise, and
  let the actors on the set move their lips to it (`VoiceBooth.lips(for:saying:)` finds them in any recording). A switch then changes between the voice
  of 1940 and the one that the game makes. The silent films keep their cards.
- **More to do with one's own voice:** call "Action!" and "Cut!" aloud, give an actor a note and hear the next take, cast by
  ear, make the noises of a scene with hands and mouth, read one's own script with the actors.

## 8. More equipment to switch on

Menus like those of the four cameras for a recorder, a lamp, a light meter, a monitor, a wireless link, a gimbal and a slate
with time code. They are of our own design and copy nobody's. A test bench: take a thing out of the rental house and try it on
the set. A tool box for real shoots: slate, depth of field, field of view, viewfinder, storage and power, the way of the sun,
teleprompter.

## 9. A real place from the camera of the phone

Walk through a real room with an iPhone that has a LiDAR scanner, and get a `Location` that can be lit and filmed: walls,
openings, furniture. Without such a scanner a photograph becomes the view behind a set. Import of USDZ and OBJ. It needs the
permission for the camera, a text that explains it, and somebody with the phone.

## 10. Practice without an end

Guess the lens, match a frame, match a light, cut on the breath, the shot of the day. Seeded with `Dice`, scored in
`StudioCore`, like the eye test (`BlindTest`).

## 11. How it looks

- **The faces.** They are game models from 2020: stiff lids, no wrinkles that come and go, little play in the cheeks. That is
  the largest gap to a large production. New heads with more expressions would help most.
- A title screen in the alley in front of a picture house, with the name of the game over its doors and the player's own posters in
  the cases. Cards with pictures in the menus. A more artistic typeface for titles, under a free licence, for both languages.

## 12. Every device

- **Apple TV and Vision Pro:** nobody has looked at Persian, at the own film or at anything newer than 1.0 there. In the
  `Workshop` workflow: `play-vision tour-fa-pad tour-fa-tv tour-fa-vision tour-own-tv tour-own-vision`. The rented Vision Pro
  was so slow that its five runs have to be done again.
- **iPad and Mac:** `OtherDevicesUITests`, and the camera test, the eye test and the newest jobs on the set.
- **Large text**, and VoiceOver for one whole lesson.
- **Saving a film** (`App/Core/Exporter.swift`) should wait when the player leaves the game, and go on afterwards.
- A small companion for Apple Watch, if wanted: 39 of the 113 lessons are questions, boards and mixes that need no set.
  `StudioCore` runs on a watch as it is; `StageEngine` cannot, because watchOS has no Metal.

## 13. What needs a paid Apple Developer account

TestFlight (the way is in the handover), progress in iCloud, Game Center, and SharePlay for a premiere with friends. Without it
the game runs seven days on a phone and then has to be put on it again with `./install.sh phone`.

## Small things

- A name typed in Persian on a Mac, the boom lesson, and the days in the PDF of one's own film have not been looked at.
- Very long lists in that PDF could run over the edge of a page.
- `Tools/ci/round.sh` has no tours for `house`, `voices`, `menus` and `floor`.
- Motions that nobody uses can be taken out of `Content/clips.*`.
- In the narrow alley of "Reel Five" the pole throws a shadow for a few seconds whatever the helper does, so its boom day ends at 88 instead of 90
  and more.
- While the helper shows how to direct, it now and then stays in the set after a talk with the actors and is in the picture for up to five seconds.
