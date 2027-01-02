import simd
import StageModel

/// Something that somebody on the set needs a hand with.
public struct FloorTask: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    /// Who asks for it.
    public let giver: String
    /// The job it belongs to.
    public let role: String
    /// What one says to get it.
    public let ask: String
    /// What it is about, for the call sheet.
    public let note: String
    public let symbol: String
    /// How it is done by whoever does it well, one thing after the other.
    public var steps: [String] { Self.steps[id] ?? [] }
    /// What whoever does it is called on the call sheet.
    public var job: String { id == "set.mixer" ? "Sound mixer" : CrewMember.all.first { $0.role == role }?.job ?? Role.named(role).title }
    /// It needs a hand for the feet and one for the eyes at the same time, which the remote of a television has not got.
    public var needsBothHands: Bool { ["set.boom", "set.frame", "set.lamp", "set.match", "set.looks", "set.direct", "set.inside", "set.finder"].contains(id) }

    /// What can be played.
    public static let ready: [FloorTask] = all.filter { SetDay.isReady($0.id) }

    private static let steps: [String: [String]] = [
        "set.act": [
            "Count your steps back from the mark. Then your feet find it, and you never look down.", "When the lamp is warm on your cheek, the lens sees your face.",
            "Do something to the other one with every line: beg, push, comfort. A feeling alone cannot be played.", "Listen. Your next line begins while they still speak.",
        ],
        "set.boom": [
            "In a room take the short microphone, and outside the long one in its fur.", "Stand where you reach both mouths, and where your pole does not hang in front of the key.",
            "Come down slowly until the operator sees you, and go up again by a hand. That is your edge.", "Be over the next one before they speak, and say it when a plane was in it.",
        ],
        "set.frame": [
            "First hear what the director wants to feel. Then choose the lens.", "Go nearer with your feet, and not with the lens.", "Eyes on the upper third, and room in front of them.",
            "When somebody walks, walk with them. When nobody moves, do not breathe.",
        ],
        "set.slate": [
            "Scene, shot, take. Write it before anybody asks for it.", "Wait for \"Rolling\". Say it aloud, and clap once.", "Clap softly beside a face, and properly in a wide shot.",
            "Out by the shortest way, and then stand like a lamp post.", "At the end of a take the board is held upside down.",
        ],
        "set.lamp": [
            "Ask what the light is for. Then from where, and only then with which lamp.", "Off and cold you carry it, with both hands on the stand.", "Go round the face, and never through the picture.",
            "First the height, then the beam, and the dimmer in the end.", "Read the meter at the face. And no stand without a sandbag.",
        ],
        "set.run": [
            "Listen first. Some say what a thing is called, and some only say what they want to do.", "Go to the tables, read what everything is called, and take the thing that does it.",
            "When the bell rings and the red lamp burns, the camera rolls. Get out of the picture and do not move until it rings again.", "In the end three people get something to drink. Remember who wants what.",
        ],
        "set.call": [
            "Walk round the set slowly. First look at the floor, then at the picture, and in the end only listen.", "Two things belong to the scene and stay where they are. Nora says which.",
            "Every stand gets a sandbag, every cable gets tape, and every actor gets a mark.", "The roll is always the same: last looks, first positions, quiet, sound, camera.",
        ],
        "set.match": [
            "Look at the photograph, then at the set, and at the photograph again. Your eye finds what jumps.", "First the people: which hand, which sleeve. Then what they have touched, and in the end what stands behind them.",
            "Put a thing down where its edge meets another edge in the photograph.", "What is right stays where it is. Never tidy up on a set.",
        ],
        "set.looks": [
            "Always in the same order: hair, skin, mouth, shoulders. Then nothing is forgotten.", "Powder takes the shine away, and too much of it looks like chalk. Two light touches are better than one heavy one.",
            "What belongs to somebody stays: a mole, a scar, a line. It was in the last picture as well.", "Talk calmly, and never about the scene or the time. They go to the camera with what you leave them.",
        ],
        "set.direct": [
            "Tell people what they want. Nobody can play a feeling.", "First a wide one, so that everybody knows where they are. Then a face for each of them.", "Stay on one side of the line between the two.",
            "In a take look at one thing only: do you believe them?", "After the last word count to three before you say \"Cut!\".",
        ],
        "set.focus": [
            "Measure to the eyes, and never to the nose.", "Whoever walks gets two marks on the ring: where they begin and where they stop.",
            "With an open iris and a long lens a few centimetres are sharp. Know how many before you roll.", "Look at the actor and not at the ring. Turn while they walk, and never after them.",
        ],
        "set.mixer": [
            "The small microphone goes on the breastbone, a hand below the chin, and is taped down so that no shirt rubs.", "Find a level for each of them first. One talks softly and one loudly, and both belong in the green.",
            "Read who is next and how they will say it, and have your hand there before they speak.", "Rather a little too low than too high: what has crackled is gone. And in the end ten seconds of nothing but the room.",
        ],
        "set.check": [
            "Everybody else looks at the actors. You look at the picture, from one corner to the other.", "Always in the same order: the eyes, the brightest place, the darkest, the edges. Then nothing is forgotten.",
            "Say one word at once, and explain it after the take.", "The card exists only once. Two copies, both compared with it, and only then may it be formatted.",
        ],
        "set.dolly": [
            "Two marks on the floor: where it begins, and where it stops.", "Rails lie level first, and then straight. Wedges do that, and never sandbags.",
            "Listen for the word with which it begins, and lean into the bar. Watch the actor and not the rail.", "One long breath from mark to mark. Stop with your weight before you are there, because she rolls on.",
        ],
        "set.finder": [
            "Look at what stands behind the faces, and not at the faces. The wall tells you where the camera was.", "First your feet: round them, and then nearer or further away. The lens comes last.",
            "The height is where the heads meet the room behind them.", "In the end look only at the four edges of the picture.",
        ],
        "set.inside": [
            "First ask what somebody should feel. Only then touch something.", "Change one thing at a time. Otherwise you never know what did it.", "Look at the film and at yours, one after the other. The difference is the lesson.",
            "There is more than one door to every feeling: a lamp, a lens, a height, a cut. Try the second one as well.",
        ],
    ]

    public static let all: [FloorTask] = [
        FloorTask(id: "set.act", title: "Play the scene", giver: "frank", role: "actor", ask: "I am ready for the scene.", note: "Find your mark, find the light, and mean it.", symbol: "theatermasks.fill"),
        FloorTask(id: "set.run", title: "Fetch and carry", giver: "nora", role: "ad", ask: "What can I bring?", note: "Know every thing by its name, and stand still when the red lamp burns.", symbol: "shippingbox.fill"),
        FloorTask(id: "set.slate", title: "Mark the take", giver: "mina", role: "clapper", ask: "May I do the slate?", note: "One clap, in the frame, in time, and out again.", symbol: "rectangle.portrait.on.rectangle.portrait.angled.fill"),
        FloorTask(id: "set.boom", title: "Hold the boom", giver: "leo", role: "sound", ask: "Can I hold the pole?", note: "Near the mouth and out of the picture.", symbol: "mic.fill"),
        FloorTask(id: "set.lamp", title: "Set the key", giver: "viktor", role: "gaffer", ask: "Shall I set a lamp?", note: "Carry it, aim it, dim it, and read the meter.", symbol: "lightbulb.fill"),
        FloorTask(id: "set.frame", title: "Hold the frame", giver: "bruno", role: "operator", ask: "Can I operate this one?", note: "The camera on your shoulder and two people who walk.", symbol: "video.fill"),
        FloorTask(id: "set.match", title: "Match the last take", giver: "anna", role: "script", ask: "Is everything where it was?", note: "Somebody moved things. You have a photograph.", symbol: "photo.on.rectangle.angled"),
        FloorTask(id: "set.call", title: "Get the set ready", giver: "nora", role: "ad", ask: "Shall I call the roll?", note: "Find what is wrong before the camera does, then call it.", symbol: "megaphone.fill"),
        FloorTask(id: "set.looks", title: "Last looks", giver: "helen", role: "makeup", ask: "Is there time for last looks?", note: "Thirty seconds, one powder puff, and skin that shines.", symbol: "sparkles"),
        FloorTask(id: "set.direct", title: "Direct the scene", giver: "frank", role: "director", ask: "May I direct one?", note: "Place the camera, give one note, and know when you have it.", symbol: "person.fill.viewfinder"),
        FloorTask(id: "set.inside", title: "Walk into the scene", giver: "frank", role: "director", ask: "May I walk into the scene?", note: "They play round you. Change light, camera and colour, and see why.", symbol: "slider.horizontal.3"),
        FloorTask(id: "set.focus", title: "Pull the focus", giver: "mina", role: "focus", ask: "May I pull focus?", note: "Measure with a tape, and hold two eyes sharp by hand.", symbol: "scope"),
        FloorTask(id: "set.mixer", title: "Mix the sound", giver: "leo", role: "sound", ask: "May I sit at the recorder?", note: "Hide the small microphones, and ride the fader while they play.", symbol: "slider.vertical.3"),
        FloorTask(id: "set.check", title: "Watch the picture", giver: "mina", role: "dit", ask: "May I sit at the monitor?", note: "Say at once what is wrong with the picture, and bring the card home safely.", symbol: "externaldrive.fill.badge.checkmark"),
        FloorTask(id: "set.dolly", title: "Push the dolly", giver: "bruno", role: "grip", ask: "Can I push the dolly?", note: "One long breath from mark to mark, and nobody notices it.", symbol: "arrow.up.and.line.horizontal.and.arrow.down"),
        FloorTask(id: "set.finder", title: "Find the shot", giver: "frank", role: "director", ask: "Where did the film camera stand?", note: "A picture of the film and an empty finder. Find its place, its height and its lens.", symbol: "viewfinder.circle.fill"),
    ]

    public static func named(_ id: String) -> FloorTask? { all.first { $0.id == id } }

    /// To walk about in a scene while it is played, and to change it.
    public static let inside = named("set.inside")!

    /// What there is to do on a set, in the order in which it is offered. Into a scene of a real film everybody wants to walk first.
    public static func offered(in story: Story) -> [FloorTask] { story.source == nil ? ready : [inside] + ready.filter { $0 != inside } }
    public static func tasks(of person: String) -> [FloorTask] { all.filter { $0.giver == person } }
}

/// A task while somebody is at it. It says what is wanted, watches the player and the crew, and knows when it is over.
public protocol FloorGame: Sendable {
    var task: FloorTask { get }
    /// Everybody and everything goes where the task needs them.
    mutating func begin(_ world: inout FloorWorld)
    /// One moment. `world.signals` holds what came to an end in it.
    mutating func step(_ dt: Float, _ world: inout FloorWorld)
    /// What a press would do in this task, right here.
    func prompts(_ world: FloorWorld) -> [FloorPrompt]
    /// Returns true when the task has taken care of it.
    mutating func act(_ act: FloorAct, on prompt: FloorPrompt?, _ world: inout FloorWorld) -> Bool
    /// The set is put in order again, however far the task has come.
    mutating func end(_ world: inout FloorWorld)
    var verdict: FloorVerdict? { get }
    /// Nobody chats in the middle of a take.
    var isBusy: Bool { get }
    /// The scene while it is played, and nil as long as nobody plays.
    var play: ScenePlay? { get }
    /// What can be watched on the monitor: the last take that somebody played to its end, or a whole scene.
    var footage: FloorPrint? { get }
    /// The player has to look through a lens right now, and nobody may take it away.
    var ownsFinder: Bool { get }
    /// Whom the player has to keep an eye on. The view leaves room for them.
    func interest(_ world: FloorWorld) -> String?
    /// What somebody who has done this job for years would do right now. The machine that plays in the tests goes by it, and so
    /// does whoever shows it to a beginner.
    func expert(_ world: FloorWorld) -> FloorMove
}

/// What two hands and two feet do in one moment.
public struct FloorMove: Sendable {
    public var act: FloorAct?
    /// What the hand is meant for, by the beginning of its name. Nobody presses before that is what is on offer.
    public var on: String?
    /// Which way over the floor, as for a walker. Nil leaves the feet alone.
    public var go: SIMD2<Float>?
    /// Where the eyes go: yaw and pitch, as for a camera.
    public var look: SIMD2<Float>?
    /// Which way the wheel turns.
    public var wheel = 0.0

    public init(_ act: FloorAct? = nil, on: String? = nil, go: SIMD2<Float>? = nil, look: SIMD2<Float>? = nil, wheel: Double = 0) {
        (self.act, self.on, self.go, self.look, self.wheel) = (act, on, go, look, wheel)
    }

    /// The one of the things on offer that has this name.
    static func press(_ id: String, _ world: FloorWorld) -> FloorMove { FloorMove(world.choices.firstIndex { $0.id == id }.map { .choose($0) }) }

    /// To a place over the floor, slower in the end. Nil when it is reached.
    static func step(to place: SIMD2<Float>, _ world: FloorWorld, within: Float = 0.07) -> SIMD2<Float>? {
        let gap = place - world.place, far = simd_length(gap)
        return far < within ? nil : gap / far * min(1, max(0.25, far / 0.6))
    }
}

public extension FloorGame {
    func prompts(_ world: FloorWorld) -> [FloorPrompt] { [] }
    mutating func act(_ act: FloorAct, on prompt: FloorPrompt?, _ world: inout FloorWorld) -> Bool { false }
    mutating func end(_ world: inout FloorWorld) {}
    var isBusy: Bool { false }
    var play: ScenePlay? { nil }
    var footage: FloorPrint? { nil }
    var ownsFinder: Bool { false }
    func interest(_ world: FloorWorld) -> String? { nil }
    func expert(_ world: FloorWorld) -> FloorMove { FloorMove() }
}

public extension ScriptScene {
    /// Every scene that one can walk into, in the order of the board.
    static let onSet: [ScriptScene] = Story.all.flatMap(\.scenes)

    /// Under the sky, for the colour of the strip.
    var isOutside: Bool { self.set.isOpenAirSet }
    var isAtNight: Bool { !(6 ... 18.5).contains(hour) }
}

public extension Progress {
    /// The player has worked on the walkable set before.
    var knowsTheSet: Bool { FloorTask.ready.contains { attempts($0.id) > 0 } }

    /// The next job on the set. First each of them once, every time on another set, and then whatever is still open anywhere.
    var nextOnSet: (scene: ScriptScene, task: FloorTask) {
        let scenes = ScriptScene.onSet, tasks = FloorTask.ready
        if let i = tasks.firstIndex(where: { !isPassed($0.id) }) { return (tasks[i] == .inside ? nextInside() : scenes[i % scenes.count], tasks[i]) }
        for turn in 0 ..< scenes.count {
            for (i, task) in tasks.enumerated() {
                let scene = scenes[(i + turn) % scenes.count]
                if !isPassed("\(task.id).\(scene.id)") { return (scene, task) }
            }
        }
        return (scenes[0], tasks[0])
    }

    /// The next scene of a real film to walk into, from the one where the player is just now. First those where nobody has been yet, and then the one with
    /// the fewest points.
    func nextInside(after id: String? = nil) -> ScriptScene {
        let all = Story.films.flatMap(\.scenes), start = all.firstIndex { $0.id == id }.map { $0 + 1 } ?? 0, round = all.indices.map { all[($0 + start) % all.count] }.filter { $0.id != id }
        func points(_ scene: ScriptScene) -> Int { best("\(FloorTask.inside.id).\(scene.id)") }
        return round.first { points($0) < Scoring.pass } ?? round.min { points($0) < points($1) } ?? all[0]
    }
}
