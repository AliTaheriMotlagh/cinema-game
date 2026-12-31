import FilmScience
import Foundation
import StageModel
import simd

/// Lessons about whose story it is and how it is told, from the first look through the lens to the last night in the cutting room.
extension Curriculum {
    // MARK: Pictures for questions

    /// A camera at a fixed place, for sets where nobody stands.
    static func stand(_ x: Float, _ y: Float, _ z: Float, at target: SIMD3<Float>, lens: Double) -> Change {
        set { s in
            s.camera.focalLength = lens
            s.camera.position = SIMD3(x, y, z)
            s.camera.aim(at: target)
            s.camera.focusDistance = Double(simd_distance(target, s.camera.position))
        }
    }

    /// A lamp at a fixed place that gives its target so many stops above middle grey.
    static func shine(_ id: String, _ fixture: String, _ x: Float, _ y: Float, _ z: Float, at target: SIMD3<Float>, _ stops: Double, kelvin: Double? = nil, beam: Double? = nil) -> Change {
        set { s in
            var light = FilmLight(id: id, name: id.capitalized, fixture: fixture, position: SIMD3(x, y, z), target: target, kelvin: kelvin, beam: beam)
            light.dimmer = min(1, Gaffer.lux(stops: stops, camera: s.camera) / max(light.illuminance(at: Double(simd_distance(light.position, target))), 1e-3))
            s.state.lights.append(light)
        }
    }

    static func emptied(_ setup: Setup, _ items: String...) -> Setup {
        var s = setup
        s.state.struck.formUnion(items)
        return s
    }

    // MARK: Telling with the camera

    static let telling: [Lesson] = [
        diEyes, diUnseen, diGenre, diRhyme, diPlan, diBrief, diLamp, opWhy,
        opMoment,
    ]

    private static let diEyes: Lesson = stage(
        "di.eyes", "director", "Whose eyes are these?", "Every shot belongs to somebody. Stand where Hildy stands, at the height of her eyes and close to the line along which she looks, and the audience is on her side before she has said a word. Move the camera one step away, and she is alone again.",
        steps: ["This camera belongs to nobody.", "Bring it to Hildy’s side, at the height of her eyes.", "Leave her out of the picture. Walter now looks almost at us."],
        tools: [.move, .height, .lens, .focus], goals: [Goal("Close to her line of sight", .offEyeline("a", "b"), 0...12), Goal("At Hildy’s eye height", .heightAboveEyes("b"), -0.12...0.12), Goal("Hildy out of the picture", .offScreen("b"), 1...1), Goal("Walter, medium shot", .headsInFrame("a"), 1.8...5.5), Goal("Walter sharp", .softness("a"), 0...1.4)],
        start: setup("office", officeTwo, haze: 0.35, camera: camera(2.8, lens: 35)), prepare: all(lamp("key", "Key", "panel", 45, 30, 1.6, 0.2, kelvin: 3400), frame(6.6, 62, raise: 0.5, lens: 18, eyes: SIMD2(0.8, 0.36))),
        solve: { s, people in
            guard let a = people["a"], let b = people["b"] else { return }
            let look = simd_normalize(SIMD3(a.eyes.x - b.eyes.x, 0, a.eyes.z - b.eyes.z)), side = SIMD3<Float>(-look.z, 0, look.x)
            s.camera.focalLength = 35
            s.camera.position = b.eyes + side * 0.3 + look * 0.12
            Operator.compose(&s.state.camera, on: a.eyes, at: SIMD2(0.46, 0.36))
            s.camera.focusDistance = Operator.focusDistance(s.camera, to: a.eyes)
        }
    )

    private static let diUnseen: Lesson = stage(
        "di.unseen", "director", "Outside the frame", "The frame shows, and it also hides. What we cannot see, we build ourselves, out of our own fears. Point the camera at the one who sees it, leave the empty space on that side, and let us wait.",
        steps: ["As long as we see both men, there is no question.", "Go closer to Theo until the other one is gone.", "Keep the empty space where he is looking."],
        tools: [.move, .lens, .focus], goals: [Goal("The other man unseen", .offScreen("b"), 1...1), Goal("Empty space where he looks", .leadRoom("a"), 0.85...1), Goal("Medium close-up", .headsInFrame("a"), 1.5...3.6), sharp],
        start: setup("alley", [("a", "theo", -0.7, -1.9, 65), ("b", "julian", 1.15, -1.05, -115)], haze: 0.4, wet: 0.9, camera: camera(2, lens: 35)),
        prepare: all(lamp("key", "Key", "tube", 30, 40, 1.6, 0.1, kelvin: 3000), lamp("back", "Back|a lamp", "fresnel650", 160, 45, 2.4, 0.2, beam: 30), frame(9, -58, lens: 28, eyes: SIMD2(0.35, 0.36))), solve: frame(2.5, -60, lens: 65, eyes: SIMD2(0.32, 0.36))
    )

    private static let genres: [SpotLesson.Still] = {
        let walter: [(String, String, Float, Float, Float)] = [("a", "walter", -0.3, 0.7, 0)]
        return [
            .init(setup("office", walter, haze: 0.05, camera: camera(4, wb: 4300, lens: 32, aspect: .academy), look: "meadow"), .neutral, frame: all(frame(7.5, 0, lens: 32, eyes: SIMD2(0.5, 0.42)), lamp("key", "Key", "book", 12, 22, 2.4, 0, kelvin: 4300), lamp("fill", "Fill", "book", -35, 15, 2.6, -0.8, kelvin: 4300), shine("walls", "book", -0.4, 2.5, 2.2, at: SIMD3(0, 1.5, -2.5), -0.4, kelvin: 4300))),
            .init(setup("office", walter, haze: 0.4, camera: camera(1.6, wb: 3800, lens: 85, aspect: .academy), look: "ember"), .tender, frame: all(frame(2.3, 28, lens: 85, eyes: SIMD2(0.42, 0.38)), lamp("key", "Key", "softbox", 50, 22, 1.8, 0, kelvin: 3000), lamp("rim", "Rim", "fresnel650", 150, 40, 2.2, 0.9, kelvin: 2900, beam: 30))),
            .init(setup("office", walter, haze: 0.55, camera: camera(2.8, wb: 3600, lens: 25, aspect: .academy), look: "harbour"), .suspicious, frame: all(frame(4.6, -24, raise: -0.6, lens: 25, eyes: SIMD2(0.62, 0.34)), lamp("key", "Key", "fresnel650", 96, 18, 2, 0.2, beam: 22), lamp("back", "Back|a lamp", "fresnel650", 170, 50, 2.4, 0.4, kelvin: 5600, beam: 34))),
        ]
    }()

    private static let diGenre: Lesson = .init(
        id: "di.genre", role: "director", title: "A promise in one picture", principle: "Genre is a promise about how we will feel. It is made in the first minute, by the light, the lens and how near we stand, long before the plot. Keep it, or break it on purpose. Only never forget that you made it.",
        steps: ["The same man, in the same room, doing nothing.", "Look at the light and the distance.", "Name the film each picture promises."], activity: .spot(SpotLesson(rounds: [
            .init(question: "In which picture are we waiting for a laugh?", pictures: genres, options: [
                .init(title: "One", detail: "", isRight: true, why: "Bright, square and a little too neat, with a small man in the middle. Something is going to fall over."), .init(title: "Two", detail: "", isRight: false, why: "Too near and too soft. Here we would feel for him, not laugh."), .init(title: "Three", detail: "", isRight: false, why: "Nobody laughs at a man without half his face.")
            ]),
            .init(question: "In which one will somebody be hurt?", pictures: genres, options: [
                .init(title: "One", detail: "", isRight: false, why: "Everything is lit, so nothing can hide."), .init(title: "Two", detail: "", isRight: false, why: "Hurt perhaps, but by a letter."), .init(title: "Three", detail: "", isRight: true, why: "Low, hard and hazy, with half of it kept from us. The picture is already afraid.")
            ]),
            .init(question: "Your film began like the second picture. In minute forty you want blood. How?", pictures: [], options: [
                .init(title: "Change the light at once, so that everybody understands", detail: "", isRight: false, why: "Now it is another film, and the audience looks for the first one."), .init(title: "Keep the soft light, and let it happen in there", detail: "", isRight: true, why: "The promise is broken on purpose, inside its own picture. That is why it hurts."), .init(title: "Never. A love story has no blood.", detail: "", isRight: false, why: "Then the genre is directing, and you are assisting.")
            ]),
        ]))
    )

    /// The room of the captain in “D.O.A.”, seen from behind his table.
    private static func station(_ who: [(String, String, Float, Float, Float)]) -> Setup {
        setup("interview", who, hour: 23, haze: 0.35, camera: camera(2.8, wb: 3600, lens: 28, aspect: .academy), look: "nitrate")
    }
    private static let beforeTheTable: Change = all(shine("key", "panel", -1.3, 2.2, -0.9, at: SIMD3(0.15, 1.55, 0.75), 0, kelvin: 3400), stand(0.35, 1.45, -1.9, at: SIMD3(0.1, 1.2, 1), lens: 28))

    /// The place beside the engine in “The General”, as our courtyard plays it.
    private static func beside(_ who: [(String, String, Float, Float, Float)]) -> Setup {
        setup("yard", who, hour: 13, haze: 0.1, camera: camera(5.6, wb: 5600, ei: 400, nd: 4, lens: 35, aspect: .academy), look: "nitrate")
    }
    private static let besideTheEngine: Change = stand(-1.5, 1.45, 2.2, at: SIMD3(1.2, 1.15, -1.6), lens: 35)

    private static let diRhyme: Lesson = .init(
        id: "di.rhyme", role: "director", title: "First and last", principle: "The first picture asks something, and the last one answers it. When both share a place or a frame, we see at one glance how far we have come. Often it is enough to show the same picture with one thing missing.",
        steps: ["Look at the first picture.", "Choose the last one that answers it."], activity: .spot(SpotLesson(rounds: [
            .init(question: "“D.O.A.”: a man tells the captain that he has been murdered. What is the last picture?", first: .init(station([("a", "julian", 0.15, 0.75, 180)]), .sad, frame: beforeTheTable), caption: "First picture", pictures: [
                .init(station([("a", "julian", 0.15, 0.75, 180)]), .sad, frame: all(lamp("key", "Key", "panel", 40, 30, 1.6, 0.1, kelvin: 3400), frame(1.9, 14, lens: 65))),
                .init(station([]), frame: beforeTheTable),
                .init(station([("a", "otis", -0.55, 0.55, 150)]), .suspicious, frame: all(lamp("key", "Key", "panel", 45, 30, 1.6, 0, kelvin: 3400), frame(3.4, -20, lens: 40))),
            ], options: [
                .init(title: "His face, very near", detail: "", isRight: false, why: "Strong, but we have looked at that face for the whole film. It answers nothing new."), .init(title: "The same table, and nobody before it", detail: "", isRight: true, why: "The same frame. He has told his story to the end, and the captain has three words written under it: dead on arrival. We do the rest."), .init(title: "The captain, alone", detail: "", isRight: false, why: "Now it is his story. It never was.")
            ]),
            .init(question: "“The General”: Annabelle has left him alone beside his engine. And at the end?", first: .init(beside([("a", "navid", 1.15, -1.55, -30)]), .sad, frame: besideTheEngine), caption: "First picture", pictures: [
                .init(beside([("a", "navid", 1.0, -1.5, 50), ("b", "ruth", 1.55, -1.45, -65)]), .tender, frame: besideTheEngine),
                .init(beside([("a", "navid", 1.15, -1.55, -30)]), .amused, frame: frame(1.9, 12, lens: 65)),
                .init(beside([]), frame: besideTheEngine),
            ], options: [
                .init(title: "The same place, and now she is beside him", detail: "", isRight: true, why: "One frame, and one person more. In the film he kisses her there, and greets the soldiers who go past with his free hand."), .init(title: "He smiles, very near", detail: "", isRight: false, why: "Buster Keaton is famous for not doing that. And we would not know why he is happy."), .init(title: "The place, empty", detail: "", isRight: false, why: "Then the war has won. This film knows a better ending.")
            ]),
            .init(question: "In the edit you find a better ending. What do you look at next?", pictures: [], options: [
                .init(title: "The credits", detail: "", isRight: false, why: "Nobody leaves early because of those."), .init(title: "The first picture", detail: "", isRight: true, why: "They are a pair. A new answer wants its question asked again."), .init(title: "Nothing. The ending works.", detail: "", isRight: false, why: "It answers a question that your film does not ask any more.")
            ]),
        ]))
    )

    private static let diPlan: Lesson = .init(
        id: "di.plan", role: "director", title: "Break the scene into shots", principle: "Before you ask how a shot looks, ask what it is for. One shows where everybody stands. One stays with the person it happens to. One shows the thing nobody mentions. Whatever is left is a wish, and wishes cost hours.",
        steps: ["You have the office for seven hours.", "Thornby laughs at Harold’s book. The scene happens to Harold: he comes first.", "Leave out what tells us nothing new."],
        activity: .board(BoardLesson(prompt: "Seven hours in the publisher’s office", unit: "h", cards: [
            .init(id: "wide", title: "Wide: the desk between them", detail: "Where everybody stands", size: 2, tint: 1), .init(id: "harold", title: "Close on Harold, whole scene", detail: "It happens to him", size: 2, tint: 2), .init(id: "thornby", title: "Close on Thornby, whole scene", detail: "He does it", size: 1.5, tint: 2), .init(id: "flower", title: "Insert: the flower in Harold’s buttonhole", detail: "Nobody mentions it", size: 0.5, tint: 3),
            .init(id: "crane", title: "Crane, down through the ceiling fan", detail: "Very elegant", size: 3, tint: 5), .init(id: "clock", title: "Insert: the clock", detail: "It is the middle of the day. We know.", size: 0.5, tint: 5),
        ].shuffledForPlay(), slots: [.init(id: "shoot", title: "We shoot", capacity: 7), .init(id: "wish", title: "Only a wish", capacity: 20)], demands: [
            .init(text: "Start wide, so the light is set for all of it", rule: .before("wide", "harold")), .init(text: "Harold while he is fresh, then Thornby", rule: .order(["harold", "thornby"])), .init(text: "Show the thing nobody mentions", rule: .inSlot("flower", ["shoot"])),
            .init(text: "The crane talks about the director", rule: .inSlot("crane", ["wish"])), .init(text: "The clock says what we know", rule: .inSlot("clock", ["wish"])), .init(text: "Seven hours, no more", rule: .capacity), .init(text: "Every idea placed", rule: .placeAll),
        ], solution: ["shoot": ["wide", "harold", "thornby", "flower"], "wish": ["crane", "clock"]]))
    )

    private static let diBrief: Lesson = .init(
        id: "di.brief", role: "director", title: "Say what, not how", principle: "The people round you know their craft better than you do. Tell them what the audience should feel, and why. Then be quiet, and let them surprise you. Whoever is told which lamp to use will use that lamp.",
        steps: ["Somebody in the crew asks you a question.", "Choose the answer that lets them do their best work."], activity: .spot(SpotLesson(rounds: [
            .init(question: "Your cinematographer asks how the office should look.", pictures: [], options: [
                .init(title: "“Key at forty-five, T2.8, on a 35.”", detail: "", isRight: false, why: "You have just hired the best pair of hands in town, and left the eyes at home."), .init(title: "“As if the room already knew what he did.”", detail: "", isRight: true, why: "Now there is a feeling to look for, and forty ways to find it."), .init(title: "“Something nice. You decide.”", detail: "", isRight: false, why: "That is not trust. That is leaving somebody alone.")
            ]),
            .init(question: "The composer wants to know what you hear.", pictures: [], options: [
                .init(title: "“When she lies, I want to be the only one who notices.”", detail: "", isRight: true, why: "It says where the music stands, and on whose side. The notes are not your business."), .init(title: "“Like the one with the violin. You know.”", detail: "", isRight: false, why: "At best you will get a copy of somebody else’s film."), .init(title: "“Eight bars, D minor, piano.”", detail: "", isRight: false, why: "You ordered notes. You could have had an idea.")
            ]),
            .init(question: "The designer is standing in Haji Agha’s empty room with a list. What do you say?", pictures: [], options: [
                .init(title: "“A sofa, two chairs, a lamp.”", detail: "", isRight: false, why: "That is a shop, not a father."), .init(title: "“Make it look real.”", detail: "", isRight: false, why: "Everything looks real. The question is whose."), .init(title: "“He is rich, and every guest has to see it at once.”", detail: "", isRight: true, why: "One sentence, and every object in the room has a reason.")
            ]),
        ]))
    )

    private static let diLamp: Lesson = stage(
        "di.lamp", "director", "The lamp has died", "On every shoot something breaks, and the day does not wait. Look at what is already there. A desk lamp, a window or a fire can carry a scene, if the actor goes to it. What you find in ten minutes of trouble is often better than the plan.",
        steps: ["The big lamp is dead. There is no other one.", "Move Walter to the light that is still there.", "Open the iris. Raise the sensitivity only as far as you must."],
        tools: [.blocking, .practicals, .iris, .sensitivity], goals: [Goal("We can read his face", .faceStops("a"), -1.6...0.8), Goal("In frame", .inFrame("a"), 1...1), Goal("In focus", .softness("a"), 0...3), Goal("Sensitivity 1600 or less", .sensitivity, 100...1600)],
        start: setup("office", [("a", "walter", 1.9, 0.5, -30)], haze: 0.35, camera: camera(5.6, lens: 32), practicals: ["desk": .init(dimmer: 0.4)]),
        prepare: all(set { s in
            var dead = FilmLight(id: "key", name: "Key, dead", fixture: "fresnel2k", position: SIMD3(2.4, 2.3, 1.6), target: SIMD3(0.4, 1.5, -0.6))
            dead.isOn = false
            s.state.lights = [dead]
        }, stand(-0.4, 1.5, 2.6, at: SIMD3(-0.35, 1.45, -0.5), lens: 32)),
        solve: { s, _ in
            s.state.actors[0].position = SIMD3(-0.72, 0, -0.5)
            s.state.actors[0].facing = 0.55
            s.state.practicals["desk"] = .init(dimmer: 1)
            s.camera.exposure.tStop = 2
        }
    )

    private static let opWhy: Lesson = .init(
        id: "op.why", role: "operator", title: "Why does it move?", principle: "A move needs a reason: somebody walks, somebody looks, somebody has just understood. Then nobody notices the camera. Without a reason we stop watching the scene and start watching you.",
        steps: ["Read the moment.", "Choose the move, or the courage not to make one."], activity: .spot(SpotLesson(rounds: [
            .init(question: "Hildy gets up and goes to the window. When do you start to move?", pictures: [], options: [
                .init(title: "Just before, so that it looks smooth", detail: "", isRight: false, why: "Now the camera knew it before she did. We feel the plan."), .init(title: "With her, as her weight shifts", detail: "", isRight: true, why: "Her move covers yours. Nobody will know that there was one."), .init(title: "When she is there", detail: "", isRight: false, why: "Late. We watch the camera looking for her.")
            ]),
            .init(question: "Nobody moves. Walter has just understood that she means it.", pictures: [], options: [
                .init(title: "Shake the camera a little", detail: "", isRight: false, why: "That is nervousness, and it is yours."), .init(title: "Go once round him", detail: "", isRight: false, why: "He stands still, and we get dizzy. That was not the news."), .init(title: "Push in, so slowly that nobody sees it begin", detail: "", isRight: true, why: "The thought grows, and the picture grows with it.")
            ]),
            .init(question: "You have thought of a beautiful crane shot. The scene is about a man who says nothing.", pictures: [], options: [
                .init(title: "Stay on his face", detail: "", isRight: true, why: "The hardest move is none. Everything that happens, happens there."), .init(title: "Do the crane. When will we have one again?", detail: "", isRight: false, why: "Then the shot is about the crane."), .init(title: "Do both, and decide later", detail: "", isRight: false, why: "Later you will have two halves of an hour, and no scene.")
            ]),
        ]))
    )

    private static let opMoment: Lesson = .init(
        id: "op.moment", role: "operator", title: "One frame, one story", principle: "Before you roll film, learn to press once. There is one instant when a face has heard something and has not hidden it yet. A photographer waits for it with a finger on the button, and does not shoot at anything else.",
        steps: ["Hildy talks, and Walter listens.", "Press at the instant he has heard the last word.", "One press for each blow. Your best picture hangs in the review."],
        activity: .cue(CueLesson(scene: "ring1", prompt: "Photograph Walter as the words land", button: "Shoot", moments: .hearing("a", lag: 0.1), tolerance: 0.35, sound: "shutter"))
    )

    // MARK: Cast

    static let playing: [Lesson] = [
        caAgainst, acSmall,
    ]

    private static let caAgainst: Lesson = .init(
        id: "ca.against", role: "casting", title: "Against the face", principle: "Cast the face everyone expects, and the audience is ahead of you. Cast against it, and they have to look twice. It is a tool and not a law: sometimes the expected face hides the surprise best.",
        steps: ["Read what the part needs us to believe.", "Ask whom nobody would suspect.", "Choose."], activity: .spot(SpotLesson(rounds: [
            casting("She is the murderer. When we find out, we must not want to believe it.", ["ines", "julian", "ruth"], right: "ruth", why: "We would lend her our keys. That is why it works."),
            casting("The kindest man in the village. He must not be only kind.", ["julian", "otis", "theo"], right: "julian", why: "He is dangerous when he is polite, so his kindness looks like a decision he takes every morning."),
            casting("The joker who has to bring the bad news. With type, or against it?", ["mara", "sam", "ines"], right: "sam", why: "With it, this time. We are already laughing when it hits us."),
        ]))
    )

    private static let acSmall: Lesson = .init(
        id: "ac.small", role: "actor", title: "Smaller, and mean it", principle: "On a stage the last row has to see it. In a close-up the lens is nearer than a lover, and a raised eyebrow is as wide as a door. Do less, but do not think less. The camera photographs the thought.",
        steps: ["He nods as he would in a theatre.", "Go in to a close-up without standing on his toes.", "Make the nod smaller until it can just be read."],
        activity: .mix(MixLesson(prompt: "How much is a nod?", controls: [
            .init(id: "nod", title: "The nod", range: 0.2...12, start: 10, unit: "cm"), .init(id: "lens", title: "Lens", range: 25...135, start: 32, unit: "mm"), .init(id: "distance", title: "Distance", range: 0.6...8, start: 2.6, unit: "m"),
        ], preview: .none, model: { v in
            // What a sensor 18.7 mm high sees of a man, and how far his chin travels across it.
            let height = v[2] * 18.7 / v[1], face = 0.24 / height
            return [
                .init(label: "His face in the picture", value: face * 100, target: 40...72, unit: "%"), .init(label: "The nod on the screen", value: v[0] / 100 / height * 100, target: 1.4...3.2, unit: "%"), .init(label: "Room for him to think", value: v[2], target: 1.3...8, unit: "m"),
            ]
        }, solution: [1, 75, 1.8]))
    )

    // MARK: Cutting, sound, colour

    static let cutting: [Lesson] = [
        edJoin, edLeave, edHold, edNotes, sdUnseen, cmAgainst, clEyes,
    ]

    private static let neighbours: [SpotLesson.Still] = [
        .init(emptied(setup("living", [], hour: 10, haze: 0.12, camera: camera(5.6, wb: 5200, nd: 3, lens: 40, aspect: .academy), look: "meadow"), "moving boxes"), frame: all(stand(0.6, 1.15, 3.2, at: SIMD3(-1.7, 0.75, 0.9), lens: 40), shine("key", "softbox", 1.4, 2.2, 2.8, at: SIMD3(-1.7, 0.7, 0.9), -0.8, kelvin: 5600))),
        .init(setup("desert", [], hour: 17.7, haze: 0.2, camera: camera(4, wb: 5600, ei: 400, nd: 2, lens: 40, aspect: .academy), look: "harbour"), frame: stand(-0.2, 1.3, 0.8, at: SIMD3(2.9, 0.7, -3.2), lens: 40)),
        .init(setup("desert", [("a", "ruth", -0.9, 0.2, 40)], hour: 18.1, haze: 0.15, camera: camera(4, wb: 4600, ei: 400, nd: 3, lens: 65, aspect: .academy), look: "ember"), .warm, frame: all(frame(2.2, 14, lens: 65), lamp("key", "Key", "softbox", 38, 18, 1.8, 0.1, kelvin: 3000))),
    ]
    private static let sameFace = SpotLesson.Still(
        setup("office", [("a", "walter", 0.55, -1.75, 0)], haze: 0.35, camera: camera(2.8, lens: 75, aspect: .academy), look: "ember"), frame: all(lamp("key", "Key", "panel", 45, 30, 1.6, 0.1, kelvin: 3400), frame(1.9, 12, lens: 75))
    )

    private static let edJoin: Lesson = .init(
        id: "ed.join", role: "editor", title: "The next picture decides", principle: "Put a face before a grave, and it grieves. Put the same face before a plate, and it is hungry. He did nothing at all. We did it, in the gap between two pictures. That gap is where an editor works.",
        steps: ["The face never changes. Look at it.", "Choose what we cut to, so that he feels what the question asks."], activity: .spot(SpotLesson(rounds: [
            .init(question: "Make him miss somebody.", first: sameFace, caption: "Always this face", pictures: neighbours, options: [
                .init(title: "A chair", detail: "Nobody in it", isRight: true, why: "He looks, the chair is empty, and suddenly he is lonely. He never moved."), .init(title: "A car", detail: "Covered", isRight: false, why: "Now he is hiding something. Good, but not what you wanted."), .init(title: "A woman", detail: "By a fire", isRight: false, why: "She is there, so he need not miss her.")
            ]),
            .init(question: "Make him guilty.", first: sameFace, caption: "The same take", pictures: neighbours, options: [
                .init(title: "A chair", detail: "Nobody in it", isRight: false, why: "Sad, but innocent."), .init(title: "A car", detail: "Covered", isRight: true, why: "The same eyes, and now they know what is under there."), .init(title: "A woman", detail: "By a fire", isRight: false, why: "We would think that he likes her. Guilt needs something that is covered up.")
            ]),
            .init(question: "And now he is in love.", first: sameFace, caption: "Still the same take", pictures: neighbours, options: [
                .init(title: "A chair", detail: "Nobody in it", isRight: false, why: "That was yesterday."), .init(title: "A car", detail: "Covered", isRight: false, why: "Some men, perhaps."), .init(title: "A woman", detail: "By a fire", isRight: true, why: "She smiles at nobody. You made them look at each other, and they were never in the same place.")
            ]),
        ]))
    )

    private static let edLeave: Lesson = .init(
        id: "ed.leave", role: "editor", title: "Leave it out", principle: "Nobody needs the stairs. Between a decision and its result we can jump over an hour, a street or ten years, and the audience builds the bridge without being asked. They love you for it: you have trusted them.",
        steps: ["“D.O.A.”: Bigelow has to get from his hotel in San Francisco to an office in Los Angeles.", "Keep the decision and the arrival.", "You have nine seconds."],
        activity: .board(BoardLesson(prompt: "From one city to the other", unit: "s", cards: [
            .init(id: "coat", title: "He puts down the telephone and takes his coat", detail: "The decision", size: 3, tint: 1), .init(id: "keys", title: "He looks for his keys", detail: "", size: 6, tint: 0), .init(id: "stairs", title: "Down the stairs", detail: "Three floors", size: 5, tint: 0), .init(id: "way", title: "The whole journey", detail: "He looks out of a window", size: 9, tint: 0),
            .init(id: "door", title: "A door with a name on the glass", detail: "He is there.", size: 2, tint: 2), .init(id: "desk", title: "A stranger looks up from his desk", detail: "The result", size: 4, tint: 3),
        ].shuffledForPlay(), slots: [.init(id: "film", title: "In the film", capacity: 9), .init(id: "floor", title: "On the floor", capacity: 60)], demands: [
            .init(text: "Decision, door, face: in that order", rule: .order(["coat", "door", "desk"])), .init(text: "The arrival is on screen", rule: .inSlot("door", ["film"])), .init(text: "Keys: only if he cannot find them", rule: .inSlot("keys", ["floor"])),
            .init(text: "Nobody needs the stairs", rule: .inSlot("stairs", ["floor"])), .init(text: "Nor the journey", rule: .inSlot("way", ["floor"])), .init(text: "Nine seconds", rule: .capacity), .init(text: "Every shot placed", rule: .placeAll),
        ], solution: ["film": ["coat", "door", "desk"], "floor": ["keys", "stairs", "way"]]))
    )

    private static let edHold: Lesson = .init(
        id: "ed.hold", role: "editor", title: "Hold it", principle: "A pause is where the actor does the real work, and a nervous editor cuts it away. Stay on the silent face until you can hardly bear it. Then cut, just before the next word.",
        steps: ["A man has reported a murder, and it is his own. Do not touch the silences.", "Cut at the end of each one, not at its start.", "The last one ends the scene. Let it."],
        activity: .cue(CueLesson(scene: "murder1", prompt: "Hold every silence, then cut", button: "Cut", moments: .silences(lead: 0.2), tolerance: 0.4, sound: "hold"))
    )

    private static let edNotes: Lesson = .init(
        id: "ed.notes", role: "editor", title: "The night they watch it", principle: "Show the rough cut to people who owe you nothing. They are always right that something is wrong, and nearly always wrong about how to repair it. When three of them stumble over the same stair, mend the stair.",
        steps: ["Six people have said something about your film.", "What many tripped over has to be mended.", "Behind a cure, look for the illness. Taste is only taste."],
        activity: .board(BoardLesson(prompt: "Sort the notes after the screening", unit: "", cards: [
            .init(id: "lost", title: "Five people asked who that woman was", detail: "", size: 1, tint: 1), .init(id: "cough", title: "In minute six, everybody coughed", detail: "", size: 1, tint: 1), .init(id: "fire", title: "“Start with the murder instead”", detail: "", size: 1, tint: 2),
            .init(id: "cut", title: "“Cut the second scene”", detail: "", size: 1, tint: 2), .init(id: "blue", title: "“I would have made it bluer”", detail: "", size: 1, tint: 4), .init(id: "cousin", title: "“My cousin acts, you know”", detail: "", size: 1, tint: 4),
        ].shuffledForPlay(), slots: [.init(id: "mend", title: "Mend it", capacity: 9), .init(id: "ask", title: "Ask what is behind it", capacity: 9), .init(id: "thank", title: "Say thank you", capacity: 9)], demands: [
            .init(text: "Many stumbled in one place", rule: .inSlot("lost", ["mend"])), .init(text: "A cough is a note too", rule: .inSlot("cough", ["mend"])), .init(text: "A cure for something. For what?", rule: .inSlot("fire", ["ask"])),
            .init(text: "Perhaps the first scene promised another film", rule: .inSlot("cut", ["ask"])), .init(text: "One person’s taste", rule: .inSlot("blue", ["thank"])), .init(text: "Smile", rule: .inSlot("cousin", ["thank"])), .init(text: "Every note filed", rule: .placeAll),
        ], solution: ["mend": ["lost", "cough"], "ask": ["fire", "cut"], "thank": ["blue", "cousin"]]))
    )

    private static let sdUnseen: Lesson = .init(
        id: "sd.unseen", role: "sounddesign", title: "Heard, not seen", principle: "The picture ends at its edges. Sound does not. Let us hear him behind the door before anybody opens it. Take the music away, let the room grow, and three steps can do more than an army.",
        steps: ["Somebody is walking behind the wall. Bring the steps forward.", "Take the music out until it is only a memory.", "Pull the voices back: they are whispering."],
        activity: .mix(MixLesson(prompt: "Let us hear who is behind the door", controls: [
            .init(id: "voice", title: "Voices", range: -30...12, start: 4, unit: "dB"), .init(id: "room", title: "Room tone", range: -40...12, start: -18, unit: "dB"), .init(id: "steps", title: "Steps outside", range: -40...12, start: -20, unit: "dB"), .init(id: "music", title: "Music", range: -40...12, start: 4, unit: "dB"),
        ], preview: .mix, model: { v in
            let voice = -23 + v[0], room = -38 + v[1], steps = -32 + v[2], music = -24 + v[3]
            return [
                .init(label: "Steps|feet", value: steps, target: -27...(-22), unit: "LUFS"), .init(label: "Whispers under the steps", value: steps - voice, target: 1...7, unit: "dB"), .init(label: "Steps over the room", value: steps - room, target: 5...12, unit: "dB"), .init(label: "Music under the room", value: room - music, target: 6...30, unit: "dB"),
            ]
        }, solution: [-6, 5, 7.5, -20]))
    )

    private static let cmAgainst: Lesson = .init(
        id: "cm.against", role: "composer", title: "Against the picture", principle: "In the picture a man is lying to somebody who trusts him. If the music growls, we learn nothing. If it is a gentle little waltz, we feel sick. When eyes and ears disagree, the audience has to decide, and then they are awake.",
        steps: ["This score growls along with the scene.", "Turn it bright, and take the tension out.", "Slow and light: it must sound as if nothing were wrong."],
        activity: .mix(MixLesson(prompt: "A gentle tune for an ugly scene", controls: [
            .init(id: "tempo", title: "Pulse", range: 50...140, start: 132, unit: "bpm"), .init(id: "minor", title: "Major to minor", range: 0...1, start: 0.95, unit: ""), .init(id: "tension", title: "Tension", range: 0...1, start: 0.9, unit: ""), .init(id: "density", title: "Notes", range: 0...1, start: 0.9, unit: ""),
        ], preview: .score, model: { v in
            let sweet: Double = 60 * (1 - v[1]) + 40 * (1 - v[2]), scene = 80.0, growl: Double = 45 * v[1] + 55 * v[2]
            return [.init(label: "Sweetness", value: sweet, target: 74...96, unit: "%"), .init(label: "Distance from the picture", value: abs(scene - growl), target: 55...80, unit: "%"), .init(label: "Pulse", value: v[0], target: 60...88, unit: "bpm"), .init(label: "Notes", value: v[3], target: 0.25...0.55, unit: "")]
        }, solution: [74, 0.15, 0.12, 0.4]))
    )

    private static let clEyes: Lesson = stage(
        "cl.eyes", "colorist", "In whose memory?", "Colour can belong to somebody. This is not how the room was. It is how a son remembers it: warmer, softer, a little washed out by the years. But refine, do not disguise: if her face is gone, no colour will bring it back.",
        steps: ["The room is only a room.", "Load Postcard, and let it speak at half strength or a little more.", "Take contrast out until the blacks turn milky, and keep her skin alive."],
        tools: [.grade], goals: [Goal("Postcard, half or more", .look("postcard"), 0.45...0.85), Goal("Soft contrast", .gradeContrast, 0.72...0.93), Goal("Warm, as he remembers it", .pictureWarmth, 0.05...0.4), Goal("Skin still alive", .pictureSaturation, 0.06...0.5)],
        start: Setup(state: setup("living", [("a", "ruth", -0.9, -0.4, -30)], hour: 10, haze: 0.2, camera: camera(4, wb: 5200, nd: 1, lens: 50)).state, grade: Grade(look: "neutral", lookStrength: 0.2)),
        prepare: all(lamp("key", "Key", "softbox", 55, 5, 2.4, 0.1, kelvin: 5600), frame(3.6, 24, lens: 50, eyes: SIMD2(0.42, 0.36))), solve: set { $0.grade.look = "postcard"; $0.grade.lookStrength = 0.65; $0.grade.contrast = 0.84; $0.grade.temperature = 0.25 }
    )

    // MARK: Before and after

    static let around: [Lesson] = [
        prLose, loBetter, mkLet,
    ]

    private static let prLose: Lesson = .init(
        id: "pr.lose", role: "producer", title: "You cannot have it all", principle: "A producer who says yes to everything has said no to the film. Pay for what cannot be faked. For the rest, find another way: a glow and a siren are a fire. And something always has to go. Choose it yourself, before the money does.",
        steps: ["You have 40,000 left, and wishes for 121,000.", "Pay for faces, food and weather.", "Ask of the big things: can we hear it instead?"],
        activity: .board(BoardLesson(prompt: "The last 40,000", unit: "k", cards: [
            .init(id: "walter", title: "Two more days with the lead", detail: "", size: 14, tint: 1), .init(id: "food", title: "Hot food for the night shoot", detail: "", size: 8, tint: 1), .init(id: "rain", title: "Rain in the alley", detail: "", size: 12, tint: 2),
            .init(id: "fire", title: "A bridge that burns", detail: "", size: 60, tint: 5), .init(id: "crowd", title: "A street full of people", detail: "", size: 18, tint: 3), .init(id: "crane", title: "A crane for the last shot", detail: "", size: 9, tint: 4),
        ].shuffledForPlay(), slots: [.init(id: "pay", title: "Pay for it", capacity: 40), .init(id: "way", title: "Find another way", capacity: 200), .init(id: "cut", title: "Do without", capacity: 200)], demands: [
            .init(text: "Nobody can fake his face", rule: .inSlot("walter", ["pay"])), .init(text: "Cold food makes bad scenes", rule: .inSlot("food", ["pay"])), .init(text: "The alley is rain and light", rule: .inSlot("rain", ["pay"])), .init(text: "A fire can be a glow and a siren", rule: .inSlot("fire", ["way"])),
            .init(text: "A crowd can stand behind the wall, on the soundtrack", rule: .inSlot("crowd", ["way"])), .init(text: "The last shot needs a face, not a crane", rule: .inSlot("crane", ["cut"])), .init(text: "40,000, no more", rule: .capacity), .init(text: "Every wish answered", rule: .placeAll),
        ], solution: ["pay": ["walter", "food", "rain"], "way": ["fire", "crowd"], "cut": ["crane"]]))
    )

    private static let loBetter: Lesson = .init(
        id: "lo.better", role: "locations", title: "The place joins the scene", principle: "A place is not a background. It gives people reasons: to whisper, to stay, to stand too close. Look for the one that makes the scene harder for them. And when the place is not what you came for, listen to it before you rebuild it.",
        steps: ["Look at the three places.", "Choose the one that acts in the scene."], activity: .spot(SpotLesson(rounds: [
            .init(question: "Two people who cannot get away from each other. Which place says it for them?", pictures: [
                .init(setup("living", [], hour: 10, haze: 0.1, camera: camera(4, wb: 5400, nd: 2, lens: 25, aspect: .academy), look: "meadow"), frame: all(stand(1.4, 1.5, 4.4, at: SIMD3(-0.4, 1.05, -1), lens: 25), shine("key", "book", 1.5, 2.3, 3.6, at: SIMD3(0, 1, -0.6), -0.6, kelvin: 5600))),
                .init(setup("desert", [], hour: 16, haze: 0.1, camera: camera(5.6, wb: 5600, ei: 400, nd: 5, lens: 25, aspect: .academy), look: "postcard"), frame: stand(-2.4, 1.5, 5.5, at: SIMD3(1.2, 1.2, -4), lens: 25)),
                .init(setup("alley", [], haze: 0.45, wet: 0.9, camera: camera(2, lens: 28, aspect: .academy), look: "ember"), frame: stand(0.5, 1.5, 3.4, at: SIMD3(0, 1.7, -5), lens: 28)),
            ], options: [
                .init(title: "The apartment", detail: "Light, a sofa, two doors", isRight: false, why: "Anyone could go and make tea."), .init(title: "The salt flat", detail: "Room in every direction", isRight: false, why: "They could simply walk away. It fits a story about people who do not."), .init(title: "The alley", detail: "Walls on both sides", isRight: true, why: "The walls have already said it. Your actors can talk about the weather.")
            ]),
            .init(question: "You arrive to shoot. The white wall you chose has been hung with mirrors.", pictures: [], options: [
                .init(title: "Take them down. The wall was the plan.", detail: "", isRight: false, why: "Two hours, and you are back where you started."), .init(title: "Play the lie in the mirrors", detail: "", isRight: true, why: "He lies to her, and we see him watching himself do it. No plan had that."), .init(title: "Go home and come back in a week", detail: "", isRight: false, why: "In a week something else will be on the wall.")
            ]),
            .init(question: "The script says: “A nice kitchen.” What do you look for?", pictures: [], options: [
                .init(title: "One where two people have to touch to get past each other", detail: "", isRight: true, why: "Now every cup of coffee is a scene."), .init(title: "A nice one", detail: "", isRight: false, why: "Nobody has ever remembered it."), .init(title: "A big one, for the crane", detail: "", isRight: false, why: "Room for the machine, and none for the trouble.")
            ]),
        ]))
    )

    private static let mkLet: Lesson = .init(
        id: "mk.let", role: "marketing", title: "It is not yours any more", principle: "Tonight the lights go down, and what you made belongs to people whom you will never meet. Some will see less than you put in, and some will see more. Both are allowed. Listen, thank them, and begin the next one.",
        steps: ["The film has been shown.", "Choose what you do now."], activity: .spot(SpotLesson(rounds: [
            .init(question: "The first review says: “Slow and cold.”", pictures: [], options: [
                .init(title: "Write to the paper", detail: "", isRight: false, why: "Two people will read your letter. One of them is the critic."), .init(title: "Never read a review again", detail: "", isRight: false, why: "Then you miss the one that sees what you could not."), .init(title: "Ask: did they see what I made, and not like it?", detail: "", isRight: true, why: "Then the film arrived, and that is all it can do. If they saw another film, you have learned something.")
            ]),
            .init(question: "Someone says that the stolen engine is really her father. You never thought of that.", pictures: [], options: [
                .init(title: "“Tell me about him.”", detail: "", isRight: true, why: "The film has room for her. There is no higher praise, and you did not even plan it."), .init(title: "“No, it stands for freedom.”", detail: "", isRight: false, why: "You have just made your film smaller."), .init(title: "“Yes, that was the idea.”", detail: "", isRight: false, why: "It was not. And she will tell it to others.")
            ]),
            .init(question: "At three in the morning you find a better ending.", pictures: [], options: [
                .init(title: "Call the cinemas", detail: "", isRight: false, why: "A film is not finished. At some point somebody takes it away from you, and that is a mercy."), .init(title: "Write it on page one of the next film", detail: "", isRight: true, why: "That is where the endings go that arrive too late."), .init(title: "Explain it to the audience tomorrow", detail: "", isRight: false, why: "Then they will have seen one film and heard about a better one.")
            ]),
        ]))
    )
}
