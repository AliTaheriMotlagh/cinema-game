import FilmScience
import Foundation
import StageModel
import simd

extension Curriculum {
    // MARK: Gaffer

    static let lighting: [Lesson] = [
        gfPattern, gfSoft, gfThree, gfSquare, gfMotivated, gfWindow, gfNight,
    ]

    private static let gfPattern: Lesson = stage(
        "gf.pattern", "gaffer", "Rembrandt’s triangle", "Put the key about 45° round and well above the eyes. The nose shadow meets the cheek shadow and leaves a small triangle of light under the far eye. Painters knew it; every face forgives it.",
        steps: ["Move the key round until it stands about 45° from her nose.", "Raise it to 30° or more.", "Look for the triangle on the dark cheek."],
        tools: [.lights], goals: [Goal("Key 36° to 60° round", .keyAngle("a"), 36...60), Goal("Key 24° or higher", .keyElevation("a"), 24...55), Goal("Exposure holds", .faceStops("a"), -0.8...0.9)],
        start: setup("stage", [("a", "mara", 0, 0.8, 0)], haze: 0.05, camera: camera(2.8, wb: 3200, lens: 75), practicals: dark),
        prepare: all(frame(2.1, 0, lens: 75), lamp("key", "Key", "fresnel650", 4, 4, 2.4, 0.2, beam: 24)), solve: lamp("key", "Key", "fresnel650", 48, 36, 2.4, 0.2, beam: 24)
    )

    private static let gfSoft: Lesson = stage(
        "gf.soft", "gaffer", "Big is soft", "Softness is not about dim. It is about how large the lamp looks from the actor’s chair. A bare bulb is a point. A bedsheet at arm’s length is a sky.",
        steps: ["Her nose cuts a hard shadow.", "Put diffusion in front of the lamp, or bring a larger source closer.", "Make the light look at least 25° wide from her place, then reset the level."],
        tools: [.lights], goals: [Goal("Source looks 25° wide", .keySize("a"), 25...150), Goal("Exposure holds", .faceStops("a"), -0.8...0.9)],
        start: setup("stage", [("a", "ines", 0, 0.8, 0)], haze: 0.05, camera: camera(2.8, wb: 3200, lens: 75), practicals: dark),
        prepare: all(frame(2.1, 0, lens: 75), lamp("key", "Key", "fresnel2k", 40, 32, 3.2, 0.2, beam: 30)), solve: lamp("key", "Key", "fresnel2k", 40, 32, 2.0, 0.1, diffusion: .full, beam: 40)
    )

    private static let gfThree: Lesson = stage(
        "gf.three", "gaffer", "Three lamps", "Key gives shape. Fill decides how deep the shadow goes. Back light cuts the actor out of the dark. Learn the three, then learn to take them away.",
        steps: ["Switch on the back light and bring it above the face level.", "Raise the fill until the ratio sits between 2:1 and 5:1.", "Keep the key as it is."],
        tools: [.lights], goals: [Goal("Ratio 2:1 to 5:1", .contrast("a"), 2...5), Goal("Back light separates", .rim("a"), -0.5...3.5), Goal("Lit side near grey", .faceStops("a"), -0.7...0.9)],
        start: setup("stage", [("a", "theo", 0, 0.8, 0)], haze: 0.1, camera: camera(2.8, wb: 3200, lens: 65), practicals: dark),
        prepare: all(frame(2.6, 0, lens: 65), lamp("key", "Key", "panel", 45, 30, 1.8, 0.1, kelvin: 3200), lamp("fill", "Fill", "book", -40, 8, 2.8, -6, kelvin: 3200), lamp("back", "Back|a lamp", "fresnel650", 165, 42, 2.4, 0.6, beam: 26), set { $0.state.updateLight("back") { $0.isOn = false } }),
        // All three from the beginning: on a working day somebody has turned them down or off before you come.
        solve: all(lamp("key", "Key", "panel", 45, 30, 1.8, 0.1, kelvin: 3200), lamp("fill", "Fill", "book", -40, 8, 2.8, -1.9, kelvin: 3200), lamp("back", "Back|a lamp", "fresnel650", 165, 42, 2.4, 0.6, beam: 26))
    )

    private static let gfSquare: Lesson = stage(
        "gf.square", "gaffer", "Twice as far, a quarter as bright", "Light spreads. Double the distance and it covers four times the area, so each face gets a quarter. Two people near one lamp are never equal; move the lamp back and they are.",
        steps: ["Mara is far brighter than Sam.", "Pull the lamp back until both faces match within two thirds of a stop.", "Turn it up to pay for the distance."],
        tools: [.lights], goals: [Goal("Mara exposed", .faceStops("a"), -0.8...0.7), Goal("Sam exposed", .faceStops("b"), -1.3...0.7)],
        start: setup("stage", [("a", "mara", -0.75, 0.8, 0), ("b", "sam", 0.75, 0.8, 0)], haze: 0.05, camera: camera(2.8, wb: 5600, lens: 40), practicals: dark),
        prepare: { s, people in
            Operator.frame(&s.state.camera, on: people["a"]!, heads: 5, angle: 0, eyes: SIMD2(0.3, 0.36))
            s.state.lights = [FilmLight(id: "key", name: "Key", fixture: "daylight1200", position: SIMD3(-1.75, 2.0, 1.55), target: people["a"]!.eyes, dimmer: 0.02, beam: 50)]
        }, solve: { s, people in
            let target = (people["a"]!.eyes + people["b"]!.eyes) / 2
            var key = FilmLight(id: "key", name: "Key", fixture: "daylight1200", position: SIMD3(-2.6, 3.4, 6.2), target: target, beam: 40)
            key.dimmer = min(1, Gaffer.lux(stops: 0.1, camera: s.camera) / key.illuminance(at: Double(simd_distance(key.position, target))))
            s.state.lights = [key]
        }
    )

    private static let gfMotivated: Lesson = stage(
        "gf.motivated", "gaffer", "Blame the lamp", "Audiences accept any light that has a reason. Put a practical in shot, then sneak a stronger lamp of the same colour in from the same side. They will believe the table lamp did it.",
        steps: ["Turn on the desk lamp.", "Place your key on the lamp’s side of the face.", "Match its colour: warm."],
        tools: [.lights, .practicals], goals: [Goal("Skin looks warm", .warmth("a"), 8...150), Goal("Face exposed", .faceStops("a"), -1.2...0.8), Goal("Key from the lamp side", .keyAngle("a"), 25...85), Goal("Shape, not flat", .contrast("a"), 2.5...64)],
        start: setup("office", office, haze: 0.4, camera: camera(2.8, wb: 4300), practicals: ["desk": .init(isOn: false), "street": .init(isOn: true, dimmer: 0.5)]),
        prepare: all(frame(3, 12), lamp("key", "Key", "panel", 5, 20, 1.8, 0, kelvin: 6500)), solve: all(set { $0.state.practicals["desk"] = .init() }, lamp("key", "Key", "panel", -58, 14, 1.4, -0.2, kelvin: 2700))
    )

    private static let gfWindow: Lesson = stage(
        "gf.window", "gaffer", "Hold the window", "Outside is brighter than inside, always. Expose for the face and the window burns; expose for the window and the face is a hole. The answer is more light inside.",
        steps: ["The iris is set for the window. Leave it.", "Bring in a large, strong daylight source beside the camera.", "Lift the face to within a stop and a half of grey."],
        tools: [.lights], goals: [Goal("Face lifted", .faceStops("a"), -1.5...0.5), Goal("Window not burnt", .clipped, 0...6), Goal("Soft source", .keySize("a"), 18...160), Goal("Lamp out of shot", .gearInShot, 0...0)],
        start: setup("living", [("a", "mara", -0.9, -0.2, 95)], hour: 11, haze: 0.1, cloud: 0.95, camera: camera(11, wb: 5600, lens: 35)),
        prepare: all(frame(4.6, 22, lens: 35, eyes: SIMD2(0.62, 0.38)), lamp("key", "Key", "softbox", 50, 25, 2.4, -5, kelvin: 5600)), solve: lamp("key", "Key", "softbox", 60, 10, 1.8, -0.4, kelvin: 5600)
    )

    private static let gfNight: Lesson = stage(
        "gf.night", "gaffer", "Black is a colour", "Night is not dark; it is contrast. Keep big areas black, light edges instead of fronts, and wet the ground so every lamp appears twice.",
        steps: ["Light him from behind and the side, so the edge glows.", "Wet the alley and add a little haze.", "Keep the face at least a stop under."],
        tools: [.lights, .rain, .haze], goals: [Goal("Edge brighter than face", .rim("a"), 0.8...8), Goal("Face under", .faceStops("a"), -5...(-0.8)), Goal("Wet ground", .wetness, 0.5...1), Goal("Haze in the air", .haze, 0.25...0.8)],
        start: setup("alley", [("a", "theo", -0.4, -2.2, 0)], haze: 0, camera: camera(2.8, wb: 3800, lens: 28), practicals: ["wall": .init(dimmer: 0.35)]),
        prepare: all(frame(11, 8, lens: 28, eyes: SIMD2(0.42, 0.42)), lamp("key", "Key", "daylight1200", 10, 20, 3.5, 1, beam: 40)),
        solve: all(lamp("key", "Key", "daylight1200", 158, 34, 4, 1.4, beam: 34), set { $0.state.atmosphere.wetness = 0.9; $0.state.atmosphere.haze = 0.45 })
    )

    // MARK: Grip

    static let grip: [Lesson] = [
        grNegative, grBounce, grSilk, grDolly,
    ]

    private static let grNegative: Lesson = stage(
        "gr.negative", "grip", "Taking light away", "White walls fill every shadow for free, and you did not ask them to. A black flag close to the dark cheek drinks that light and brings the shape back.",
        steps: ["Bring the flag to her dark side, just out of frame.", "Closer is darker.", "Push the ratio above 5:1."],
        tools: [.grip, .lights], goals: [Goal("5:1 or more", .contrast("a"), 5...64), Goal("Lit side holds", .faceStops("a"), -1...0.9), Goal("Flag out of shot", .gearInShot, 0...0)],
        start: setup("living", [("a", "mara", 0.1, 0.1, 0)], hour: 23, haze: 0, camera: camera(2.8, wb: 5400, lens: 65), practicals: ["lamp": .init(isOn: false), "pendant": .init(isOn: false), "window": .init(isOn: false)]),
        prepare: { s, people in
            frame(2.3, 0, lens: 65)(&s, people)
            lamp("key", "Key", "softbox", 68, 18, 1.7, 0.1, kelvin: 5600)(&s, people)
            lamp("fill", "Room bounce", "book", -55, 12, 2.6, -1.6, kelvin: 5600)(&s, people)
            s.state.grip = [GripPiece(id: "flag", kind: .flag, position: SIMD3(-2.6, 1.5, 2.6), target: people["a"]!.eyes)]
        }, solve: { s, people in
            let p = people["a"]!, lamp = s.state.lights.first { $0.id == "fill" }!
            let toward = simd_normalize(lamp.facePosition - p.eyes)
            s.state.grip = [GripPiece(id: "flag", kind: .flag, position: p.eyes + toward - p.facing * 0.2, target: p.eyes, width: 1, height: 1.4)]
        }
    )

    private static let grBounce: Lesson = stage(
        "gr.bounce", "grip", "Light for nothing", "A white board needs no cable. Hold it where the sun can hit it and it hands the light back, soft and at the right colour.",
        steps: ["Her face is in shadow with the sun behind her.", "Stand the white board in front of her, tilted to catch the sun.", "Come close until the face lifts, but stay under the frame."],
        tools: [.grip], goals: [Goal("Face lifted", .faceStops("a"), -1.9...1), Goal("Sun still on her hair", .rim("a"), 0.5...8), Goal("Board out of shot", .gearInShot, 0...0)],
        start: setup("desert", [("a", "ruth", 0.7, 1.5, 100)], hour: 16.6, haze: 0.05, camera: camera(5.6, wb: 5600, ei: 400, nd: 6, lens: 65)),
        prepare: { s, people in
            frame(2.8, 25, lens: 65)(&s, people)
            s.state.grip = [GripPiece(id: "board", kind: .bounce, position: people["a"]!.eyes + SIMD3(4, 1, 3), target: people["a"]!.eyes + SIMD3(9, 0, 9))]
        }, solve: { s, people in
            let p = people["a"]!
            s.state.grip = [GripPiece(id: "board", kind: .bounce, position: p.eyes + p.facing * 0.6 + SIMD3(0, -0.9, 0) + simd_normalize(simd_cross(SIMD3(0, 1, 0), p.facing)) * 0.75, target: p.eyes, width: 3, height: 1.4)]
        }
    )

    private static let grSilk: Lesson = stage(
        "gr.silk", "grip", "A smaller sky", "Noon sun digs holes for eyes. Stretch a silk overhead and the sun becomes the silk: large, close and kind.",
        steps: ["Hold the silk between the sun and her head.", "Keep it low and close, but out of shot.", "Open the iris to pay for what the silk took."],
        tools: [.grip, .iris, .filter], goals: [Goal("Sun no longer strikes her", .contrast("a"), 1...3), Goal("Face exposed", .faceStops("a"), -1.2...1), Goal("Silk out of shot", .gearInShot, 0...0)],
        start: setup("desert", [("a", "ruth", 0.7, 1.5, 20)], hour: 13.5, haze: 0.05, camera: camera(5.6, wb: 5600, ei: 400, nd: 6, lens: 65)),
        prepare: { s, people in
            frame(2.8, 15, lens: 65)(&s, people)
            s.state.grip = [GripPiece(id: "silk", kind: .silk, position: people["a"]!.eyes + SIMD3(-4, 1.2, 0), target: people["a"]!.eyes + SIMD3(-4, 5, 0), width: 2.4, height: 2.4)]
        }, solve: { s, people in
            let p = people["a"]!, (altitude, azimuth) = SunModel().position(hour: 13.5)
            let a = altitude * .pi / 180, z = azimuth * .pi / 180
            let east: Double = cos(a) * sin(z), north: Double = cos(a) * cos(z)
            let sun = SIMD3<Float>(Float(east), Float(sin(a)), Float(-north))
            s.state.grip = [GripPiece(id: "silk", kind: .silk, position: p.eyes + sun * 1.0, target: p.eyes + sun * 9, width: 2.4, height: 2.4)]
            s.camera.exposure.tStop = 4
        }
    )

    private static let grDolly: Lesson = .init(
        id: "gr.dolly", role: "grip", title: "The invisible push", principle: "A slow push says: come closer, something is changing. If the audience notices the track, it was too fast, or it started before the thought did.",
        steps: ["Johnny teases his sister, and every time he comes a little nearer. Push as each of his lines begins.", "Lean in gently, with the first word and not before."],
        activity: .cue(CueLesson(scene: "cemetery1", prompt: "Lean into the push as Johnny starts to speak", button: "Push", moments: .lines("b", lead: 0), tolerance: 0.6, sound: "track"))
    )

    // MARK: Art, costume, make-up

    static let design: [Lesson] = [
        pdPalette, sdEvidence, coSeparate, muShine, coDays,
    ]

    private static let pdPalette: Lesson = stage(
        "pd.palette", "designer", "Paint the feeling", "A wall is the biggest lamp shade on set. Its colour lands on every face. Choose two or three colours for the film and defend them.",
        steps: ["Paint the walls darker so faces come forward.", "Pick a colour far from her dress on the wheel."],
        tools: [.paint, .wardrobe], goals: [Goal("Walls step back", .paintBrightness("walls"), 0.2...0.72), Goal("Colours oppose", .hueDistance("a", "walls"), 110...180)],
        start: setup("living", [("a", "mara", 0.2, -0.4, 5)], hour: 10, camera: camera(4, wb: 5400, nd: 2, lens: 35)),
        prepare: all(lamp("key", "Key", "softbox", 40, 25, 2.4, 0.2, kelvin: 5600), frame(7, 10, lens: 35), set { $0.state.actors[0].wardrobe = RGB(1, 0.72, 0.6); $0.state.paint["walls"] = RGB(1, 0.9, 0.86) }), solve: set { $0.state.paint["walls"] = RGB(0.3, 0.52, 0.55) }
    )

    private static let sdEvidence: Lesson = stage(
        "sd.evidence", "props", "Every object testifies", "Set dressing is biography. Remove anything that could belong to anybody. This is the room of the director in “Haji Agha”, who has no idea for his next film: what stays on his shelf, and what never would?",
        steps: ["Strike the wine: nobody will give him money for a film if he pours it out here.", "Strike the moving boxes: he is not leaving.", "Keep the projector. It is what he lives for."],
        tools: [.dressing], goals: [Goal("Bottles gone", .struck("bottles"), 1...1), Goal("Boxes gone", .struck("boxes"), 1...1), Goal("Projector stays", .struck("projector"), 0...0), Goal("Books stay", .struck("books"), 0...0)],
        start: setup("office", office, haze: 0.2, camera: camera(4, lens: 28)), prepare: all(lamp("key", "Key", "softbox", -35, 5, 3, 0.6, kelvin: 3400), frame(9, 8, lens: 25)), solve: set { $0.state.struck = ["bottles", "boxes"] }
    )

    private static let coSeparate: Lesson = stage(
        "co.separate", "costume", "Dressed against the room", "If the coat matches the wall, the actor becomes furniture. Separate them by hue or by brightness, and save the strongest colour in the film for one person.",
        steps: ["The walls are green. Dye his jacket away from green.", "Keep it believable: not too saturated."],
        tools: [.wardrobe], goals: [Goal("Away from the wall colour", .hueDistance("a", "walls"), 90...180), Goal("Believable dye", .wardrobeSaturation("a"), 0.12...0.62)],
        start: setup("office", office, camera: camera(2.8, lens: 40)),
        prepare: all(lamp("key", "Key", "panel", 40, 30, 1.8, 0.2, kelvin: 3600), frame(4.4, 14, lens: 40), set { $0.state.paint["walls"] = RGB(0.62, 1, 0.74); $0.state.actors[0].wardrobe = RGB(0.7, 1, 0.8) }), solve: set { $0.state.actors[0].wardrobe = RGB(1, 0.62, 0.55) }
    )

    private static let muShine: Lesson = stage(
        "mu.shine", "makeup", "Kill the shine", "Hot lamps make skin shine, and the camera reads shine as fear. That is a tool. Powder it for control; leave it when the character should sweat.",
        steps: ["He is calm in this scene. The forehead says otherwise.", "Add powder until the hot spot fades. Not so much that he turns to chalk."],
        tools: [.powder], goals: [Goal("Shine under control", .powder("a"), 0.55...0.9)], start: setup("office", office, haze: 0, camera: camera(2.8, lens: 75)),
        prepare: all(lamp("key", "Key", "fresnel650", 28, 42, 1.8, 0.5), lamp("back", "Back|a lamp", "fresnel650", -150, 40, 2, 0.8), frame(1.9, 8, lens: 75), set { $0.state.actors[0].powder = 0 }), solve: set { $0.state.actors[0].powder = 0.7 }
    )

    private static let coDays: Lesson = .init(
        id: "co.days", role: "costume", title: "Story days", principle: "Scenes are shot out of order, but clothes live in order. Break the script into story days, and give every change a reason the audience could guess.",
        steps: ["Put each outfit in the right part of the story.", "Whatever gets dirty on the way stays dirty."],
        activity: .board(BoardLesson(prompt: "Dress Johnnie through “The General”", unit: "", cards: [
            .init(id: "sunday", title: "His best suit", detail: "He visits Annabelle", size: 1, tint: 1), .init(id: "work", title: "Clean work clothes", detail: "He is proud of his engine", size: 1, tint: 2),
            .init(id: "soot", title: "The same clothes, black with soot", detail: "He has fed the fire alone", size: 1, tint: 2), .init(id: "enemy", title: "A stolen uniform", detail: "The enemy must not know him", size: 1, tint: 3), .init(id: "officer", title: "The uniform of an officer", detail: "At last", size: 1, tint: 4),
        ].shuffledForPlay(), slots: [.init(id: "d1", title: "Before the chase", capacity: 2), .init(id: "d2", title: "Behind the enemy’s lines", capacity: 2), .init(id: "d3", title: "Home again", capacity: 2)], demands: [
            .init(text: "For Annabelle he dresses up", rule: .inSlot("sunday", ["d1"])), .init(text: "Clean before black", rule: .before("work", "soot")), .init(text: "The soot comes with the chase", rule: .inSlot("soot", ["d2"])),
            .init(text: "Nobody hides in his own clothes", rule: .order(["soot", "enemy"])), .init(text: "The officer comes last", rule: .inSlot("officer", ["d3"])), .init(text: "All outfits placed", rule: .placeAll),
        ], solution: ["d1": ["sunday", "work"], "d2": ["soot", "enemy"], "d3": ["officer"]]))
    )

    // MARK: Stunts, effects, compositing

    static let effects: [Lesson] = [
        stFall, fxRain, fxCue, vxKey, vxMatch,
    ]

    private static let stFall: Lesson = .init(
        id: "st.fall", role: "stunts", title: "Do the sum first", principle: "A jump is arithmetic. Speed and angle decide where you land; the mat only decides how it feels. Do the sum, add a margin, then test it with sandbags before a person goes near it.",
        steps: ["Set speed and ramp so the landing falls on the mat, 5.5 to 6.5 metres out.", "Keep the drop onto the mat under 9 metres a second.", "Make the mat thick enough to stop gently: under 9 g."],
        activity: .mix(MixLesson(prompt: "Plan the rooftop jump", controls: [
            .init(id: "speed", title: "Run-up speed", range: 3...10, start: 9, unit: "m/s"), .init(id: "angle", title: "Take-off angle", range: 0...45, start: 5, unit: "°"), .init(id: "mat", title: "Mat thickness", range: 0.2...2, start: 0.3, unit: "m"),
        ], preview: .none, model: { v in
            let a = v[1] * .pi / 180, vx = v[0] * cos(a), vy = v[0] * sin(a), drop = 2.0
            let t = (vy + (vy * vy + 2 * 9.81 * drop).squareRoot()) / 9.81, land = (vy * vy + 2 * 9.81 * drop).squareRoot()
            return [.init(label: "Landing point", value: vx * t, target: 5.5...6.5, unit: "m"), .init(label: "Impact speed", value: land, target: 0...9, unit: "m/s"), .init(label: "Stopping force", value: land * land / (2 * v[2] * 0.7) / 9.81, target: 0...9, unit: "g")]
        }, solution: [6.8, 20, 0.7]))
    )

    private static let fxRain: Lesson = stage(
        "fx.rain", "sfx", "Rain needs a back light", "Rain lit from the front is invisible. Light it from behind and every drop is a spark. The same goes for smoke: it shows the beam only when the beam comes towards you.",
        steps: ["Raise haze and water.", "Swing the lamp behind him, facing the lens."],
        tools: [.haze, .rain, .lights], goals: [Goal("Back lit", .rim("a"), 1...9), Goal("Smoke reads", .haze, 0.35...0.8), Goal("Ground soaked", .wetness, 0.7...1)],
        start: setup("alley", [("a", "otis", 0.2, -2.4, 0)], haze: 0.05, camera: camera(2, wb: 4300, lens: 40)), prepare: all(frame(7, 5, lens: 40), lamp("key", "Beam|a lamp", "daylight4k", 12, 25, 4.5, 1.2, beam: 34)),
        solve: all(lamp("key", "Beam|a lamp", "daylight4k", 172, 30, 5, 2, beam: 34), set { $0.state.atmosphere.haze = 0.55; $0.state.atmosphere.wetness = 0.95 })
    )

    private static let fxCue: Lesson = .init(
        id: "fx.cue", role: "sfx", title: "On the word", principle: "An effect a beat late is a mistake; a beat early is a spoiler. Fire on the word, and rehearse the word, not the clock.",
        steps: ["Wind over the graves. Listen to Barbra.", "Trigger the gust as each of her lines begins."],
        activity: .cue(CueLesson(scene: "cemetery1", prompt: "A gust on each of Barbra’s lines", button: "Fire", moments: .lines("a", lead: 0), tolerance: 0.5, sound: "gust"))
    )

    private static let vxKey: Lesson = stage(
        "vx.key", "vfx", "Pull the green", "The computer removes one colour. Take too little and a green fringe stays; take too much and the hair goes with it. Kill the spill that bounced onto the shoulders last.",
        steps: ["Raise key strength fully.", "Lower tolerance until no green is left.", "Remove spill from the edges."],
        tools: [.key], goals: [Goal("No green left", .greenLeft, 0...0.3), Goal("Spill removed", .spill, 0.5...1)],
        start: Setup(state: setup("stage", [("a", "julian", 0, 0.6, 0)], hour: 12, haze: 0, camera: camera(2.8, wb: 5000, lens: 50, aspect: .wide)).state, key: { var k = KeySettings(); k.tolerance = 0.62; k.softness = 0.05; k.strength = 0.4; return k }(), plate: "plate_desert"),
        prepare: all(lamp("key", "Key", "softbox", 40, 28, 2.4, 0.2, kelvin: 5000), frame(3.6, 2, lens: 50)), solve: set { $0.key?.strength = 1; $0.key?.tolerance = 0.12; $0.key?.softness = 0.2; $0.key?.spill = 0.85 }
    )

    private static let vxMatch: Lesson = stage(
        "vx.match", "vfx", "Belong to the plate", "A good key still looks false if the background is sharper, brighter or cleaner than the actor. Match exposure, then blur the plate as the lens would.",
        steps: ["Bring the plate down to the actor’s light.", "Blur it as a 50 mm lens at T2.8 would.", "Clean the spill."],
        tools: [.key], goals: [Goal("Plate exposure matches", .plateExposure, -1.6...(-0.4)), Goal("Plate out of focus", .plateBlur, 0.3...0.75), Goal("No green left", .greenLeft, 0...1), Goal("Spill removed", .spill, 0.5...1)],
        start: Setup(state: setup("stage", [("a", "ines", 0, 0.6, 0)], hour: 12, haze: 0, camera: camera(2.8, wb: 5000, lens: 50, aspect: .wide)).state, key: { var k = KeySettings(); k.tolerance = 0.12; k.softness = 0.2; k.plateExposure = 1.5; return k }(), plate: "plate_alley"),
        prepare: all(lamp("key", "Key", "softbox", 40, 28, 2.4, -0.3, kelvin: 4300), frame(3.6, 4, lens: 50)), solve: set { $0.key?.plateExposure = -0.9; $0.key?.plateBlur = 0.5; $0.key?.spill = 0.85 }
    )

    // MARK: Editor, colourist, marketing

    static let finishing: [Lesson] = [
        edCut, edShape, clBalance, clLook, mkTrailer, mkRelease,
    ]

    private static let edCut: Lesson = .init(
        id: "ed.cut", role: "editor", title: "Cut on the thought", principle: "Do not cut when someone stops talking. Cut when the other person understands. The best cuts land just before the next line, on the breath in.",
        steps: ["Watch Hildy and Walter talk.", "Tap Cut about a third of a second before each of Walter’s lines.", "Feel the breath, not the word."],
        activity: .cue(CueLesson(scene: "ring1", prompt: "Cut to Walter just before he speaks", button: "Cut", moments: .lines("a", lead: 0.3), tolerance: 0.45, sound: "cut"))
    )

    private static let edShape: Lesson = .init(
        id: "ed.shape", role: "editor", title: "Wide, close, closer", principle: "Start a scene far away and earn the close-up. Spend it too early and there is nowhere left to go.",
        steps: ["Build the scene from the shots in the bin.", "Hold the closest shot for the line that changes everything."],
        activity: .board(BoardLesson(prompt: "Assemble the scene in the cemetery", unit: "s", cards: [
            .init(id: "wide", title: "Wide: a hill with graves", detail: "Where are we?", size: 5, tint: 0), .init(id: "two", title: "Two-shot at the grave", detail: "“Church was this morning, huh?”", size: 8, tint: 1), .init(id: "johnny", title: "Close on Johnny", detail: "“They’re coming to get you, Barbra.”", size: 6, tint: 2),
            .init(id: "barbra", title: "Close on Barbra", detail: "“Stop it!”", size: 7, tint: 3), .init(id: "eyes", title: "Extreme close: her eyes", detail: "“There comes one of them now.”", size: 3, tint: 4), .init(id: "out", title: "Wide: a man between the stones", detail: "He is quite near", size: 5, tint: 0),
        ].shuffledForPlay(), slots: [.init(id: "cut", title: "The scene", capacity: 40)], demands: [
            .init(text: "Show the place first", rule: .before("wide", "two")), .init(text: "Two-shot before singles", rule: .before("two", "johnny")), .init(text: "First he teases, then she scolds", rule: .before("johnny", "barbra")),
            .init(text: "Her eyes only when the joke is over", rule: .before("barbra", "eyes")), .init(text: "End wide", rule: .order(["eyes", "out"])), .init(text: "Use every shot", rule: .placeAll),
        ], solution: ["cut": ["wide", "two", "johnny", "barbra", "eyes", "out"]]))
    )

    private static let clBalance: Lesson = stage(
        "cl.balance", "colorist", "Neutral first", "Before you give a shot a mood, take away its accidents. Balance until white is white and grey sits in the middle. Then, and only then, have an opinion.",
        steps: ["The shot is far too blue and dark.", "Warm it until the picture reads neutral.", "Raise exposure to a normal level."],
        tools: [.grade], goals: [Goal("Picture neutral", .pictureWarmth, -0.035...0.07), Goal("Colour kept", .pictureSaturation, 0.02...0.4)],
        start: Setup(state: setup("living", [("a", "ruth", 0.1, -0.2, 0)], hour: 10, haze: 0.1, camera: camera(4, wb: 3000, lens: 40)).state, grade: Grade(look: "neutral")),
        prepare: all(lamp("key", "Key", "softbox", 40, 25, 2.2, 0, kelvin: 5600), frame(4, 12, lens: 40)), solve: set { $0.grade.temperature = 0.78 }
    )

    private static let clLook: Lesson = stage(
        "cl.look", "colorist", "One mood", "A look is a promise the whole film keeps. Load a stock, then set how strongly it speaks. Watch the skin: it is the first thing an audience knows is wrong.",
        steps: ["Load Harbour, the thriller look.", "Keep it between half and full strength.", "Add a little contrast."],
        tools: [.grade], goals: [Goal("Harbour look", .look("harbour"), 0.5...1), Goal("A little more contrast", .gradeContrast, 1.04...1.35)],
        start: Setup(state: setup("office", officeTwo, haze: 0.45, camera: camera(2.8, wb: 4000, lens: 40)).state, grade: Grade(look: "neutral")),
        prepare: all(lamp("key", "Key", "panel", 45, 30, 1.6, 0.2, kelvin: 3400), frame(5, 22, lens: 40)), solve: set { $0.grade.look = "harbour"; $0.grade.lookStrength = 0.85; $0.grade.contrast = 1.12 }
    )

    private static let mkTrailer: Lesson = .init(
        id: "mk.trailer", role: "marketing", title: "Ask, do not answer", principle: "A trailer is not a short film. It is a question that costs one ticket to answer. Give the world, the trouble and the face. Never the ending.",
        steps: ["Build a trailer of at most 60 seconds.", "Leave the ending in the bin."],
        activity: .board(BoardLesson(prompt: "Cut the trailer of D.O.A.", unit: "s", cards: [
            .init(id: "world", title: "San Francisco at night, a bar, loud music", detail: "The world", size: 12, tint: 1), .init(id: "trouble", title: "“I want to report a murder.”", detail: "The trouble", size: 14, tint: 2), .init(id: "montage", title: "Stairs, a gun, a crowded street, running", detail: "The rhythm", size: 18, tint: 3),
            .init(id: "title", title: "Title card and date", detail: "The ask", size: 8, tint: 4), .init(id: "ending", title: "Who did it, and why", detail: "The ending", size: 15, tint: 5),
        ].shuffledForPlay(), slots: [.init(id: "trailer", title: "Trailer", capacity: 60), .init(id: "bin", title: "Leave out", capacity: 100)], demands: [
            .init(text: "World, then trouble", rule: .before("world", "trouble")), .init(text: "Trouble, then speed", rule: .before("trouble", "montage")), .init(text: "Title last", rule: .order(["montage", "title"])),
            .init(text: "Never the ending", rule: .inSlot("ending", ["bin"])), .init(text: "A minute at most", rule: .capacity), .init(text: "Title is in", rule: .inSlot("title", ["trailer"])),
        ], solution: ["trailer": ["world", "trouble", "montage", "title"], "bin": ["ending"]]))
    )

    private static let mkRelease: Lesson = .init(
        id: "mk.release", role: "marketing", title: "Find the room it belongs in", principle: "A small film cannot shout, so it must whisper in the right rooms. Festivals build a name, a name fills a few good cinemas, and those bring the rest.",
        steps: ["Split 100,000 across the campaign.", "Reach enough people without burning the budget.", "Awareness without reviews is noise."],
        activity: .mix(MixLesson(prompt: "Spend the release budget", controls: [
            .init(id: "festival", title: "Festivals and critics", range: 0...100, start: 10, unit: "k"), .init(id: "social", title: "Trailer online", range: 0...100, start: 80, unit: "k"), .init(id: "screens", title: "Cinema screens", range: 0...100, start: 60, unit: "k"),
        ], preview: .budget, model: { v in
            let name = 100 * (1 - exp(-v[0] / 22)), reach = 100 * (1 - exp(-v[1] / 30)) * (0.55 + 0.45 * name / 100), seats = 100 * (1 - exp(-v[2] / 28))
            return [.init(label: "Total spend", value: v.reduce(0, +), target: 0...100, unit: "k"), .init(label: "Reputation", value: name, target: 65...100, unit: "%"), .init(label: "Awareness", value: reach, target: 55...100, unit: "%"), .init(label: "Seats to sell", value: seats, target: 55...100, unit: "%")]
        }, solution: [32, 38, 28]))
    )
}
