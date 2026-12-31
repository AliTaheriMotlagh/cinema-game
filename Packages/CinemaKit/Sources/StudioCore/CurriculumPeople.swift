import FilmScience
import Foundation
import StageModel
import simd

extension Curriculum {
    // MARK: Direction, cast, script

    static let direction: [Lesson] = [
        diBlock, diVerb, diCoverage, scContinuity, caRead, acListen, acMark,
    ]

    private static let diBlock: Lesson = stage(
        "di.block", "director", "Distance is dialogue", "Before a word is spoken, the space between two people has told the truth. Across a desk is a negotiation. Closer than an arm is love, or a threat.",
        steps: ["They want to marry, and they stand like two people who wait for different buses.", "Move them until they are about a metre apart.", "Frame them together."],
        tools: [.blocking, .move, .lens], goals: [Goal("About a metre apart", .gap("a", "b"), 0.7...1.35), Goal("Parvin in frame", .inFrame("a"), 1...1), Goal("Parviz in frame", .inFrame("b"), 1...1), Goal("Tight enough to read", .headsInFrame("a"), 2...8)],
        start: setup("living", [("a", "laleh", -1.3, -1.0, 60), ("b", "navid", 1.7, 0.9, -120)], hour: 10, camera: camera(4, wb: 5400, nd: 2, lens: 28)),
        prepare: all(lamp("key", "Key", "softbox", 30, 10, 2.8, 0.2, kelvin: 5600), frame(8, -20, lens: 28)),
        solve: { s, _ in
            s.state.actors[0].position = SIMD3(-0.4, 0, -0.2)
            s.state.actors[1].position = SIMD3(0.55, 0, 0.1)
            s.state.actors[0].facing = 1.27
            s.state.actors[1].facing = -1.87
            s.camera.focalLength = 40
            s.camera.position = SIMD3(0.3, 1.55, 3.4)
            Operator.compose(&s.state.camera, on: SIMD3(0.07, 1.58, -0.05), at: SIMD2(0.5, 0.4))
            s.camera.focusDistance = 3.4
        }
    )

    private static let diVerb: Lesson = .init(
        id: "di.verb", role: "director", title: "Give them a verb", principle: "“Be sadder” is a result, and nobody can play a result. A verb gives the actor something to do to the other person. Then sadness may turn up by itself.",
        steps: ["Read the problem in the take.", "Choose the note an actor could use at once."], activity: .spot(SpotLesson(rounds: [
            .init(question: "Hildy says “I’m getting married, Walter.” It comes out flat. What do you say to Ines, who plays her?", pictures: [], options: [
                .init(title: "“Be more emotional.”", detail: "", isRight: false, why: "That names a result. She can only pretend it."), .init(title: "“Put it on his desk like a bill. You have carried it up all those stairs.”", detail: "", isRight: true, why: "An action, aimed at the other person. It changes the voice, the breath and the hands."),
                .init(title: "“Slower, and look at the ring.”", detail: "", isRight: false, why: "That is choreography. It fixes the shape, not the reason.")
            ]),
            .init(question: "Mary says “I’m afraid I did.” and drowns in tears. The scene is over too soon. Your note?", pictures: [], options: [
                .init(title: "“You are not sad here.”", detail: "", isRight: false, why: "A negative leaves her with nothing to play."), .init(title: "“Say it as if he might still laugh and take it all back.”", detail: "", isRight: true, why: "Hope is playable, and it makes the answer hurt."), .init(title: "“Do it like the rehearsal.”", detail: "", isRight: false, why: "You cannot repeat a feeling. You can repeat a reason.")
            ]),
            .init(question: "Haji Agha and Parviz both push. The scene is loud and flat.", pictures: [], options: [
                .init(title: "“Parviz, win him over. Haji Agha, do not let him.”", detail: "", isRight: true, why: "Opposing verbs. Now the scene has a rope to pull."), .init(title: "“Both of you, quieter.”", detail: "", isRight: false, why: "Volume is a symptom."), .init(title: "“More tension, please.”", detail: "", isRight: false, why: "Tension is what the audience gets when two people want different things.")
            ]),
        ]))
    )

    private static let diCoverage: Lesson = .init(
        id: "di.coverage", role: "director", title: "What do we need to see?", principle: "You will never have time for every angle. Decide whose scene it is, protect that face, and get one shot that shows where everybody stands.",
        steps: ["Three setups fit before lunch.", "Choose the angle each moment needs."], activity: .spot(SpotLesson(rounds: [
            .init(question: "Hildy says that she is getting married. Where do you put the camera?", pictures: [], options: [
                .init(title: "Close on Hildy", detail: "She is talking", isRight: false, why: "We can hear her. The news lands on someone else."), .init(title: "Close on Walter, listening", detail: "He is not talking", isRight: true, why: "The scene is about what this does to him."), .init(title: "Insert: the ring", detail: "The proof", isRight: false, why: "Then we look at a ring while a man loses his wife for the second time.")
            ]),
            .init(question: "First shot of the scene in the cemetery?", pictures: [], options: [
                .init(title: "Wide: gravestones, two people, and somebody far behind them", detail: "", isRight: true, why: "The place, the two of them and the danger, all in one picture."), .init(title: "Close-up on Barbra", detail: "", isRight: false, why: "Where are we? Who is with her? We would have to guess."), .init(title: "The clouds", detail: "", isRight: false, why: "Pretty, and it tells us nothing.")
            ]),
        ]))
    )

    private static let scContinuity: Lesson = .init(
        id: "sc.continuity", role: "script", title: "Spot the lie", principle: "Shots filmed hours apart must pretend to be one moment. Clothes, lamps, props, light: something always moved. You are the only one whose job is to notice.",
        steps: ["Study both takes.", "Name what changed."], activity: .spot(SpotLesson(rounds: [
            continuity("What changed between these takes?", "office", ["The desk lamp is off", "The clock is missing", "His jacket changed", "Nothing changed"], right: 0, why: "The lamp is off in the second take. Every shadow in the room moved with it.") { $0.practicals["desk"] = .init(isOn: false) },
            continuity("And here?", "living", ["The sofa moved", "The grandfather clock is gone", "The curtains changed", "Nothing changed"], right: 1, why: "Someone struck the clock between setups. Half of the wall is bare now.") { $0.struck = ["grandfather clock"] },
            continuity("Last pair.", "office2", ["The blinds are open", "The projector is missing", "His clothes are a different colour", "The camera moved"], right: 2, why: "Wardrobe handed him the wrong jacket after lunch.") { $0.actors[0].wardrobe = RGB(0.55, 0.75, 1.0) },
        ]))
    )

    private static let caRead: Lesson = .init(
        id: "ca.read", role: "casting", title: "Who is already there?", principle: "Do not cast the best actor. Cast the person who has the part inside them, and check it against the partner. Chemistry is two people, not one.",
        steps: ["Read the part.", "Study the three who came in.", "Choose the one the part needs."], activity: .spot(SpotLesson(rounds: [
            casting("Thornby, the publisher in “Girl Shy”. He laughs at a young man’s book, and never notices what he has broken.", ["walter", "theo", "sam"], right: "walter", why: "He has the age, the desk and the calm. He need not be cruel. It is enough that he does not look up."),
            casting("The captain in “D.O.A.”. He has heard everything, and tonight he hears something new. We must want to tell him.", ["julian", "otis", "walter"], right: "otis", why: "Enough weight for the desk, and enough warmth for the question."),
            casting("Barbra in “Night of the Living Dead”. She scolds her brother, and a few minutes later she has nobody left.", ["mara", "ruth", "ines"], right: "ruth", why: "We see everything in her face before she knows it herself. That is the part."),
        ]))
    )

    private static let acListen: Lesson = .init(
        id: "ac.listen", role: "actor", title: "Come in on the breath", principle: "Acting is listening until you cannot stay quiet. Come in as the thought arrives: neither waiting for your cue nor trampling the line before it.",
        steps: ["You are Bigelow, and you have come to report a murder.", "Tap as each of your lines should begin.", "Listen to the captain. The pause before “I was” is yours."],
        activity: .cue(CueLesson(scene: "murder1", prompt: "Speak as Bigelow: come in on time", button: "Speak", moments: .lines("b", lead: 0), tolerance: 0.45, sound: "breath"))
    )

    private static let acMark: Lesson = stage(
        "ac.mark", "actor", "Find your light", "Technique is hitting a mark without looking at it. The key falls on one spot the size of a dinner plate. Your cheek must know where the warmth is.",
        steps: ["Move Theo until the lamp reaches his face.", "Stay in the camera’s focus."],
        tools: [.blocking], goals: [Goal("In the light", .faceStops("a"), -0.9...1.2), Goal("In focus", .softness("a"), 0...4), Goal("In frame", .inFrame("a"), 1...1)],
        start: setup("stage", [("a", "theo", 1.5, -0.4, 0)], haze: 0.35, camera: camera(2.8, wb: 3200, lens: 40), practicals: dark),
        prepare: { s, _ in
            s.camera.position = SIMD3(0.4, 1.6, 4.4)
            s.camera.aim(at: SIMD3(0.1, 1.45, 0.6))
            s.camera.focusDistance = 3.75
            let face = SIMD3<Float>(0, 1.62, 0.65)
            var key = FilmLight(id: "key", name: "Key", fixture: "fresnel650", position: SIMD3(-1.5, 2.9, 2.4), target: face, beam: 12)
            key.dimmer = min(1, Gaffer.lux(stops: 0.5, camera: s.camera) / key.illuminance(at: Double(simd_distance(key.position, face))))
            s.state.lights = [key]
        }, solve: { s, _ in s.state.actors[0].position = SIMD3(0, 0, 0.55); s.state.actors[0].facing = -0.25 }
    )

    static func continuity(_ question: String, _ kind: String, _ options: [String], right: Int, why: String, change: @Sendable (inout StageState) -> Void) -> SpotLesson.Round {
        let first = kind == "living" ? setup("living", livingTwo, hour: 10, camera: camera(4, wb: 5400, nd: 2, lens: 28), look: "meadow") : setup("office", office, haze: 0.4, camera: camera(2.8, lens: 28), look: "ember")
        var second = first
        change(&second.state)
        let framed = all(lamp("key", "Key", "panel", 40, 30, 1.8, 0.2, kelvin: kind == "living" ? 5600 : 3400), frame(8, kind == "living" ? -8 : -14, lens: 25))
        return .init(question: question, pictures: [.init(first, frame: framed), .init(second, frame: framed)],
                     options: options.enumerated().map { .init(title: $1, detail: "", isRight: $0 == right, why: $0 == right ? why : "Look again: that is the same in both.") })
    }

    static func casting(_ part: String, _ people: [String], right: String, why: String) -> SpotLesson.Round {
        let pictures = people.map { id -> SpotLesson.Still in
            .init(setup("stage", [("a", id, 0, 0.8, 0)], haze: 0, camera: camera(2.8, wb: 4300, lens: 65, aspect: .academy), practicals: dark), frame: all(lamp("key", "Key", "softbox", 32, 24, 2, 0.2, kelvin: 4300), frame(2.8, 6, lens: 65)))
        }
        return .init(question: part, pictures: pictures, options: people.map { id in
            let m = CastMember.named(id)
            return .init(title: m.name, detail: m.note, isRight: id == right, why: id == right ? why : "A fine actor, for a different part.")
        })
    }

    // MARK: Story and production

    static let production: [Lesson] = [
        wrBeats, wrSubtext, prBudget, adDay, adCall, loGolden, loScout,
    ]

    private static let wrBeats: Lesson = .init(
        id: "wr.beats", role: "writer", title: "Because of that", principle: "“And then” is a list. “Because of that” is a story. Each scene should make the next one impossible to avoid.",
        steps: ["Lay the beats so each one causes the next.", "Ask of every card: what would not happen without it?"],
        activity: .board(BoardLesson(prompt: "Break The General into acts", unit: "", cards: [
            .init(id: "refused", title: "The office will not take Johnnie", detail: "Nobody tells him why", size: 1, tint: 5), .init(id: "doubt", title: "Annabelle thinks that he lies", detail: "She wants to see him in uniform", size: 1, tint: 1), .init(id: "stolen", title: "Spies steal his engine", detail: "Annabelle is on the train", size: 1, tint: 2),
            .init(id: "chase", title: "He goes after them, alone", detail: "He ends up behind the enemy’s lines", size: 1, tint: 1), .init(id: "plan", title: "He hears the enemy’s plan", detail: "Under the table", size: 1, tint: 3), .init(id: "bridge", title: "He brings the engine home", detail: "Behind him the bridge burns", size: 1, tint: 4),
        ].shuffledForPlay(), slots: [.init(id: "a1", title: "Act one: the trouble", capacity: 2), .init(id: "a2", title: "Act two: the pressure", capacity: 2), .init(id: "a3", title: "Act three: the choice", capacity: 2)], demands: [
            .init(text: "The no starts it", rule: .inSlot("refused", ["a1"])), .init(text: "Because of the no she doubts him", rule: .order(["refused", "doubt"])), .init(text: "First the theft, then the chase", rule: .order(["stolen", "chase"])),
            .init(text: "He can only hear the plan because he went after them", rule: .before("chase", "plan")), .init(text: "End on the bridge", rule: .inSlot("bridge", ["a3"])), .init(text: "Two beats an act", rule: .capacity), .init(text: "Use every beat", rule: .placeAll),
        ], solution: ["a1": ["refused", "doubt"], "a2": ["stolen", "chase"], "a3": ["plan", "bridge"]]))
    )

    private static let wrSubtext: Lesson = .init(
        id: "wr.subtext", role: "writer", title: "Nobody says it", principle: "People talk about the newspaper when they mean the marriage. If a line says exactly what the character feels, cut it and give them something to hold.",
        steps: ["Choose the line that hides the most."], activity: .spot(SpotLesson(rounds: [
            .init(question: "Harold loves Mary, and he has nothing to offer her. He wants her to forget him. He says…", pictures: [], options: [
                .init(title: "“I love you, but I am poor.”", detail: "", isRight: false, why: "True, and dead on the page. Nothing is left for the actor."), .init(title: "“I tell that to all my girls.”", detail: "The card in the film", isRight: true, why: "She hears a scoundrel, and we hear how much he loves her. Every word is a lie, and we believe him."), .init(title: "“You deserve somebody better.”", detail: "", isRight: false, why: "Then she would stay, and she would be right.")
            ]),
            .init(question: "Walter has just heard that Hildy will marry another man. He says…", pictures: [], options: [
                .init(title: "“You can’t quit the newspaper business.”", detail: "The line in the film", isRight: true, why: "He speaks about the paper, and we hear everything about himself. That is worth a page of confession."), .init(title: "“I still love you.”", detail: "", isRight: false, why: "Then the film is over, and it has only just begun."), .init(title: "“Get out of my office!”", detail: "", isRight: false, why: "Angry people are ordinary. The ones who smile are the ones to watch.")
            ]),
        ]))
    )

    private static let prBudget: Lesson = .init(
        id: "pr.budget", role: "producer", title: "Where the money shows", principle: "Every unit you spend is taken from another department. Put money where the lens points, keep ten percent for the day it rains, and never borrow it from food.",
        steps: ["Split 200,000 between departments.", "Keep a contingency of at least ten percent.", "Do not starve sound: audiences forgive a bad picture first."],
        activity: .mix(MixLesson(prompt: "Budget the shoot", controls: [
            .init(id: "cast", title: "Cast", range: 10...100, start: 90, unit: "k"), .init(id: "crew", title: "Crew and food", range: 20...100, start: 30, unit: "k"), .init(id: "art", title: "Sets, costume, make-up", range: 5...80, start: 50, unit: "k"), .init(id: "camera", title: "Camera, light, sound", range: 10...80, start: 20, unit: "k"), .init(id: "reserve", title: "Contingency", range: 0...40, start: 2, unit: "k"),
        ], preview: .budget, model: { v in
            let shown: Double = v[0] * 0.9 + v[2] * 1.3 + v[3] * 1.1, comfort: Double = v[1] / 28, luck: Double = v[4] * 2.1 + v[1] * 0.25
            let screen: Double = 100 * (1 - exp(-shown / 75)), morale: Double = 100 * (1 - exp(-comfort)), risk: Double = max(0, 60 - luck)
            return [.init(label: "Total", value: v.reduce(0, +), target: 0...200, unit: "k"), .init(label: "Seen on screen", value: screen, target: 72...100, unit: "%"), .init(label: "Crew morale", value: morale, target: 80...100, unit: "%"), .init(label: "Risk of stopping", value: risk, target: 0...10, unit: "%")]
        }, solution: [45, 52, 35, 40, 24]))
    )

    private static let adDay: Lesson = .init(
        id: "ad.day", role: "ad", title: "Ten hours, no more", principle: "Moving the crew costs more than shooting. Group scenes by place, put the hard scene after breakfast, and never plan to be lucky.",
        steps: ["Fit six scenes into two days of ten hours.", "Every scene in one place on one day.", "Night scenes last."],
        activity: .board(BoardLesson(prompt: "Schedule the shoot", unit: "h", cards: [
            .init(id: "o1", title: "Sc 1. Office, night", detail: "Two actors, blinds, haze", size: 4, tint: 1), .init(id: "o2", title: "Sc 4. Office, phone", detail: "One actor", size: 2, tint: 1), .init(id: "o3", title: "Sc 6. Office, empty", detail: "No actors", size: 1.5, tint: 1),
            .init(id: "s1", title: "Sc 2. Street, dusk", detail: "Forty minutes of light", size: 3, tint: 3), .init(id: "a1", title: "Sc 3. Alley, night", detail: "Rain rig", size: 4, tint: 2), .init(id: "a2", title: "Sc 5. Alley, the jump", detail: "Stunt", size: 2.5, tint: 2),
        ].shuffledForPlay(), slots: [.init(id: "d1", title: "Day one", capacity: 10), .init(id: "d2", title: "Day two", capacity: 10)], demands: [
            .init(text: "Office scenes on one day", rule: .together(["o1", "o2", "o3"])), .init(text: "Alley scenes on one day", rule: .together(["a1", "a2"])), .init(text: "Dusk, then night, same area", rule: .together(["s1", "a1"])), .init(text: "Street before the alley", rule: .before("s1", "a1")),
            .init(text: "No day over ten hours", rule: .capacity), .init(text: "Every scene scheduled", rule: .placeAll),
        ], solution: ["d1": ["o1", "o2", "o3"], "d2": ["s1", "a1", "a2"]]))
    )

    private static let adCall: Lesson = .init(
        id: "ad.call", role: "ad", title: "Who comes when", principle: "Call people too late and the camera waits. Call them too early and you pay for card games. Work backwards from the first shot.",
        steps: ["First shot is at eight.", "Rain needs the most time; the director needs the least."],
        activity: .board(BoardLesson(prompt: "Write the call sheet", unit: "", cards: [
            .init(id: "loc", title: "Locations unlock", detail: "Before anyone", size: 1, tint: 0), .init(id: "grip", title: "Lighting and grip", detail: "Two hours to rig", size: 1, tint: 1), .init(id: "makeup", title: "The lead in make-up", detail: "Ninety minutes", size: 1, tint: 2), .init(id: "camera", title: "Camera", detail: "One hour", size: 1, tint: 3), .init(id: "director", title: "Director", detail: "Block at seven thirty", size: 1, tint: 4),
        ].shuffledForPlay(), slots: [.init(id: "h5", title: "05:30", capacity: 1), .init(id: "h6", title: "06:00", capacity: 2), .init(id: "h7", title: "07:00", capacity: 2)], demands: [
            .init(text: "Doors open first", rule: .inSlot("loc", ["h5"])), .init(text: "Rigging has two hours", rule: .inSlot("grip", ["h6"])), .init(text: "Make-up has ninety minutes", rule: .inSlot("makeup", ["h6"])), .init(text: "Camera not before seven", rule: .inSlot("camera", ["h7"])), .init(text: "Everybody called", rule: .placeAll), .init(text: "Trucks fit the street", rule: .capacity),
        ], solution: ["h5": ["loc"], "h6": ["grip", "makeup"], "h7": ["camera", "director"]]))
    )

    private static let loGolden: Lesson = stage(
        "lo.golden", "locations", "Forty minutes of gold", "The sun makes one offer in the evening: low, warm and gone in forty minutes. Your job is to know the minute, and to have the trucks parked behind the camera.",
        steps: ["Move the hour until the sun is low.", "Look for long shadows and warm skin.", "Do not miss it: after sunset it is over."],
        tools: [.hour, .iris, .filter], goals: [Goal("Golden hour", .hour, 16.8...18), Goal("Face exposed", .faceStops("a"), -1.6...1.3)],
        start: setup("desert", [("a", "otis", 0.7, 1.5, -80)], hour: 12.5, haze: 0.1, camera: camera(5.6, wb: 5600, ei: 400, nd: 6, lens: 40)), prepare: frame(6, 30, lens: 40),
        solve: set { $0.state.atmosphere.hour = 17.2; $0.camera.exposure.neutralDensity = 5 }
    )

    private static let loScout: Lesson = .init(
        id: "lo.scout", role: "locations", title: "What is wrong with it?", principle: "Anyone can see that a place is beautiful. You are paid to stand in it with your eyes shut, and listen for the motorway.",
        steps: ["Read the notes.", "Choose the place that lets the crew work."], activity: .spot(SpotLesson(rounds: [
            .init(question: "Dialogue scene, two pages, one day. Which apartment?", pictures: [], options: [
                .init(title: "Fourth floor, perfect light, no lift", detail: "Tram line below", isRight: false, why: "Two tonnes of gear up the stairs, and a tram in every take."), .init(title: "Ground floor, plain walls", detail: "Quiet yard, parking, 63 amps", isRight: true, why: "Paint is cheap. Silence, power and parking are not."), .init(title: "The owner’s own home", detail: "Beautiful, and she stays in", isRight: false, why: "She will cook during the quiet scene.")
            ]),
            .init(question: "Night exterior with a rain rig. Which street?", pictures: [], options: [
                .init(title: "Dead-end alley", detail: "Drains work, one neighbour, he agreed", isRight: true, why: "Control at both ends, somewhere for the water to go, and permission."), .init(title: "Main street", detail: "Neon, traffic, bars", isRight: false, why: "You would be directing two thousand extras who have not read the script."), .init(title: "Canal path", detail: "No access for lorries", isRight: false, why: "The water tank weighs nine tonnes.")
            ]),
        ]))
    )

    // MARK: Sound and music

    static let soundLessons: [Lesson] = [
        soBoom, soLevel, sdMix, foSteps, cmScore,
    ]

    private static let soBoom: Lesson = .init(
        id: "so.boom", role: "sound", title: "Close, but never in shot", principle: "A microphone hears everything equally, so distance is everything. Half a metre above the mouth is a voice; two metres is a room. The frame line is your floor.",
        steps: ["The captain asks, and Bigelow answers. Swing the boom to whoever speaks.", "Come down as low as the frame allows.", "Dip into shot and the take is gone."],
        activity: .follow(FollowLesson(scene: "murder1", prompt: "Keep the microphone over the speaker", control: .boom, opens: 2, camera: { c, _ in
            var c = c
            c.focalLength = 24
            // The whole table, and little air over the heads, so that there is room for a microphone.
            c.position = SIMD3(0, 1.35, 2.4)
            Operator.compose(&c, on: SIMD3(0, 1.2, -0.45), at: SIMD2(0.5, 0.25))
            return c
        }))
    )

    private static let soLevel: Lesson = .init(
        id: "so.level", role: "sound", title: "Leave room for the shout", principle: "Too quiet and hiss fills the gaps. Too loud and the shout tears. Set the whisper well above the noise and the loudest moment well below the ceiling.",
        steps: ["Raise the gain until the whisper clears the noise by 20 dB.", "Keep the shout 6 dB under the top.", "Use the limiter gently."],
        activity: .mix(MixLesson(prompt: "Set the recorder", controls: [
            .init(id: "gain", title: "Gain", range: 0...60, start: 58, unit: "dB"), .init(id: "distance", title: "Microphone distance", range: 0.3...2.5, start: 2.2, unit: "m"), .init(id: "limit", title: "Limiter", range: 0...12, start: 0, unit: "dB"),
        ], preview: .none, model: { v in
            let closer = -20 * log10(v[1] / 0.5), whisper = -78 + closer + v[0], shout = -42 + closer + v[0] - v[2], noise = -100 + v[0]
            return [.init(label: "Whisper over noise", value: whisper - noise, target: 20...60, unit: "dB"), .init(label: "Loudest peak", value: shout, target: -14...(-6), unit: "dBFS"), .init(label: "Limiting", value: v[2], target: 0...6, unit: "dB")]
        }, solution: [36, 0.55, 3]))
    )

    private static let sdMix: Lesson = .init(
        id: "sd.mix", role: "sounddesign", title: "The voice is king", principle: "Set dialogue first and build round it. Music and atmosphere get out of its way. If you notice the mix, it is wrong.",
        steps: ["Bring the voices to about −23 LUFS.", "Keep music at least 10 dB below them.", "Leave the room tone audible: silence is a hole."],
        activity: .mix(MixLesson(prompt: "Balance the scene", controls: [
            .init(id: "voice", title: "Voices", range: -30...12, start: -14, unit: "dB"), .init(id: "room", title: "Room tone", range: -40...12, start: 2, unit: "dB"), .init(id: "steps", title: "Foley", range: -40...12, start: 0, unit: "dB"), .init(id: "music", title: "Music", range: -40...12, start: 6, unit: "dB"),
        ], preview: .mix, model: { v in
            let voice = -23 + v[0], room = -38 + v[1], steps = -32 + v[2], music = -24 + v[3]
            return [.init(label: "Voices", value: voice, target: -25...(-21), unit: "LUFS"), .init(label: "Voice over music", value: voice - music, target: 10...22, unit: "dB"), .init(label: "Voice over room", value: voice - room, target: 14...30, unit: "dB"), .init(label: "Steps under voice", value: voice - steps, target: 5...16, unit: "dB")]
        }, solution: [0, 0, 0, -13]))
    )

    /// One lamp low beside the camera, and one from behind for the edge: dark trousers and black shoes need both.
    private static func lightTheFeet(_ state: inout StageState, _: People) {
        let way = SIMD3<Float>(0.8, 0.3, 0.35)
        for (id, name, place, stops) in [("feet.key", "Key", SIMD3<Float>(-0.6, 1.1, 3.4), 1.2), ("feet.edge", "Rim", SIMD3<Float>(1.95, 0.9, -1.5), 1.6)] {
            var lamp = FilmLight(id: id, name: name, fixture: "fresnel650", position: place, target: way, kelvin: 3400, beam: 50)
            lamp.dimmer = min(1, Gaffer.lux(stops: stops, camera: state.camera) / max(lamp.illuminance(at: Double(simd_distance(place, way))), 1e-3))
            state.lights.append(lamp)
        }
    }

    private static let foSteps: Lesson = .init(
        id: "fo.steps", role: "foley", title: "Walk for him", principle: "The microphone on set was aimed at the mouth, so the feet are silent. You put on his shoes and walk while he walks. Land with the heel, on the frame.",
        steps: ["Watch Bigelow’s feet.", "Tap on every footfall. He comes in, stops, and goes on.", "Find the rhythm, then stop when he stops."],
        activity: .cue(CueLesson(scene: "murder1", prompt: "Walk with Bigelow", button: "Step", moments: .footsteps("b"), tolerance: 0.2, sound: "step", dress: lightTheFeet))
    )

    private static let cmScore: Lesson = .init(
        id: "cm.score", role: "composer", title: "Say what they will not", principle: "Music that repeats the picture is wallpaper. Bigelow is calm and polite: let the music know what the captain does not know yet. Fewer notes, lower, slower, and never on top of a line.",
        steps: ["Slow the pulse below 76.", "Move towards minor and add a little tension.", "Thin it out so the words survive."],
        activity: .mix(MixLesson(prompt: "Score the scene at the police station", controls: [
            .init(id: "tempo", title: "Pulse", range: 50...140, start: 124, unit: "bpm"), .init(id: "minor", title: "Major to minor", range: 0...1, start: 0.1, unit: ""), .init(id: "tension", title: "Tension", range: 0...1, start: 0, unit: ""), .init(id: "density", title: "Notes", range: 0...1, start: 0.95, unit: ""),
        ], preview: .score, model: { v in
            let unease: Double = 45 * v[1] + 55 * v[2], hurry: Double = max(0, v[0] - 80) / 120
            let space: Double = 100 * (1 - v[3]) * (1 - hurry)
            return [.init(label: "Pulse", value: v[0], target: 50...76, unit: "bpm"), .init(label: "Unease", value: unease, target: 52...82, unit: "%"), .init(label: "Room for words", value: space, target: 55...88, unit: "%")]
        }, solution: [66, 0.9, 0.5, 0.3]))
    )
}
