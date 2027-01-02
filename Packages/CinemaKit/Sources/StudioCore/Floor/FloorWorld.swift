import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// What a player can do on a set besides walking.
public enum FloorAct: Hashable, Sendable {
    /// The one button that does whatever makes sense here: talk, pick up, sit down, clap.
    case use
    /// Speaks to somebody, as when their face is tapped. Whoever stands too far away for that goes over to them first.
    case talk(String)
    /// One of the things on offer, from the top.
    case choose(Int)
    /// Something with the arms, by the name of the motion.
    case gesture(String)
    /// Eyes off the other one, and back.
    case lookAway(Bool)
    /// The button of the microphone goes down and comes up again.
    case speak(Bool)
    /// Goes there by the shortest way, as when somebody taps on the floor.
    case walk(SIMD2<Float>)
    /// Sees what the film camera sees, and back again.
    case finder
    /// One of the things on a desk that has more on it than answers, by its name.
    case pick(String)
    /// Enough of this.
    case leave
}

/// Something that a press would do right now.
public struct FloorPrompt: Hashable, Identifiable, Sendable {
    public var id: String
    /// What the hands do: "Talk", "Pick up".
    public var verb: String
    /// With whom, or with what.
    public var name: String
    /// Where the words float.
    public var place: SIMD3<Float>

    public init(_ id: String, _ verb: String, _ name: String = "", at place: SIMD3<Float>) {
        (self.id, self.verb, self.name, self.place) = (id, verb, name, place)
    }
}

/// One of the things on offer: an answer, or a way to say a line.
public struct FloorChoice: Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var detail: String?
    /// It is set like that already.
    public var isOn: Bool

    public init(_ id: String, _ title: String, _ detail: String? = nil, isOn: Bool = false) { (self.id, self.title, self.detail, self.isOn) = (id, title, detail, isOn) }
}

/// A place that somebody is wanted at.
public struct FloorGoal: Hashable, Sendable {
    public var place: SIMD3<Float>
    /// How near is near enough, in metres.
    public var radius: Float
    public var label: String

    public init(_ place: SIMD3<Float>, radius: Float = 0.5, _ label: String) { (self.place, self.radius, self.label) = (place, radius, label) }
}

/// A piece of coloured tape on the floor. Every actor has a colour, so that nobody stands on somebody else's.
public struct TapeMark: Hashable, Identifiable, Sendable {
    public enum Shape: String, Sendable { case tee, cross }

    public var id: String
    public var place: SIMD2<Float>
    public var facing: Float
    public var colour: String
    public var shape: Shape

    public init(_ id: String, at place: SIMD2<Float>, facing: Float, colour: String, shape: Shape = .tee) {
        (self.id, self.place, self.facing, self.colour, self.shape) = (id, place, facing, colour, shape)
    }
}

/// Something in somebody's hands.
public struct Held: Hashable, Sendable {
    public var exhibit: Exhibit
    /// Where it is, seen from the feet of whoever has it: left, up and ahead.
    public var place: SIMD3<Float>
    /// How far it is turned against them.
    public var turn: Float
    /// Where the hands are on it, seen from its middle.
    public var hands: [SIMD3<Float>]
    /// Which way the edges run that they close round.
    public var edge: SIMD3<Float>?
    /// When its clapper came down.
    var clapped: Double?

    public init(_ exhibit: Exhibit, at place: SIMD3<Float>, turn: Float = 0, hands: [SIMD3<Float>] = [], edge: SIMD3<Float>? = nil) {
        (self.exhibit, self.place, self.turn, self.hands, self.edge) = (exhibit, place, turn, hands, edge)
    }
}

/// A needle on a scale, for whoever has to hold something where it belongs.
public struct FloorGauge: Hashable, Identifiable, Sendable {
    public var id: String
    public var label: String
    /// From 0 to 1.
    public var value: Double
    /// Where it should stand.
    public var good: ClosedRange<Double>
    /// The value in the units of the trade.
    public var text: String

    public init(_ id: String, _ label: String, _ value: Double, good: ClosedRange<Double>, text: String = "") {
        (self.id, self.label, self.value, self.good, self.text) = (id, label, min(1, max(0, value)), good, text)
    }
}

/// Something that turns under a finger, a mouse wheel or two buttons.
public struct FloorWheel: Hashable, Sendable {
    public var label: String
    /// From 0 to 1.
    public var value: Double
    public var text: String
    /// What stands on it from one end to the other, where it clicks from one to the next.
    public var marks: [String]
    /// What somebody has written on it with a pencil, and where. Such a ring turns freely.
    public var chalk: [Chalk]

    public struct Chalk: Hashable, Sendable {
        public var name: String
        public var value: Double

        public init(_ name: String, at value: Double) { (self.name, self.value) = (name, value) }
    }

    /// Something heavy that comes after the hand, and where it is now.
    public var follower: Double?
    /// The fader of a recorder: a straight way, with the place of every voice on it.
    public var isFader: Bool

    public init(_ label: String, _ value: Double, text: String = "", marks: [String] = [], chalk: [Chalk] = [], follower: Double? = nil, isFader: Bool = false) {
        (self.label, self.value, self.text, self.marks, self.chalk, self.follower, self.isFader) = (label, min(1, max(0, value)), text, marks, chalk, follower, isFader)
    }
}

/// How well a task went, in the words of whoever gave it.
public struct FloorVerdict: Hashable, Sendable {
    public var score: Int
    /// What was looked at, how good it was from 0 to 1, and what there is to say about it.
    public var parts: [Part]
    /// Who says something about it, and what.
    public var by: String
    public var remark: String

    public struct Part: Hashable, Identifiable, Sendable {
        public var id: String { name }
        public var name: String
        public var share: Double
        public var note: String

        public init(_ name: String, _ share: Double, _ note: String) { (self.name, self.share, self.note) = (name, share, note) }
    }

    public init(parts: [Part], weights: [Double] = [], by: String, remark: String) {
        let weights = weights.count == parts.count ? weights : [Double](repeating: 1, count: parts.count)
        let total = max(weights.reduce(0, +), 1e-6)
        let sum = zip(parts, weights).reduce(0.0) { $0 + min(max($1.0.share, 0), 1) * $1.1 }
        score = Int((sum / total * 100).rounded())
        (self.parts, self.by, self.remark) = (parts, by, remark)
    }

    public var isPassed: Bool { score >= Scoring.pass }
}

/// Everything that is on a set and everything that happens there, without a picture and without a sound: the people, the
/// lamps, what stands about, and what somebody has to be told. Whoever shows it reads it after every moment.
public struct FloorWorld: Sendable {
    /// What a player hears and sees apart from the picture.
    public enum Happening: Hashable, Sendable {
        case footstep(at: SIMD3<Float>, isRunning: Bool, isPlayer: Bool)
        case speech(person: String, text: String, emotion: Emotion, cue: Int?)
        /// A line of the scene that is played round the player, from this second of it on, and the end of it.
        case line(part: String, beat: Int, from: Double)
        case hush(part: String)
        case noise(Noise, at: SIMD3<Float>?)
        /// Time passes while nobody looks.
        case blink
        /// A take is in the can and can be watched.
        case screening
        /// A task is over.
        case verdict(FloorVerdict, task: String)
        /// What came of one take, before anybody has decided what to do with it.
        case sheet(FloorVerdict)
        /// Something that needs a screen of its own: the mirror, the door.
        case request(String)
        /// The view turns there: radians as for a camera.
        case look(yaw: Float, pitch: Float)
    }

    public enum Noise: String, CaseIterable, Hashable, Sendable { case bell, bells, breaker, clap, radio, tape, lift, put, powder, shutter, thunder, plane, rustle, fridge, hammer, trolley, creak, crash, ring, tune }

    /// One thing after another, across everybody: how a set gets ready to roll.
    public enum Step: Sendable {
        /// Somebody has a line, and it is done when it is said.
        case line(String, String, Emotion = .neutral)
        /// Puts something at the end of somebody's list and goes on at once.
        case tell(String, [SetFloor.Order])
        /// Has somebody drop everything and do this.
        case command(String, [SetFloor.Order])
        case wait(Double)
        /// Waits until somebody has nothing left to do.
        case settled(String)
        case work(Bool)
        case red(Bool)
        case bell(isLong: Bool)
        case noise(Noise)
        case hold(String, Held?)
        /// The clapper in somebody's hands comes down.
        case clap(String)
        /// A lamp comes on, or goes out again.
        case lamp(FilmLight)
        case out(String)
        case blink
        case signal(String)
        /// Waits for the player: for the words that they say with a press, or, without words, for something that they do.
        case await (String, String)
    }

    /// Something that everybody waits for, because it is the player's turn.
    public struct Asked: Hashable, Sendable {
        public var id: String
        /// What the player says with a press, in the language of the game. Empty when they have to do something instead.
        public var words: String
        public var since: Double
        /// When somebody last said that they are waiting.
        var nagged: Double
    }

    /// What somebody has changed about the place itself, and how the film is printed.
    public struct Look: Hashable, Sendable {
        public var atmosphere: Atmosphere
        public var practicals: [String: PracticalSetting]
        public var grade: Grade
        /// Not only the film looks like that, but the whole world.
        public var isEverywhere = false
    }

    public let manifest: SetManifest
    public let plan: FloorPlan
    public var floor: SetFloor

    // What stands about
    public var things: [Exhibit]
    public internal(set) var held: [String: Held] = [:]
    public var camera: CameraState
    public var hasCamera = true
    /// What it rolls on, while somebody pushes it.
    public internal(set) var rails: Rails?
    /// Whoever has the camera in their hands.
    public internal(set) var operated: String?
    /// When whoever has it is told again where to put their feet.
    var attended = 0.0
    /// The next corner of a way that somebody goes sideways, with the camera on the shoulder.
    var corner: SIMD2<Float>?
    /// When the picture was last looked over for people who do not belong into it, and who left their place because of it.
    var cleared = 0.0
    var stoodAside: Set<String> = []
    var gaveWay = 0.0
    /// Since when the player wants to go somewhere and does not get on, and who has made room for them because of that.
    var stuck: Double?
    var madeRoom: Set<String> = []
    /// Every picture that the shot in hand will be, from its first beat to its last.
    var shot: [FilmFrame] = []
    /// Flags and boards that are not up for this picture, because they would be in it.
    var laidAside: Set<String> = []
    public var tape: [TapeMark] = []
    /// The microphone, while somebody holds it up.
    public var boom: Boom?

    // The scene of the film, when somebody walks about in it
    /// It is played round the player, again and again.
    public internal(set) var living: LivingScene?
    public internal(set) var look: Look?
    /// Whom the film does not see: whoever works here, and the one whose eyes it looks through.
    public internal(set) var unseen: Set<String> = []
    /// The film camera is somewhere where no camera has room, in somebody's head. Nobody sees it there.
    public internal(set) var isCameraHidden = false

    // What burns
    public var lamps: [FilmLight] = []
    public var isWorkLit = true
    public var isRedLit = false
    public var isRolling = false { didSet { floor.isRolling = isRolling } }
    /// Who is in the scene that is being shot, by their names on the floor.
    public internal(set) var inScene: [String] = []

    // What the player is told
    /// Somebody shows them right now how one walks here. Until they know, nobody asks them for anything.
    public var isTaught = false
    public var title = ""
    public var hint = ""
    public var goal: FloorGoal?
    public var choices: [FloorChoice] = []
    /// The line in a player's mouth, before it is said.
    public var line: String?
    /// The player looks through the film camera, or through a little finder of their own.
    public var isInFinder = false
    /// What a director's finder shows: a lens without a camera, held in front of the eye.
    public var finder: CameraState?
    /// Instruments in the player's hands: a needle, and where it should stand.
    public var gauges: [FloorGauge] = []
    /// What stood about when the last take was shot, for whoever has a photograph of it.
    public var photograph: [Exhibit]?
    /// The photograph is before the eye, and not the set as it is now.
    public var isPhotoUp = false
    /// Something that stands on the set while a hand still moves it.
    public var handled: Exhibit?
    /// The picture of the film camera is shown beside the view, as on the little monitor that somebody has on their belt.
    public var isFeedWanted = false
    /// It stays there while somebody looks through a finder of their own, to compare the two.
    public var isFeedBeside = false
    /// Where the player hears from when they wear headphones: the end of a microphone.
    public var ears: SIMD3<Float>?
    /// What their hand on a fader does to the voices that they hear, in decibels.
    public var mix: Double?
    /// What a wheel under the finger turns right now: a lens, a dimmer, the length of a pole.
    public var wheel: FloorWheel?
    public internal(set) var asked: Asked?
    /// How long everybody waited for each word of the player, in seconds.
    public internal(set) var waits: [String: Double] = [:]
    private var given: Set<String> = []

    // What the player does
    /// Which way they look: radians as for a camera.
    public var yaw: Float = 0
    public var pitch: Float = 0
    public var lead = Walker.Wish()
    /// How far the wheel was turned in this moment: 1 is all of its way.
    public var turned: Double = 0
    /// The player keeps facing this way and steps sideways, as whoever has something long or heavy in their hands. Nil while
    /// they walk as they like.
    public var bound: Float?
    /// How much of a walk is left with it.
    public var burden: Float = 1

    // What came of it
    public internal(set) var poses: [String: BodyPose] = [:]
    public internal(set) var people: People = [:]
    public var happenings: [Happening] = []
    public internal(set) var signals: [String] = []
    /// What the light meters read on faces, by the names in `StageReading.meterRequests`. Whoever draws the picture fills it in.
    public var meters: [String: MeterResult] = [:]

    var script: [Step] = []
    private var began: Double?
    private var saying = 0
    private var speaksAside = false
    var dice: Dice

    public static let player = "player"

    public init(manifest: SetManifest, plan: FloorPlan, floor: SetFloor, seed: UInt64 = 1) {
        self.manifest = manifest
        self.plan = plan
        self.floor = floor
        things = plan.equipment
        camera = CameraState(position: plan.camera, focalLength: 35)
        dice = Dice(seed: seed)
    }

    public var time: Double { floor.time }
    public var player: SetFloor.Person? { floor[Self.player] }
    public var place: SIMD2<Float> { player?.place ?? .zero }

    /// Whatever a player looks through: their own finder, or the film camera.
    public var glass: CameraState { finder ?? camera }

    /// How far it is from the player to a place, over the floor.
    public func distance(to place: SIMD3<Float>) -> Float { simd_distance(self.place, SIMD2(place.x, place.z)) }
    public func distance(to person: String) -> Float { floor[person].map { simd_distance($0.place, place) } ?? .infinity }

    /// A height over the floor at a place.
    public func over(_ place: SIMD2<Float>, _ height: Float = 0) -> SIMD3<Float> { SIMD3(place.x, floor.ground.height(at: place) + height, place.y) }

    public mutating func pick<T>(_ all: [T]) -> T { all[Int(dice.next() % UInt64(all.count))] }

    // MARK: One thing after another

    /// Puts steps at the end of what is going on.
    public mutating func perform(_ steps: [Step]) { script += steps }
    public var isPerforming: Bool { !script.isEmpty }
    /// Whatever was going on stops here.
    public mutating func stopPerforming() {
        script = []
        began = nil
        asked = nil
    }

    private mutating func runScript() {
        for _ in 0 ..< 24 {
            guard let step = script.first else { return }
            let isNew = began == nil, since = floor.time - (began ?? floor.time)
            began = began ?? floor.time
            switch step {
            case let .line(person, text, emotion):
                // Whoever has the camera on the shoulder gets a new order at every step, so they speak beside them. And
                // somebody who is on the way somewhere can talk while they walk.
                if isNew {
                    saying += 1
                    speaksAside = person == operated || floor.isOnTheWay(person) && !floor.isSpeaking(person)
                    floor.tell(person, speaksAside ? [] : [.say(text, emotion), .signal("said.\(saying)")])
                    if speaksAside { floor.now(person, [.say(text, emotion)]) }
                }
                // Somebody who was called away in the middle of a word does not hold up everybody else.
                let longest: Double = LipSync.estimatedDuration(text, pace: 0.8) * 1.8 + 6
                let isSaid = speaksAside ? since > 0.3 && !floor.isSpeaking(person) : signals.contains("said.\(saying)")
                if !isSaid, since < longest, floor.index(of: person) != nil { return }
            case let .tell(person, orders): floor.tell(person, orders)
            case let .command(person, orders): floor.command(person, orders)
            case let .wait(seconds): if since < seconds { return }
            case let .settled(person): if let there = floor[person], !there.isIdle, since < 14 { return }
            case let .work(isOn):
                if isWorkLit != isOn { noise(.breaker, at: plan.power) }
                isWorkLit = isOn
            case let .red(isOn): isRedLit = isOn
            case let .bell(isLong): noise(isLong ? .bell : .bells, at: plan.bell)
            case let .noise(sound): noise(sound)
            case let .hold(person, thing): hold(person, thing)
            case let .clap(person):
                held[person]?.clapped = floor.time
                noise(.clap, at: floor[person].map { over($0.place, 1.4) })
            case let .lamp(lamp): light(lamp)
            case let .out(id): lamps.removeAll { $0.id == id }
            case .blink: happenings.append(.blink)
            case let .signal(name): signals.append(name)
            case let .await(id, words):
                if isNew {
                    given.remove(id)
                    asked = Asked(id: id, words: words, since: time, nagged: time)
                }
                guard given.contains(id) else { return nag() }
                if floor.isSpeaking(Self.player) { return }
            }
            script.removeFirst()
            began = nil
        }
    }

    /// The player says or does what everybody waits for.
    mutating func give(_ id: String) {
        guard let asked, asked.id == id else { return }
        self.asked = nil
        given.insert(id)
        waits[id] = time - asked.since
        if !asked.words.isEmpty { floor.now(Self.player, [.say(asked.words)]) }
    }

    private static let reminders = ["We are waiting for you.", "Whenever you are ready.", "Everybody waits. It is your turn."]

    /// Whoever keeps the time does not wait for ever.
    private mutating func nag() {
        guard var now = asked, time - now.nagged > (now.words.isEmpty ? 14 : 6) else { return }
        now.nagged = time
        asked = now
        guard floor["nora"] != nil, !floor.isSpeaking("nora") else { return }
        floor.now("nora", [.say(pick(Self.reminders).said, .neutral)])
    }

    /// Switches a lamp on that stands there already, or puts it up.
    public mutating func light(_ lamp: FilmLight) {
        var lamp = lamp
        lamp.isOn = true
        if let i = lamps.firstIndex(where: { $0.id == lamp.id }) { lamps[i] = lamp } else { lamps.append(lamp) }
        noise(.breaker, at: lamp.position)
    }

    public mutating func noise(_ sound: Noise, at place: SIMD3<Float>? = nil) { happenings.append(.noise(sound, at: place)) }

    // MARK: Hands

    /// Gives somebody something to hold, or takes it away again.
    public mutating func hold(_ person: String, _ thing: Held?) {
        held[person] = thing
        guard let thing else {
            floor.now(person, [.grasp(.left, nil), .grasp(.right, nil)])
            return
        }
        let turn = simd_quatf(angle: thing.turn, axis: SIMD3(0, 1, 0))
        let grips = thing.hands.map { thing.place + turn.act($0) }, edge = thing.edge.map(turn.act)
        if let left = grips.first { floor.now(person, [.grasp(.left, left, along: edge)]) }
        if grips.count > 1 { floor.now(person, [.grasp(.right, grips[1], along: edge)]) }
    }

    /// Everything that stands about, or that stood about where somebody looks at the photograph.
    public var shown: [Exhibit] { isInFinder && isPhotoUp ? photograph ?? things : things }

    /// Everything in somebody's hands, where it is right now.
    public var carried: [Exhibit] {
        (isInFinder && isPhotoUp ? nil : handled).map { [$0] + inHands } ?? inHands
    }

    private var inHands: [Exhibit] {
        held.sorted { $0.key < $1.key }.compactMap { id, thing in
            guard let person = floor[id] else { return nil }
            var out = thing.exhibit
            let turn = simd_quatf(angle: person.walker.facing, axis: SIMD3(0, 1, 0))
            // It hangs from the chest, so it goes up and down with whoever walks.
            var bob: Float = 0
            if let chest = people[id]?.chest, person.walker.posture == .standing { bob = min(max(chest.y - person.walker.position.y - 1.24, -0.06), 0.06) }
            out.position = person.walker.position + turn.act(thing.place) + SIMD3(0, bob, 0)
            out.turn = person.walker.facing + thing.turn
            if let clapped = thing.clapped { out.moves["clap"] = Float(min(1, max(0, (floor.time - clapped) / 0.06))) }
            return out
        }
    }

    /// The air that the lamps take up, for the eye behind the player: in the middle of a softbox one sees nothing but cloth.
    public var bulks: [SIMD4<Float>] {
        lamps.map { lamp in
            let kind = Fixture.named(lamp.fixture)
            return SIMD4(lamp.position, Float(max(kind.width, kind.height)) / 2 + 0.14)
        }
    }

    /// The set as it burns right now, for whoever draws it: the lamps that are up, the lights of the hall, the camera where it stands.
    public func state(like film: StageState) -> StageState {
        var out = film
        out.set = manifest.id
        out.camera = isInFinder ? glass : camera
        out.lights = lamps
        out.grip = film.grip.filter { !laidAside.contains($0.id) }
        if let look { (out.atmosphere, out.practicals) = (look.atmosphere, look.practicals) }
        // Outside, and on a stage without a hall, somebody puts a lantern up, so that nobody falls over a cable in the dark.
        let isSunny = ["desert", "yard", "roof", "florist"].contains(manifest.id) && (6.8 ... 17.6).contains(out.atmosphere.hour)
        if isWorkLit, manifest.hall == nil, !isSunny { out.lights += plan.work }
        // Whoever works here is drawn as somebody who works here, and not as the cast of a scene.
        out.actors = living?.actors ?? []
        // The wall on wheels stands at the side, unless the camera is in the room and looks at the place where it belongs.
        out.struck = isInFinder && looksOut ? film.struck : film.struck.union(FloorPlan.struck(manifest))
        for lamp in manifest.hall?.work ?? [] { out.practicals[lamp] = PracticalSetting(isOn: isWorkLit) }
        if let red = manifest.hall?.red { out.practicals[red] = PracticalSetting(isOn: isRedLit) }
        return out
    }

    /// What stands on the monitors of the set: the film camera's own picture, with the walls that belong into it.
    public func monitor(like film: StageState) -> (camera: CameraState, struck: Set<String>)? {
        guard hasCamera else { return nil }
        return (camera, looksOut(camera) ? film.struck : film.struck.union(FloorPlan.struck(manifest)))
    }

    /// The faces that somebody has come for who walks about in a scene.
    public var watched: [SIMD3<Float>] { living == nil ? [] : inScene.sorted().compactMap { people[$0]?.eyes } }

    /// How far the eye of somebody who walks about opens in the dark. Under the sky it stops early, because night is night. Whoever has brought the
    /// night into a scene still wants to see what they have done.
    public var darkest: Float { manifest.hall != nil ? 0.12 : look == nil ? 4 : 0.5 }

    /// Whose light matters: the player and whoever plays with them. Nobody reads a meter on the coffee.
    public var meterRequests: [MeterRequest] { StageReading.meterRequests(people.filter { inScene.isEmpty ? $0.key == Self.player : inScene.contains($0.key) }) }

    /// The camera stands inside the room and sees where the fourth wall would be.
    public var looksOut: Bool { looksOut(isInFinder ? glass : camera) }

    func looksOut(_ camera: CameraState) -> Bool {
        guard let hall = manifest.hall else { return false }
        return camera.position.z < hall.roomHigh.z && camera.forward.z > -0.35
    }

    /// The chair that belongs to a mark on which somebody sits.
    func seat(_ mark: Mark) -> Seat? { mark.posture == .sit ? plan.seats.first { $0.id == mark.id } : nil }

    /// The tape as something that lies on the floor.
    public var marks: [Exhibit] {
        tape.map { mark in
            let model = ["red", "blue", "yellow", "green", "orange"].contains(mark.colour) ? mark.colour : "red"
            return Exhibit(id: "tape.\(mark.id)", item: "tape", model: model, position: over(mark.place, 0.002), turn: mark.facing)
        }
    }

    // MARK: One moment

    /// Whatever stands in the way of a body and is not built in, without the camera.
    private var equipment: [Walker.Obstacle] {
        var out = things.compactMap { thing -> Walker.Obstacle? in FloorPlan.footprint(of: thing).map { .init(at: SIMD2(thing.position.x, thing.position.z), radius: $0) } }
        // In a scene that is played round somebody the lamps go where they are wanted, and nobody has to climb over them.
        if let rails { for off in [Float(-0.36), 0, 0.36] { let at = rails.place(off); out.append(.init(at: SIMD2(at.x, at.z), radius: Rails.side)) } }
        for lamp in (living == nil ? lamps : []) + plan.work where lamp.position.y > 0.6 && !lamp.id.hasPrefix("hand.") { out.append(.init(at: SIMD2(lamp.position.x, lamp.position.z), radius: 0.16)) }
        return out
    }

    private var obstacles: [Walker.Obstacle] {
        var out = equipment
        // The ones in the scene do not make room for anybody. Its camera is somewhere else after every cut, and stands in nobody's way.
        for actor in living?.actors ?? [] { if let body = people[actor.id] { out.append(.init(at: SIMD2(body.hips.x, body.hips.z), radius: 0.2)) } }
        if hasCamera, operated == nil, living == nil { out.append(.init(at: SIMD2(camera.position.x, camera.position.z), radius: 0.3)) }
        return out
    }

    /// Lamps, carts and stands leave room there for somebody who brings the camera.
    func isOpen(_ place: SIMD2<Float>, radius: Float = 0.26) -> Bool { floor.ground.isFree(place, radius: radius) && !equipment.contains { thing in simd_distance(thing.at, place) < thing.radius + radius } }

    /// There is a way from here to there on which nobody has to move a lamp, or one of the others.
    func reaches(_ place: SIMD2<Float>, from start: SIMD2<Float>? = nil, others: [Walker.Obstacle] = [], radius: Float = Ground.shoulder) -> Bool {
        floor.ground.path(from: start ?? self.place, to: place, radius: radius, round: equipment + others) != nil
    }

    /// The corners of the way there, or nil where no way leads.
    func walk(to place: SIMD2<Float>, from start: SIMD2<Float>) -> [SIMD2<Float>]? { floor.ground.path(from: start, to: place, round: equipment) }

    /// Which way the player walks to get there, round whatever stands about. Nil when they are there.
    func stepping(to place: SIMD2<Float>, within: Float = 0.1) -> SIMD2<Float>? {
        FloorMove.step(to: place, self, within: within).flatMap { straight in
            guard let corner = floor.nextCorner(FloorWorld.player, to: place), simd_distance(corner, place) > 0.05 else { return straight }
            return FloorMove.step(to: corner, self, within: 0.02) ?? straight
        }
    }

    /// How long the way on foot is to each of these places, or nil where no way leads.
    func walks(to places: [SIMD2<Float>], from start: SIMD2<Float>) -> [Float?] { floor.ground.walks(from: start, to: places, round: equipment) }

    /// Where somebody stands who reaches for a thing at this place: on the side from which they come if there is room for their
    /// feet, or else round the thing, but never where no way leads. `others` will stand there too.
    func feet(at place: SIMD2<Float>, from side: SIMD2<Float>, reach: Float = 0.8, others: [Walker.Obstacle] = []) -> SIMD2<Float> {
        let gap = side - place, ahead = atan2(gap.x, gap.y), around = equipment + others
        for turn in [Float(0), 0.35, -0.35, 0.7, -0.7, 1.05, -1.05, 1.4, -1.4, 1.8, -1.8, 2.3, -2.3, .pi] {
            let spot = place + SIMD2(sin(ahead + turn), cos(ahead + turn)) * reach
            guard isClear(spot, radius: Ground.shoulder), !others.contains(where: { simd_distance($0.at, spot) < $0.radius + Ground.shoulder }) else { continue }
            if floor.ground.path(from: side, to: spot, round: around) != nil { return spot }
        }
        return floor.ground.nearest(place)
    }

    /// How far away something is for a hand: in metres, and further when one would have to turn round for it.
    func effort(to place: SIMD3<Float>) -> Float {
        guard let me = player else { return .infinity }
        let gap = SIMD2<Float>(place.x, place.z) - me.place, length = simd_length(gap)
        guard length > 0.25 else { return length }
        return length + (1 - simd_dot(gap / length, me.walker.ahead)) * 0.55
    }

    /// Nothing is offered that takes more than that.
    static let arm: Float = 2.1

    /// Somebody has room for their feet there, between all the things that stand about.
    func isClear(_ place: SIMD2<Float>, radius: Float = 0.26) -> Bool {
        floor.ground.isFree(place, radius: radius) && !obstacles.contains { thing in simd_distance(thing.at, place) < thing.radius + radius }
    }

    mutating func step(_ dt: Float) {
        signals = []
        floor.obstacles = obstacles
        floor.belongings = [:]
        if hasCamera, let operated { floor.belongings[operated] = .init(at: SIMD2(camera.position.x, camera.position.z), radius: CameraMount(camera).isCarried ? 0.16 : 0.3) }
        var wish = lead
        if let bound {
            wish.face = bound
            (wish.isBound, wish.isRunning) = (true, false)
        }
        wish.go *= burden
        makeRoom()
        for event in floor.step(dt, player: Self.player, lead: wish) {
            switch event {
            case let .footstep(person, at, isRunning): happenings.append(.footstep(at: at, isRunning: isRunning, isPlayer: person == Self.player))
            case let .speech(person, text, emotion, cue): happenings.append(.speech(person: person, text: text, emotion: emotion, cue: cue))
            case let .signal(name, _): signals.append(name)
            }
        }
        runScript()
    }

    /// Bodies and faces as they are now.
    mutating func pose() {
        let states = floor.people.map(\.state), cast = living?.actors ?? []
        poses = floor.troupe.poses(states, performance: floor.performance, time: floor.time)
        if let living { poses.merge(floor.troupe.poses(cast, performance: living.play, time: living.time)) { _, new in new } }
        var out: People = [:]
        for state in states + cast { if let pose = poses[state.id], let rig = floor.troupe.rigs[state.cast] { out[state.id] = rig.landmarks(pose) } }
        people = out
    }
}
