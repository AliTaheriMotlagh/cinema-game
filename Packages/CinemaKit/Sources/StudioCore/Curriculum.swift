import FilmScience
import Foundation
import StageModel
import simd

/// Every lesson in the game.
public enum Curriculum {
    public static let all: [Lesson] = camera + operating + focus + lighting + grip + design + effects + finishing + direction + production + soundLessons + ideas + writing + telling + playing + cutting + archive + around + days

    // MARK: Building blocks

    typealias Change = @Sendable (inout Setup, People) -> Void

    static func setup(
        _ set: String, _ actors: [(String, String, Float, Float, Float)], hour: Double = 23, haze: Double? = nil, cloud: Double = 0.2, wet: Double = 0,
        camera: CameraState = CameraState(whiteBalance: 3400), practicals: [String: PracticalSetting] = [:], look: String = "neutral"
    ) -> Setup {
        let people = actors.map { ActorState(id: $0.0, cast: $0.1, position: SIMD3($0.2, 0, $0.3), facing: $0.4 * .pi / 180) }
        // The green screen is rolled away unless the lesson is about it.
        let struck: Set<String> = set == "stage" && practicals["screen"]?.isOn == false ? ["green screen"] : []
        return Setup(
            state: StageState(set: set, camera: camera, actors: people, practicals: practicals, atmosphere: Atmosphere(hour: hour, cloud: cloud, haze: haze ?? (set == "living" ? 0.1 : 0.25), wetness: wet), struck: struck),
            grade: Grade(look: look)
        )
    }

    static func stage(
        _ id: String, _ role: String, _ title: String, _ principle: String, steps: [String], tools: [Tool], goals: [Goal], start: Setup,
        cues: [SceneCue] = [], falseColour: Bool = false, prepare: @escaping Change, solve: @escaping Change
    ) -> Lesson {
        Lesson(id: id, role: role, title: title, principle: principle, steps: steps, activity: .stage(StageLesson(
            tools: tools, goals: goals, start: start, prepare: prepare, solve: solve, cues: cues, showsFalseColour: falseColour
        )))
    }

    /// Camera on part "a".
    static func frame(_ heads: Double, _ angle: Double, raise: Double = 0, lens: Double? = nil, eyes: SIMD2<Double> = SIMD2(0.5, 0.36), on: String = "a") -> Change {
        { s, people in
            guard let p = people[on] else { return }
            if let lens { s.camera.focalLength = lens }
            Operator.frame(&s.state.camera, on: p, heads: heads, angle: angle, raise: raise, eyes: eyes)
        }
    }

    static func lamp(
        _ id: String, _ name: String, _ fixture: String, _ azimuth: Double, _ elevation: Double, _ distance: Double, _ stops: Double, kelvin: Double? = nil,
        diffusion: Diffusion = .none, grid: Bool = false, beam: Double? = nil, on: String = "a"
    ) -> Change {
        { s, people in
            guard let p = people[on] else { return }
            s.state.lights.removeAll { $0.id == id }
            s.state.lights.append(Gaffer.lamp(
                id, name, fixture, on: p, azimuth: azimuth, elevation: elevation, distance: distance, stops: stops, camera: s.camera, kelvin: kelvin,
                diffusion: diffusion, hasGrid: grid, beam: beam
            ))
        }
    }

    static func all(_ changes: Change...) -> Change { { s, people in for c in changes { c(&s, people) } } }
    static func set(_ change: @escaping @Sendable (inout Setup) -> Void) -> Change { { s, _ in change(&s) } }

    static let office: [(String, String, Float, Float, Float)] = [("a", "walter", 0.55, -1.75, 0)]
    static let officeTwo: [(String, String, Float, Float, Float)] = [("a", "walter", 0.55, -1.75, -6), ("b", "ines", 0.3, 0.35, 173)]
    static let livingTwo: [(String, String, Float, Float, Float)] = [("a", "mara", -0.55, -0.95, 20), ("b", "sam", 0.75, 0.75, -140)]
    static let dark: [String: PracticalSetting] = ["work": .init(isOn: false), "screen": .init(isOn: false)]

    static func camera(_ t: Double = 2.8, wb: Double = 3400, ei: Double = 800, nd: Double = 0, lens: Double = 50, aspect: FrameAspect = .scope, support: CameraSupport = .dolly) -> CameraState {
        CameraState(focalLength: lens, exposure: ExposureSettings(tStop: t, exposureIndex: ei, neutralDensity: nd), whiteBalance: wb, aspect: aspect, support: support)
    }

    static let sharp = Goal("Eyes sharp", .softness("a"), 0...1.4)

    // MARK: Cinematographer

    static let camera: [Lesson] = [
        dpExposure, dpNd, dpShutter, dpSensitivity, dpBalance, dpPerspective, dpShallow, dpDeep,
        dpAnamorphic, dpContrast,
    ]

    private static let dpExposure: Lesson = stage(
        "dp.exposure", "dp", "Middle grey", "A camera does not know what it is looking at. You decide which tone lands in the middle, and everything else falls around it. The T-stop is the size of the hole in the lens: each full stop halves the light.",
        steps: ["The face is four stops too dark. Look at false colour: green is middle grey.", "Open the iris. Lower T-numbers let in more light.", "Stop when the bright cheek turns green."],
        tools: [.iris], goals: [Goal("Lit cheek near middle grey", .faceStops("a"), -0.4...0.6)], start: setup("office", office, camera: camera(11)), falseColour: true,
        prepare: all(set { $0.camera.exposure.tStop = 2.8 }, frame(2.8, 18), lamp("key", "Key", "panel", 38, 30, 1.6, -0.2, kelvin: 3400), set { $0.camera.exposure.tStop = 11 }), solve: set { $0.camera.exposure.tStop = 2.8 }
    )

    private static let dpNd: Lesson = stage(
        "dp.nd", "dp", "Sunglasses for the lens", "Noon in the desert is about a million times brighter than a night office. To keep a wide-open iris and a soft background you must throw light away with neutral density glass.",
        steps: ["The picture is burnt white at T4.", "Add ND filters until the face comes back. Lower the sensitivity if you run out of glass.", "Keep the iris at T4 or wider: that is what separates her from the rocks."],
        tools: [.iris, .filter, .sensitivity], goals: [Goal("Face exposed", .faceStops("a"), -0.7...1.2), Goal("Iris T4 or wider", .tStop, 1.4...4.1), Goal("Filter in place", .neutralDensity, 1...7)],
        start: setup("desert", [("a", "ruth", 0.7, 1.5, 15)], hour: 14, haze: 0.05, camera: camera(4, wb: 5600)), prepare: frame(3, 20, lens: 65),
        solve: set { $0.camera.exposure.neutralDensity = 7; $0.camera.exposure.exposureIndex = 400 }
    )

    private static let dpShutter: Lesson = stage(
        "dp.shutter", "dp", "Lamps that pulse", "Mains lamps brighten and dim a hundred times a second in 50 hertz countries. If each frame catches a different part of the pulse, the picture beats. A shutter angle of 172.8° at 24 frames catches exactly two pulses every time.",
        steps: ["Watch the brightness throb on the wall.", "Turn the shutter angle down slowly.", "Stop where the beating disappears: close to 172.8°."],
        tools: [.shutter], goals: [Goal("Flicker gone", .flicker(mains: 50), 0...0.012), Goal("Natural motion blur", .shutter, 150...200)], start: setup("office", office, camera: camera()),
        prepare: all(set { $0.camera.exposure.shutterAngle = 200 }, frame(4, 24), lamp("key", "Key", "fresnel650", 40, 30, 2, 0.2)), solve: set { $0.camera.exposure.shutterAngle = 172.8 }
    )

    private static let dpSensitivity: Lesson = stage(
        "dp.sensitivity", "dp", "The price of darkness", "Raising sensitivity does not add light. It turns up what little there is, along with the noise. Use the iris first, then as little gain as you need.",
        steps: ["One small lamp, no more on the truck.", "Open the iris as far as the lens allows.", "Raise sensitivity only until the face reads."],
        tools: [.iris, .sensitivity], goals: [Goal("Face one to two stops under", .faceStops("a"), -2...(-0.6)), Goal("Sensitivity 1600 or less", .sensitivity, 100...1600)], start: setup("office", office, camera: camera(5.6), practicals: ["desk": .init(isOn: false)]),
        prepare: all(set { $0.camera.exposure.tStop = 2 }, frame(2.6, -20), lamp("key", "Small lamp", "pocket", -45, 25, 1.8, -2, beam: 30), set { $0.camera.exposure.tStop = 5.6 }),
        solve: set { $0.camera.exposure.tStop = 1.8; $0.camera.exposure.exposureIndex = 1280 }
    )

    private static let dpBalance: Lesson = stage(
        "dp.balance", "dp", "What white means", "Your eye forgives a warm lamp. The camera does not. White balance tells it which light to call white. Set it to match and the lamp looks neutral; set it above and the lamp glows amber.",
        steps: ["The lamps are 3200 K tungsten, and the camera thinks it is daylight.", "Lower the white balance until skin looks like skin."],
        tools: [.whiteBalance], goals: [Goal("Skin neutral", .warmth("a"), -11...11)], start: setup("office", office, haze: 0.1, camera: camera(wb: 6500), practicals: ["street": .init(isOn: false), "desk": .init(isOn: false)]),
        prepare: all(frame(2.8, 15), lamp("key", "Key", "fresnel650", 35, 32, 2, 0.3)), solve: set { $0.camera.whiteBalance = 3200 }
    )

    private static let dpPerspective: Lesson = stage(
        "dp.perspective", "dp", "Distance is the lens", "Focal length crops. Distance changes faces. From half a metre a nose grows and ears vanish; from three metres on a long lens the same face looks calm and the wall behind steps closer.",
        steps: ["You are too close with a wide lens. Look at his nose.", "Walk back beyond two and a half metres.", "Choose a longer lens until he fills the frame again."],
        tools: [.move, .lens, .focus], goals: [Goal("Close-up", .headsInFrame("a"), 1.4...2.6), Goal("Over 2.4 m away", .distance("a"), 2.4...6), sharp], start: setup("living", [("a", "theo", 0.1, 0.4, 10)], hour: 10, camera: camera(4, wb: 5200, nd: 2)),
        prepare: all(lamp("key", "Key", "softbox", 40, 25, 2.2, 0, kelvin: 5600), frame(2, 12, lens: 18)), solve: frame(2, 12, lens: 100)
    )

    private static let dpShallow: Lesson = stage(
        "dp.shallow", "dp", "Choose who matters", "Depth of field is attention. A wide iris, a long lens and a close subject all make the sharp zone thinner. The audience looks where it is sharp.",
        steps: ["Both of them are sharp, so nobody is important.", "Open the iris wide, and add ND glass to pay for the light.", "Keep Mara’s eyes sharp while Sam melts away behind her."],
        tools: [.iris, .filter, .move, .lens, .focus], goals: [Goal("Mara sharp", .softness("a"), 0...1.4), Goal("Sam soft", .softness("b"), 3...400), Goal("Both in frame", .inFrame("b"), 1...1), Goal("Exposure holds", .faceStops("a"), -1...1)],
        start: setup("living", [("a", "mara", 0.5, 1.1, 0), ("b", "sam", -0.15, -1.3, 10)], hour: 10, camera: camera(8, wb: 5400)),
        prepare: all(lamp("key", "Key", "softbox", 45, 25, 2, 0.4, kelvin: 5600), frame(4.4, 6, lens: 35, eyes: SIMD2(0.7, 0.36))),
        solve: all(set { $0.camera.exposure.tStop = 1.8; $0.camera.exposure.neutralDensity = 6 }, frame(3.9, 6, lens: 50, eyes: SIMD2(0.72, 0.36)))
    )

    private static let dpDeep: Lesson = stage(
        "dp.deep", "dp", "Everything at once", "Deep focus lets two things happen in one frame and trusts the audience to find them. Wide lens, small iris, and focus set between the two: at the hyperfocal distance everything to the horizon holds.",
        steps: ["Close the iris to T11 or so, and take out the ND.", "Use a wide lens.", "Pull focus between them until both are sharp."],
        tools: [.lens, .iris, .filter, .focus], goals: [Goal("Front sharp", .softness("a"), 0...1), Goal("Back sharp", .softness("b"), 0...1), Goal("Both in frame", .inFrame("b"), 1...1)],
        start: setup("living", [("a", "mara", 0.7, 1.4, -10), ("b", "sam", -0.6, -1.3, 20)], hour: 10, camera: camera(2.8, wb: 5400, nd: 3)),
        prepare: all(lamp("key", "Key", "book", 30, 25, 2.4, 0.4, kelvin: 5600), frame(4.4, 0, lens: 35, eyes: SIMD2(0.7, 0.36))),
        solve: { s, _ in
            s.camera.exposure.tStop = 11
            s.camera.exposure.neutralDensity = 0
            s.camera.focalLength = 21
            s.camera.focusDistance = 1.9
        }
    )

    private static let dpAnamorphic: Lesson = stage(
        "dp.anamorphic", "dp", "Two faces, one wide frame", "Anamorphic glass squeezes a wide view onto the sensor. The bokeh turns oval, lamps draw blue lines, and there is room for two people and the silence between them.",
        steps: ["Fit the anamorphic set.", "Choose the 2.39 frame.", "Hold both people, sharp, at least waist high."],
        tools: [.move, .lens, .focus, .family, .aspect], goals: [Goal("Anamorphic lens", .lensFamily(.anamorphic), 1...1), Goal("Scope frame", .aspect, 2.3...2.5), Goal("Harlan in frame", .inFrame("a"), 1...1), Goal("Vera in frame", .inFrame("b"), 1...1), Goal("Not too wide", .headsInFrame("a"), 3...9)],
        start: setup("office", [("a", "walter", -0.75, -0.2, 90), ("b", "ines", 0.75, -0.2, -90)], haze: 0.45, camera: camera(2.8, aspect: .television)),
        prepare: all(lamp("key", "Key", "panel", 30, 30, 1.6, 0.2, kelvin: 3200), lamp("keyb", "Key B", "panel", -30, 30, 1.6, 0.2, kelvin: 3200, on: "b"), frame(4, -40, lens: 50)),
        solve: { s, people in
            s.camera.family = .anamorphic
            s.camera.aspect = .scope
            s.camera.focalLength = 50
            s.camera = AutoCrew.camera(.insert, base: s.camera, people: people, manifest: nil)
        }
    )

    private static let dpContrast: Lesson = stage(
        "dp.contrast", "dp", "How much to hide", "Contrast ratio compares the bright side of a face with the dark side. Two to one is a comedy. Eight to one is a secret.",
        steps: ["The fill light tells us everything.", "Turn the fill down, or off.", "Aim for eight to one or more, with the lit cheek still well exposed."],
        tools: [.lights], goals: [Goal("8:1 or more", .contrast("a"), 8...64), Goal("Lit side holds", .faceStops("a"), -1...0.8)], start: setup("office", office, camera: camera(2.8), practicals: ["desk": .init(isOn: false)]),
        prepare: all(frame(2.4, 24), lamp("key", "Key", "panel", 62, 28, 1.6, 0, kelvin: 3400, grid: true), lamp("fill", "Fill", "book", -35, 10, 2.4, -0.6, kelvin: 3400)), solve: set { $0.state.updateLight("fill") { $0.isOn = false } }
    )

    // MARK: Camera operator

    static let operating: [Lesson] = [
        opCloseup, opLeadroom, opLow, opHigh, opDutch, opOver, opLine, opThirty,
        opSpace, opSymmetry, opPan, opZolly,
    ]

    private static let opCloseup: Lesson = stage(
        "op.closeup", "operator", "The close-up", "A close-up says: this matters. Fill the frame with the face, cut a sliver off the hair, and keep the eyes on the upper third.",
        steps: ["Move in until the face fills the frame.", "Put the eyes about a third of the way down.", "Set focus on the eyes, never the nose."],
        tools: [.move, .lens, .focus], goals: [Goal("Close-up", .headsInFrame("a"), 1.25...2.3), Goal("Eyes on the upper third", .eyeY("a"), 0.27...0.45), sharp], start: setup("office", office, camera: camera()),
        prepare: all(lamp("key", "Key", "panel", 40, 30, 1.6, 0.2, kelvin: 3400), frame(7, 25, lens: 35)), solve: frame(1.8, 20, lens: 75, eyes: SIMD2(0.5, 0.36))
    )

    private static let opLeadroom: Lesson = stage(
        "op.leadroom", "operator", "Room to look", "People need space in the direction they look. Give it and the frame breathes. Take it away and the audience feels trapped before the character does.",
        steps: ["She looks across the frame and into its edge.", "Pan so the empty space lies in front of her eyes.", "Put her on a vertical third."],
        tools: [.move, .lens, .focus], goals: [Goal("Looking room", .leadRoom("a"), 0.85...1), Goal("Near a vertical third", .thirds("a"), 0.6...1), Goal("Medium or closer", .headsInFrame("a"), 1.5...5)],
        start: setup("living", [("a", "mara", -0.2, -0.3, 65)], hour: 10, camera: camera(4, wb: 5400, nd: 2)),
        prepare: all(lamp("key", "Key", "softbox", 30, 20, 2.2, 0.2, kelvin: 5600), frame(3.4, -62, lens: 50, eyes: SIMD2(0.8, 0.36))), solve: frame(3.4, -62, lens: 50, eyes: SIMD2(0.35, 0.36))
    )

    private static let opLow: Lesson = stage(
        "op.low", "operator", "Below the eyes", "Look up at someone and they gain weight. Put the camera under the eye line and tilt up: ceilings appear, shoulders widen, and the character takes the room.",
        steps: ["Lower the camera well below his eyes.", "Tilt up to hold him.", "Keep him in a medium shot."],
        tools: [.move, .height, .lens, .focus], goals: [Goal("Camera below the eyes", .heightAboveEyes("a"), -1.4...(-0.45)), Goal("Tilting up", .tilt, 8...40), Goal("Medium shot", .headsInFrame("a"), 2.6...6)],
        start: setup("office", [("a", "julian", 0.1, -0.2, 0)], camera: camera()), prepare: all(lamp("key", "Key", "fresnel650", -45, 35, 2, 0.3), frame(3.6, 10)), solve: frame(3.8, 10, raise: -0.75, lens: 35, eyes: SIMD2(0.5, 0.33))
    )

    private static let opHigh: Lesson = stage(
        "op.high", "operator", "Above the eyes", "From above, a person is a small thing on a large floor. Use it when the world is winning.",
        steps: ["Raise the camera well above her eyes.", "Tilt down.", "Leave space around her: a wide or cowboy shot."],
        tools: [.move, .height, .lens, .focus], goals: [Goal("Camera above the eyes", .heightAboveEyes("a"), 0.6...2.5), Goal("Tilting down", .tilt, -50...(-12)), Goal("Loose frame", .headsInFrame("a"), 5...14)],
        start: setup("living", [("a", "ruth", 0.1, 0.1, 0)], hour: 10, camera: camera(4, wb: 5400, nd: 2)), prepare: all(lamp("key", "Key", "softbox", 55, 10, 2.8, 0.2, kelvin: 5600), frame(4, 10)), solve: frame(8, 10, raise: 1.35, lens: 35, eyes: SIMD2(0.5, 0.36))
    )

    private static let opDutch: Lesson = stage(
        "op.dutch", "operator", "A crooked floor", "Tilt the horizon and the audience feels the ground go before anything happens. Use it once in a film, not once in a scene.",
        steps: ["Roll the camera between eight and twenty degrees.", "Keep the face in the frame."],
        tools: [.roll, .move, .lens], goals: [Goal("Dutch angle", .roll, 8...20), Goal("Face in frame", .inFrame("a"), 1...1), Goal("Close enough", .headsInFrame("a"), 1.5...5)],
        start: setup("alley", [("a", "theo", -0.6, -2.0, 20)], haze: 0.45, wet: 0.9, camera: camera(2)), prepare: all(lamp("key", "Key", "tube", -50, 20, 1.6, 0.2, kelvin: 3000), frame(3, 15)), solve: set { $0.camera.roll = 0.22 }
    )

    private static let opOver: Lesson = stage(
        "op.over", "operator", "Over the shoulder", "A dirty single: the back of one head, the face of the other. It ties two people together in space. Stay close behind the near shoulder and let it take a soft third of the frame.",
        steps: ["Stand behind Vera, less than a metre and a half from her.", "Look past her at Harlan.", "Harlan sharp, Vera a soft shape."],
        tools: [.move, .height, .lens, .iris, .focus], goals: [Goal("Close behind Vera", .distance("b"), 0.45...1.5), Goal("Harlan in medium close-up", .headsInFrame("a"), 2...5), sharp, Goal("Vera soft", .softness("b"), 4...400), Goal("Eyes in the upper half", .eyeY("a"), 0.2...0.5)],
        start: setup("office", officeTwo, camera: camera(2.8)), prepare: all(lamp("key", "Key", "panel", 45, 30, 1.6, 0.2, kelvin: 3400), frame(9, 40, lens: 28)),
        solve: { s, people in s.camera = AutoCrew.camera(.overA, base: s.camera, people: people, manifest: nil) }
    )

    private static let opLine: Lesson = stage(
        "op.line", "operator", "The line", "Draw a line between two people and stay on one side of it. Cross it and in the next cut they both look the same way, as if one of them had left.",
        steps: ["The last shot was Harlan, from the window side. Now shoot Vera.", "Stay on the same side of the line.", "Match the size: a close-up for a close-up."],
        tools: [.move, .lens, .focus], goals: [Goal("Same side of the line", .sameSide("a", "b", SIMD2(2.2, -0.2)), 1...1), Goal("Vera’s close-up", .headsInFrame("b"), 1.3...3), Goal("Eyes sharp", .softness("b"), 0...1.4), Goal("Face to camera", .angleFrom(SIMD2(0.55, -1.75), "b"), 8...55)],
        start: setup("office", officeTwo, camera: camera(2.8, lens: 75)), prepare: all(lamp("key", "Key", "panel", 40, 30, 1.6, 0.2, kelvin: 3400, on: "b"), frame(5, 60, lens: 50, on: "b")),
        solve: all { s, people in
            frame(2.1, 28, lens: 75, on: "b")(&s, people)
            if Metric.sameSide("a", "b", SIMD2(2.2, -0.2)).value(StageReading(state: s.state, people: people)) == 0 { frame(2.1, -28, lens: 75, on: "b")(&s, people) }
        }
    )

    private static let opThirty: Lesson = stage(
        "op.thirty", "operator", "The thirty-degree rule", "Cut between two shots that are nearly the same and the actor seems to jump. Move the camera at least thirty degrees round, and change the size.",
        steps: ["Shot one was a frontal medium shot. Make shot two.", "Go round him at least thirty degrees.", "Go clearly closer."],
        tools: [.move, .lens, .focus], goals: [Goal("30° or more", .angleFrom(SIMD2(0.55, 1.6), "a"), 30...100), Goal("Clearly tighter", .headsInFrame("a"), 1.2...3), sharp], start: setup("office", office, camera: camera()),
        prepare: all(lamp("key", "Key", "panel", 40, 30, 1.6, 0.2, kelvin: 3400), frame(4.4, 0)), solve: frame(2.1, 42, lens: 65)
    )

    private static let opSpace: Lesson = stage(
        "op.space", "operator", "Small in the world", "An extreme wide shot is about the place. Make the person tiny and put them off centre, and emptiness becomes a character.",
        steps: ["Go far back, or use the widest lens.", "Place her near one edge.", "Keep the horizon off the middle."],
        tools: [.move, .height, .lens, .aspect], goals: [Goal("Extreme wide", .headsInFrame("a"), 13...60), Goal("Off centre", .thirds("a"), 0.5...1), Goal("In frame", .inFrame("a"), 1...1)],
        start: setup("desert", [("a", "ruth", 0.7, 1.5, 0)], hour: 17.5, camera: camera(5.6, wb: 5600, nd: 4, support: .drone)), prepare: frame(6, 10, lens: 35), solve: frame(22, 25, raise: 1.2, lens: 25, eyes: SIMD2(0.31, 0.62))
    )

    private static let opSymmetry: Lesson = stage(
        "op.symmetry", "operator", "Dead centre", "Break the rule of thirds on purpose. A centred face, a level camera and matched walls feel like fate, or like a joke. Both need precision.",
        steps: ["Face him squarely, camera at eye height.", "Put his eyes on the centre line, within two percent.", "Level horizon, level tilt."],
        tools: [.move, .height, .lens, .roll], goals: [Goal("On the centre line", .eyeX("a"), 0.475...0.525), Goal("Square to the face", .angleFrom(SIMD2(0.55, 4), "a"), 0...8), Goal("Level tilt", .tilt, -5...5), Goal("Room to see the set", .headsInFrame("a"), 4...12)],
        start: setup("office", office, camera: camera()), prepare: all(lamp("key", "Key", "panel", 30, 30, 1.6, 0.2, kelvin: 3400), frame(3, 30)), solve: frame(6, 0, raise: 0, lens: 35, eyes: SIMD2(0.5, 0.45))
    )

    /// Harlan starts at the dark end of the alley, lost in the smoke. Nobody can follow an actor they cannot see.
    static func lightTheWalk(_ state: inout StageState, _ people: People) {
        guard let harlan = people["a"] else { return }
        state.atmosphere.haze = 0.12
        state.lights += [
            Gaffer.lamp("walk.key", "Walk key", "panel", on: harlan, azimuth: -38, elevation: 34, distance: 2.4, stops: -0.7, camera: state.camera, kelvin: 3400),
            Gaffer.lamp("walk.back", "Walk back", "fresnel650", on: harlan, azimuth: 152, elevation: 48, distance: 2.4, stops: 0.5, camera: state.camera, beam: 40),
        ]
        // Low from the side, half way: dark trousers and black shoes need an edge.
        let halfWay = harlan.feet + SIMD3(-0.5, 0.35, 2.4)
        var low = FilmLight(id: "walk.low", name: "Walk low", fixture: "fresnel650", position: SIMD3(2.3, 0.9, halfWay.z - 0.5), target: halfWay, kelvin: 3400, beam: 55)
        low.dimmer = min(1, Gaffer.lux(stops: 1.4, camera: state.camera) / max(low.illuminance(at: Double(simd_distance(low.position, halfWay))), 1e-3))
        state.lights.append(low)
    }

    private static let opPan: Lesson = .init(
        id: "op.pan", role: "operator", title: "Lead the walk", principle: "Follow a walking actor by looking where they are going. Keep space in front of them, start the pan as they start, and land with them.",
        steps: ["Harlan walks out of the dark into the lamp.", "Drag to pan. Hold him inside the bracket.", "Do not chase: anticipate."],
        activity: .follow(FollowLesson(scene: "reel2", prompt: "Hold Harlan in the bracket", control: .pan("a", x: 0.42), dress: lightTheWalk, camera: { c, people in
            var c = c
            c.position = SIMD3(1.0, 1.5, 1.2)
            c.focalLength = 50
            if let a = people["a"] { Operator.compose(&c, on: a.eyes, at: SIMD2(0.42, 0.36)); c.focusDistance = Operator.focusDistance(c, to: a.eyes) }
            return c
        }))
    )

    private static let opZolly: Lesson = .init(
        id: "op.zolly", role: "operator", title: "The dolly zoom", principle: "Zoom out while you push in, and the face stays still while the world stretches behind it. Two people make this shot: one on the zoom, one on the dolly. You are the dolly.",
        steps: ["The zoom widens by itself.", "Slide the dolly forward so his head keeps its size.", "Slow at first, faster at the end."],
        activity: .follow(FollowLesson(scene: "reel1", prompt: "Keep his head the same size", control: .dolly("a"), camera: { c, people in
            var c = c
            c.focalLength = 85
            if let a = people["a"] { Operator.frame(&c, on: a, heads: 3, angle: 24) }
            return c
        }))
    )

    // MARK: Focus and loading

    static let focus: [Lesson] = [
        fpMeasure, fpRack, fpWalk, acSlate, acClap, ditBackup, ditClip,
    ]

    private static let fpMeasure: Lesson = stage(
        "fp.measure", "focus", "Eyes, not noses", "At T1.4 on a 75, sharpness is thinner than a hand. Measure to the near eye. If the nose is sharp and the eye is not, the take is dead.",
        steps: ["Turn the focus ring slowly through the face.", "Watch the red peaking climb from nose to eye to ear.", "Stop on the eye."],
        tools: [.focus], goals: [Goal("Eyes critically sharp", .softness("a"), 0...0.8)], start: setup("office", office, camera: camera(1.4, lens: 75)),
        prepare: all(lamp("key", "Key", "panel", 40, 30, 1.6, 0.2, kelvin: 3400), frame(2.2, 15, lens: 75), set { $0.camera.focusDistance *= 0.7 }), solve: frame(2.2, 15, lens: 75)
    )

    private static let fpRack: Lesson = .init(
        id: "fp.rack", role: "focus", title: "Rack with the line", principle: "A rack focus is a cut without cutting. Land on the listener a moment before the audience wants to see them, and it feels like their own idea.",
        steps: ["Watch who speaks.", "Turn the ring to bring the speaker sharp as each line starts.", "Know your two marks and travel between them."],
        activity: .follow(FollowLesson(scene: "reel1", prompt: "Hold whoever is speaking", control: .focus([]), camera: { c, people in
            var c = c
            c.focalLength = 50
            c.exposure.tStop = 2
            if let a = people["a"], let b = people["b"] {
                let away = simd_normalize(SIMD3(b.eyes.x - a.eyes.x, 0, b.eyes.z - a.eyes.z))
                c.position = b.eyes + away * 1.5 + SIMD3(-0.75, 0.06, 0)
                Operator.compose(&c, on: (a.eyes + b.eyes) / 2, at: SIMD2(0.5, 0.38))
                c.focusDistance = Operator.focusDistance(c, to: b.eyes)
            }
            return c
        }))
    )

    private static let fpWalk: Lesson = .init(
        id: "fp.walk", role: "focus", title: "Hold the walk", principle: "An actor walking towards the camera crosses the whole focus scale in a few seconds. The closer they come, the faster you must turn.",
        steps: ["Harlan walks towards you.", "Keep his eyes sharp all the way.", "Turn faster as he gets near."],
        activity: .follow(FollowLesson(scene: "reel2", prompt: "Keep Harlan sharp", control: .focus([.init(time: 0, actor: "a")]), dress: lightTheWalk, camera: { c, people in
            var c = c
            c.position = SIMD3(-0.4, 1.55, 1.4)
            c.focalLength = 75
            c.exposure.tStop = 2
            if let a = people["a"] { Operator.compose(&c, on: a.eyes, at: SIMD2(0.5, 0.36)); c.focusDistance = Operator.focusDistance(c, to: a.eyes) }
            return c
        }))
    )

    private static let acSlate: Lesson = .init(
        id: "ac.slate", role: "clapper", title: "Roll call", principle: "Before every take the crew speaks in a fixed order. Each call proves that a machine is running. Skip one and you may have a beautiful silent film you did not plan.",
        steps: ["Put the calls in order, first to last.", "Sound rolls before camera: sound is cheap.", "Nothing moves until the set is quiet."],
        activity: .board(BoardLesson(prompt: "Order the calls", unit: "", cards: [
            .init(id: "quiet", title: "“Quiet, please.”", detail: "1st AD", size: 1, tint: 0), .init(id: "sound", title: "“Roll sound.” “Speed.”", detail: "Sound mixer", size: 1, tint: 1),
            .init(id: "camera", title: "“Roll camera.” “Rolling.”", detail: "Operator", size: 1, tint: 2), .init(id: "mark", title: "“Scene 1, take 3. Mark.”", detail: "You", size: 1, tint: 3),
            .init(id: "clap", title: "Clap the sticks", detail: "You", size: 1, tint: 3), .init(id: "action", title: "“Action.”", detail: "Director", size: 1, tint: 4),
        ].shuffledForPlay(), slots: [.init(id: "order", title: "The take", capacity: 6)], demands: [
            .init(text: "Quiet comes first", rule: .before("quiet", "sound")), .init(text: "Sound before camera", rule: .before("sound", "camera")),
            .init(text: "Announce, then clap", rule: .order(["camera", "mark", "clap"])), .init(text: "Clap before action", rule: .before("clap", "action")), .init(text: "Nothing missing", rule: .placeAll),
        ], solution: ["order": ["quiet", "sound", "camera", "mark", "clap", "action"]]))
    )

    private static let acClap: Lesson = .init(
        id: "ac.clap", role: "clapper", title: "One clean clap", principle: "Picture and sound are recorded on different machines. The clap is the one frame where both agree. It must be sharp, in shot, and on the count.",
        steps: ["Listen to the count: three, two, one.", "Clap exactly on each mark.", "A soft or late clap costs the editor an hour."],
        activity: .cue(CueLesson(scene: "reel1", prompt: "Clap on the fourth beat", button: "Clap", moments: .fixed([4, 8, 12]), tolerance: 0.22, sound: "clap"))
    )

    private static let ditBackup: Lesson = .init(
        id: "dit.backup", role: "dit", title: "Three, two, one", principle: "Three copies, on two kinds of storage, with one somewhere else. A card is not empty until all three have been checked.",
        steps: ["Place each copy where it belongs.", "Never put two copies in one bag.", "Format the card only when the check is done."],
        activity: .board(BoardLesson(prompt: "Make the day’s footage safe", unit: "", cards: [
            .init(id: "raid", title: "Copy 1: set drive", detail: "Fast disks", size: 1, tint: 1), .init(id: "shuttle", title: "Copy 2: shuttle drive", detail: "Goes home with production", size: 1, tint: 2),
            .init(id: "tape", title: "Copy 3: tape", detail: "Different technology", size: 1, tint: 3), .init(id: "verify", title: "Compare checksums", detail: "Bit for bit", size: 1, tint: 4), .init(id: "format", title: "Format the card", detail: "No way back", size: 1, tint: 5),
        ].shuffledForPlay(), slots: [.init(id: "set", title: "On set", capacity: 2), .init(id: "away", title: "Off site", capacity: 2), .init(id: "last", title: "Then, in order", capacity: 2)], demands: [
            .init(text: "Set drive stays on set", rule: .inSlot("raid", ["set"])), .init(text: "A second kind of storage", rule: .apart("tape", "raid")), .init(text: "One copy leaves the building", rule: .inSlot("shuttle", ["away"])),
            .init(text: "Check before you format", rule: .order(["verify", "format"])), .init(text: "Everything placed", rule: .placeAll), .init(text: "No overloaded column", rule: .capacity),
        ], solution: ["set": ["raid"], "away": ["shuttle", "tape"], "last": ["verify", "format"]]))
    )

    private static let ditClip: Lesson = stage(
        "dit.clip", "dit", "Protect the highlights", "Shadows can be lifted later. A clipped window is gone for ever. Read the waveform, and tell the cinematographer before the take, not after.",
        steps: ["Turn on false colour: red is lost.", "Close the iris or add ND until the red is almost gone.", "Do not bury the face to save a lamp."],
        tools: [.iris, .filter], goals: [Goal("Under 6% clipped", .clipped, 0...6), Goal("Face still readable", .faceStops("a"), -3...0.9)], start: setup("living", [("a", "mara", -0.9, -0.2, 95)], hour: 10, haze: 0.1, cloud: 0.95, camera: camera(2.8, wb: 5400)), falseColour: true,
        prepare: all(set { $0.camera.exposure.tStop = 11 }, frame(4.5, 25, lens: 35, eyes: SIMD2(0.62, 0.36)), lamp("key", "Key", "softbox", 50, 25, 2, -0.7, kelvin: 5600), set { $0.camera.exposure.tStop = 2.8 }), solve: set { $0.camera.exposure.tStop = 11 }
    )
}

extension Array {
    /// A fixed shuffle: cards never start solved, and tests see the same order as players.
    func shuffledForPlay() -> [Element] {
        guard count > 2 else { return reversed() }
        return stride(from: 1, to: count, by: 2).map { self[$0] } + stride(from: 0, to: count, by: 2).map { self[$0] }
    }
}
