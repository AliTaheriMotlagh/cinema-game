import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// A scene that is played on the floor. Actors wait for a cue, say their lines and go to their marks by themselves. Where a
/// player has a part, they decide when to speak, what to do to the other one with a line, and where to stand.
public struct ScenePlay: Sendable {
    /// What came of one line.
    public struct Cue: Hashable, Sendable {
        public var beat: Int
        public var part: String
        public var verb: Emotion
        public var start: Double
        public var end: Double
        /// Seconds between the last word of the other one and the first of this line, and how long the page wants it to be.
        public var gap: Double
        public var wanted: Double
        public var isLive = false
    }

    /// How somebody came to a mark.
    public struct Arrival: Hashable, Sendable {
        public var mark: String
        public var miss: Double
        /// Whether they were there before their next line.
        public var isInTime: Bool
    }

    /// What was seen of the player ten times a second.
    struct Sample: Hashable, Sendable {
        var isSpeaking: Bool
        var isInFrame: Bool
        var isCovered: Bool
        var stops: Double?
    }

    public enum State: Hashable, Sendable { case playing, dried, over }

    public static let partner = "partner"
    /// Somebody of the company who has a part while the player does something else.
    public static func actor(_ part: String) -> String { "cast.\(part)" }
    /// A breath between two lines that nobody asked to be longer.
    static let breath = 0.45

    public let scene: ScriptScene
    /// The part of the player. Nil when the company plays alone.
    public let part: String?
    public let staging: Staging
    /// Who plays which part, by their names on the floor.
    private let people: [String: String]
    public private(set) var state = State.playing
    public private(set) var beat = 0
    public private(set) var cues: [Cue] = []
    public private(set) var arrivals: [Arrival] = []
    public private(set) var reading = Reading()
    /// Ways to say the next line, and the one that was chosen before it was time.
    public private(set) var ways: [Emotion] = []
    public private(set) var chosen: Emotion?
    /// Metres walked for no reason.
    public private(set) var wandered = 0.0
    private(set) var samples: [Sample] = []

    /// When the last thing was over, and how much silence is wanted after it.
    private var since: Double
    private var wanted = Self.breath
    private var isSaid = false
    private var opened: Double
    private var hasPrompted = false
    private var isLive = false
    private var target: (mark: Mark, seat: Seat?, began: Double)?
    private var still = 0.0
    /// Who stands with the back to the other one now, as the film has it.
    private var backs: Set<String> = []
    private var last: SIMD2<Float>
    private var due = 0.0
    private var turned = 0.0
    /// How long somebody of the company waits before a line, where it is not what the page wants. By beat.
    private let waits: [Int: Double]

    /// `reading` holds what a director has asked for: how each line of the company is to be played.
    public init(_ scene: ScriptScene, part: String?, people: [String: String], reading: Reading = Reading(), waits: [Int: Double] = [:], at time: Double, place: SIMD2<Float>) {
        self.scene = scene
        self.part = part
        self.people = people
        self.reading = reading
        self.waits = waits
        staging = .of(scene.id)
        since = time
        opened = time
        last = place
    }

    /// Who plays a part, and who plays the other one.
    public func who(_ part: String) -> String { people[part] ?? Self.partner }
    private func other(_ part: String) -> String? { people.first { $0.key != part }?.value }

    /// Somebody is in the middle of the line in hand.
    var isBeingSaid: Bool {
        guard isSaid, scene.beats.indices.contains(beat), case .line = scene.beats[beat].kind else { return false }
        return true
    }

    /// The next line of the player, when nobody else has one before it. While the other one speaks there is time to read it.
    public var nextLine: Int? {
        var i = isBeingSaid ? beat + 1 : beat
        while i < scene.beats.count {
            if case .line = scene.beats[i].kind { return scene.beats[i].part == part ? i : nil }
            i += 1
        }
        return nil
    }

    /// The other one has finished, and everybody waits for the player. While somebody still comes to them nobody does.
    public func isMyCue(at time: Double) -> Bool { state == .playing && nextLine != nil && !isBeingSaid && !isOnTheWay && time >= since }
    private var isOnTheWay: Bool {
        guard let next = nextLine, beat < next else { return false }
        return scene.beats[beat ..< next].contains { if case .walk = $0.kind { $0.part != part } else { false } }
    }

    /// The last thing in the script has been done, and the camera still rolls.
    public var isDone: Bool { !scene.beats.indices.contains(beat) }

    /// How long the page wants nobody to speak before the next line, and how long it has been.
    public var pause: Double { wanted }
    public func silence(at time: Double) -> Double { max(0, time - since) }

    public func words(_ beat: Int) -> String {
        guard scene.beats.indices.contains(beat), case let .line(text) = scene.beats[beat].kind else { return "" }
        return text.said
    }

    // MARK: What the player does

    /// Chooses how to say the next line. Too early, it is remembered and said on the cue.
    public mutating func choose(_ i: Int) {
        guard ways.indices.contains(i), nextLine != nil else { return }
        chosen = ways[i]
    }

    /// The player speaks into a microphone: the line begins now and ends when they stop.
    public mutating func speak(_ isOn: Bool, _ world: inout FloorWorld) {
        if isOn, let next = nextLine, isMyCue(at: world.time) {
            skip(to: next)
            chosen = scene.beats[next].emotion
            isLive = true
            say(&world)
        } else if !isOn {
            isLive = false
        }
    }

    private mutating func skip(to next: Int) {
        while beat < next {
            if case let .pause(seconds) = scene.beats[beat].kind { wanted += seconds }
            beat += 1
        }
    }

    // MARK: One moment

    public mutating func step(_ dt: Float, _ world: inout FloorWorld) {
        guard state == .playing else { return }
        let now = world.time
        watch(dt, &world)
        if isLive { world.floor.keepSpeaking(FloorWorld.player) }
        offer(&world)
        for _ in 0 ..< 8 where state == .playing {
            guard scene.beats.indices.contains(beat) else {
                // The camera stays on their faces a little longer than the words last.
                if now > since + 1.5 { state = .over }
                return
            }
            if !go(&world) { return }
        }
    }

    /// Plays the beat in hand. Returns true when it is over.
    private mutating func go(_ world: inout FloorWorld) -> Bool {
        let item = scene.beats[beat], isMine = item.part == part, now = world.time
        // A mask comes off where it does in the film.
        if !isSaid, let face = staging.acts[beat]?.wears { world.floor.change(who(item.part)) { $0.cast = Act.face(of: CastMember.named($0.cast).id, wearing: face) } }
        if !isSaid, let face = staging.acts[beat]?.gives, let other = other(item.part) { world.floor.change(other) { $0.cast = Act.face(of: CastMember.named($0.cast).id, wearing: face) } }
        switch item.kind {
        case .line where reading[beat].isCut && !isMine:
            // The words are gone, and a look stays in their place.
            if let listener = other(item.part) { world.floor.now(who(item.part), [.look(.actor(listener)), .feel(reading[beat].verb ?? item.emotion, 0.9)]) }
            wanted += Reading.look
            next(&world)
            return true
        case .line:
            if isSaid {
                guard !world.floor.isSpeaking(who(item.part)), !(isMine && isLive) else { return false }
                since = now
                wanted += reading[beat].hold
                next(&world)
                return true
            }
            if isMine {
                if chosen != nil, now >= since { say(&world); return false }
                return wait(&world)
            }
            guard now >= since + (waits[beat] ?? wanted) else { return false }
            chosen = reading[beat].verb
            say(&world)
            return false
        case let .pause(seconds):
            // Whoever is silent decides when it ends.
            wanted += seconds
            world.floor.now(who(item.part), [.feel(item.emotion, 0.9)])
            next(&world)
            return true
        case let .walk(name):
            guard let mark = world.manifest.mark(name) else { next(&world); return true }
            if !isSaid {
                isSaid = true
                send(item.part, to: mark, seat: world.seat(mark), &world)
                world.floor.now(who(item.part), [.feel(item.emotion, 0.8)])
            }
            if isMine {
                if target != nil { return now - opened > 14 ? dry() : false }
                // The silence before the way was theirs, and it is not asked for again on the mark.
                since = max(since, now - wanted)
            } else if let there = world.floor[who(item.part)], !there.isIdle, now - opened < 9 {
                return false
            } else {
                since = now
            }
            next(&world)
            return true
        case .lookAway:
            world.floor.now(who(item.part), [.look(.away), .feel(item.emotion, 0.8)])
            wanted += 0.5
            next(&world)
            return true
        }
    }

    private mutating func next(_ world: inout FloorWorld) {
        for name in scene.marks.keys.sorted() {
            guard let move = staging.move(of: name, after: beat), let mark = world.manifest.mark(move.mark) else { continue }
            send(name, to: mark, seat: move.seat.flatMap { id in world.plan.seats.first { $0.id == id } } ?? world.seat(mark), &world)
        }
        beat += 1
        isSaid = false
        opened = world.time
        hasPrompted = false
    }

    private mutating func dry() -> Bool {
        state = .dried
        return false
    }

    /// Everybody waits for the player's line. Somebody whispers it after a while, and after another while it is over.
    private mutating func wait(_ world: inout FloorWorld) -> Bool {
        let silence = world.time - max(since, opened) - max(0, wanted - Self.breath)
        if silence > 7, !hasPrompted {
            hasPrompted = true
            world.floor.tell("anna", [.say(words(beat), .neutral)])
        }
        return silence > 16 ? dry() : false
    }

    // MARK: Lines

    private mutating func say(_ world: inout FloorWorld) {
        let item = scene.beats[beat], verb = chosen ?? item.emotion, speaker = who(item.part)
        if item.part == part {
            reading[beat].verb = verb == item.emotion ? nil : verb
            settle(&world, isInTime: true)
        }
        let now = world.time
        cues.append(Cue(beat: beat, part: item.part, verb: verb, start: now, end: now, gap: now - since, wanted: wanted, isLive: isLive))
        world.floor.now(speaker, [.say(words(beat), verb, cue: beat)])
        if let listener = other(item.part), let there = world.floor[listener] {
            world.floor.now(speaker, [.look(.actor(listener))])
            if there.walker.speed < 0.2 { world.floor.now(listener, [.look(.actor(speaker)), .attend(listens(item.part))]) }
        }
        isSaid = true
        chosen = nil
        ways = []
        wanted = Self.breath
    }

    /// What somebody feels who has to listen: what they felt with their own last line.
    private func listens(_ speaker: String) -> Emotion { cues.last { $0.part != speaker }?.verb ?? scene.beats.first { $0.part != speaker }?.emotion ?? .neutral }

    /// The page suggests one way. Two others stand beside it: one that is near, and one that goes the other way.
    private mutating func offer(_ world: inout FloorWorld) {
        guard let next = nextLine else { ways = []; return }
        guard ways.isEmpty else { return }
        let page = scene.beats[next].emotion
        let others = Emotion.allCases.filter { $0 != page && $0 != .neutral || page == .neutral && $0 != page }
        let near = others.filter { abs($0.push - page.push) <= 0.45 }, far = others.filter { abs($0.push - page.push) > 0.75 }
        var all = [page, world.pick(near.isEmpty ? others : near)]
        all.append(world.pick(far.isEmpty ? others.filter { !all.contains($0) } : far))
        // In another order every time, or everybody would soon press the first button.
        for i in all.indices.reversed() where i > 0 { all.swapAt(i, Int(world.dice.next() % UInt64(i + 1))) }
        ways = all
    }

    // MARK: Marks

    private mutating func send(_ name: String, to mark: Mark, seat: Seat?, _ world: inout FloorWorld) {
        if name == part {
            settle(&world, isInTime: false)
            target = (mark, seat, world.time)
            still = 0
            return
        }
        let place = SIMD2(mark.position.x, mark.position.z), id = who(name)
        if staging.backs.contains(mark.id) { backs.insert(name) } else { backs.remove(name) }
        if let seat {
            world.floor.command(id, [.go(seat.front, pace: 0.75), .face(seat.facing), .sit(seat)])
        } else {
            // With the face to the other one, wherever they are on their way to.
            let there = other(name).flatMap { id in world.floor.destination(id) ?? world.floor[id]?.place }
            let facing = backs.contains(name) ? mark.facing : there.map { simd_distance(place, $0) > 0.3 ? Walker.angle(from: place, to: $0) : mark.facing } ?? mark.facing
            world.floor.command(id, [.go(place, pace: 0.75), .face(facing)])
        }
    }

    /// Where the player is wanted now, and a chair, if they are to sit down on one.
    public var wantedAt: (mark: Mark, seat: Seat?)? { target.map { ($0.mark, $0.seat) } }

    /// The way to a mark is over, one way or the other.
    private mutating func settle(_ world: inout FloorWorld, isInTime: Bool) {
        guard let goal = target else { return }
        let place = goal.seat.map { SIMD2($0.place.x, $0.place.z) } ?? SIMD2(goal.mark.position.x, goal.mark.position.z)
        let miss = goal.seat != nil && world.player?.walker.posture == .sitting ? 0 : Double(simd_distance(world.place, place))
        // With the first word on the way there it is not missed yet.
        if isInTime, miss > 0.5, world.time - goal.began < 2.5 { return }
        arrivals.append(Arrival(mark: goal.mark.id, miss: miss, isInTime: isInTime || miss < 0.6))
        target = nil
    }

    /// Whoever walks or sits down fills the silence, so the way there is not held against them. What counts is how soon they speak then.
    private mutating func arrive(_ world: inout FloorWorld) {
        settle(&world, isInTime: true)
        if nextLine != nil, !isBeingSaid { since = max(since, world.time - wanted) }
    }

    // MARK: Watching

    /// Feet and shoulders go after the eyes. An actor stops a little before that, on the side of the lens, so that it sees more of the face.
    private func turn(_ person: SetFloor.Person, to other: SetFloor.Person, _ world: inout FloorWorld) {
        guard person.isIdle, person.walker.posture == .standing, simd_distance(person.place, other.place) > 0.3 else { return }
        let to = Walker.angle(from: person.place, to: other.place), lens = Walker.angle(from: person.place, to: SIMD2(world.camera.position.x, world.camera.position.z))
        guard abs(Walker.difference(person.walker.facing, to)) > 0.75 else { return }
        world.floor.command(person.id, [.face(to + min(0.35, max(-0.35, Walker.difference(to, lens))))])
    }

    private mutating func watch(_ dt: Float, _ world: inout FloorWorld) {
        // Whoever has nothing to do turns to the other one, and so does a player while nobody touches the stick.
        if world.time > turned {
            turned = world.time + 0.6
            for (part, id) in people.sorted(by: { $0.key < $1.key }) where (id != FloorWorld.player || simd_length(world.lead.go) < 0.1) && !backs.contains(part) {
                if let person = world.floor[id], let other = other(part).flatMap({ world.floor[$0] }) { turn(person, to: other, &world) }
            }
        }
        guard let part, let me = world.player else { return }
        let partner = other(part) ?? Self.partner
        let gone = Double(simd_distance(me.place, last))
        last = me.place
        if let goal = target {
            let place = goal.seat.map { SIMD2($0.place.x, $0.place.z) } ?? SIMD2(goal.mark.position.x, goal.mark.position.z)
            if goal.seat != nil {
                if me.walker.posture == .sitting { arrive(&world) }
            } else {
                // Whoever is still getting up from a chair right beside the mark has not arrived there.
                still = me.walker.speed < 0.06 && me.walker.posture == .standing && !me.walker.isBusy && simd_distance(me.place, place) < 0.75 ? still + Double(dt) : 0
                if still > 0.35 { arrive(&world) }
            }
        } else if gone < 0.5 {
            wandered += gone
        }
        guard world.time >= due, let face = world.people[FloorWorld.player] else { return }
        due = world.time + 0.1
        let mine = face.framed(by: world.camera), theirs = world.people[partner]?.framed(by: world.camera)
        let isIn = mine.map { (0.02 ... 0.98).contains($0.eyes.x) && (0.02 ... 0.98).contains($0.eyes.y) } ?? false
        var isCovered = false
        if let mine, let theirs, theirs.distance < mine.distance - 0.2 {
            // A head is about two thirds as wide as it is high, and half a face is enough to read.
            let width = (theirs.headHeight * 0.33 + mine.headHeight * 0.1) / world.camera.aspect.rawValue
            isCovered = abs(theirs.eyes.x - mine.eyes.x) < width && theirs.headTop.y < mine.eyes.y && theirs.eyes.y + theirs.headHeight > mine.eyes.y
        }
        let light = [world.meters["player.left"], world.meters["player.right"], world.meters["player.front"]].compactMap { $0 }.map { FloorLight.stops($0, world.camera) }.max()
        samples.append(Sample(isSpeaking: world.floor.isSpeaking(FloorWorld.player), isInFrame: isIn, isCovered: isCovered, stops: light))
    }
}
