import FilmScience
import Foundation
import simd
import StageModel

/// A chair, or whatever else somebody sits on.
public struct Seat: Identifiable, Hashable, Sendable {
    public var id: String
    /// Where the feet of the body are when it sits. Above the floor on a high seat, below it on a low one.
    public var place: SIMD3<Float>
    /// Which way one looks from it.
    public var facing: Float
    /// Where to stand before one sits down: in front of it, or beside it when a table is in the way.
    public var front: SIMD2<Float>

    public init(_ id: String, _ place: SIMD3<Float>, facing: Float, from side: SIMD2<Float>? = nil) {
        self.id = id
        self.place = place
        self.facing = facing
        front = side ?? SIMD2(place.x + sin(facing) * 0.5, place.z + cos(facing) * 0.5)
    }
}

/// A film set at work, seen from the floor: everybody who is on it, what each of them is doing, and one person whom a player
/// leads. It knows nothing about pictures and sound. It says what happened, and somebody else shows it.
public struct SetFloor: Sendable {
    /// One thing after the other: that is how anybody gets anything done.
    public enum Order: Hashable, Sendable {
        /// Goes there by the shortest way round everything that stands about. 1 is a brisk walk.
        case go(SIMD2<Float>, pace: Float = 0.85)
        case face(Float)
        /// Steps there without turning away from what is in front, as whoever has a camera on the shoulder.
        case shift(SIMD2<Float>, facing: Float)
        case sit(Seat)
        case stand
        case wait(Double)
        /// Goes on with a motion until something else comes. Nil goes back to standing about.
        case keep(String?)
        /// A motion of the arms and the head on top of everything else. The next order starts at once.
        case gesture(String, Double)
        case grasp(ActorTrack.Grasp.Hand, SIMD3<Float>?, along: SIMD3<Float>? = nil)
        case look(ActorTrack.Gaze.Target)
        case feel(Emotion, Float = 1)
        /// Listens to somebody, as people do who have something at stake.
        case attend(Emotion)
        /// Says something, and is done when it is said. The number is that of the cue in a script, so that sound and picture can be matched later.
        case say(String, Emotion = .neutral, cue: Int? = nil)
        /// Tells whoever runs the game that it has come this far.
        case signal(String)

        fileprivate var needsLegs: Bool {
            switch self {
            case .go, .shift, .face, .sit, .stand: true
            default: false
            }
        }
    }

    /// What happened in one moment.
    public enum Event: Hashable, Sendable {
        case footstep(person: String, at: SIMD3<Float>, isRunning: Bool)
        case speech(person: String, text: String, emotion: Emotion, cue: Int?)
        case signal(String, from: String)
    }

    public struct Person: Identifiable, Sendable {
        /// The part in a scene, the name of a crew member, or "player".
        public let id: String
        /// Whose body it is.
        public internal(set) var cast: String
        public let isFemale: Bool
        public internal(set) var walker: Walker
        public internal(set) var track: ActorTrack
        public var wardrobe = RGB.one
        public var powder = 0.3
        public internal(set) var orders: [Order] = []
        /// Where they stand and which way they look when nobody needs them.
        public var home: (place: SIMD2<Float>, facing: Float)?
        /// What the body does by itself now and then.
        public var habits: [String] = []

        /// The corners of the way they are on.
        fileprivate var route: [SIMD2<Float>] = []
        /// That way leads past things that leave no room for their shoulders.
        fileprivate var isNarrow = false
        /// Everything is blocked: they stand and wait, and look again at this time.
        fileprivate var looksAgain: Double?
        /// When the order in hand was begun, and nil before that.
        fileprivate var began: Double?
        fileprivate var restless: Double
        /// What they are doing is only a habit, and gives way to anything else.
        fileprivate var isDawdling = false
        /// How much of the way was left when they last got on, and when that was. Swinging to and fro before a gap is not getting on.
        fileprivate var left: Float = .infinity
        fileprivate var lastMoved: Double = 0
        /// Seconds for which they have pushed against something and got nowhere, one at most.
        fileprivate var pushes: Float = 0
        /// How much narrower they have made themselves to get past it, in metres.
        fileprivate var slim: Float = 0
        fileprivate var dice: Dice
        /// Where they stood before they sat down.
        fileprivate var front: SIMD2<Float>?

        public var place: SIMD2<Float> { walker.place }
        /// Nothing left to do, and standing or sitting quietly.
        public var isIdle: Bool { (orders.isEmpty || isDawdling) && !walker.isBusy }
        public var isSpeaking: Bool { track.lines.last.map { $0.time + $0.duration > (track.path?.last?.time ?? 0) } ?? false }

        fileprivate mutating func step(_ wish: Walker.Wish, at time: Double, dt: Float, ground: Ground, others: [Walker.Obstacle], troupe: Troupe) -> Int {
            walker.step(wish, at: time, dt: dt, ground: ground, others: others, troupe: troupe, into: &track)
        }

        /// Nobody stands for ever in front of a gap that is a little too narrow for their shoulders. After a moment they turn
        /// sideways and squeeze past, and once they are through they have their shoulders back. Whoever has seen from afar that
        /// it is narrow turns before they are there.
        fileprivate mutating func squeeze(_ wish: Walker.Wish, past others: [Walker.Obstacle], _ dt: Float) {
            let isWalking = simd_length(wish.go) > 0.15, isPushing = isWalking && walker.speed < 0.12
            pushes = min(1, max(0, pushes + (isPushing ? dt : -dt)))
            if isWalking, isNarrow, others.contains(where: { simd_distance($0.at, place) < $0.radius + Ground.shoulder + 0.25 }) {
                slim = min(slim + dt * 0.9, Self.slimmest)
            } else if isPushing, pushes >= 1 {
                slim = min(slim + dt * 0.25, Self.slimmest)
            } else if slim > 0, pushes == 0, !others.contains(where: { simd_distance($0.at, place) < $0.radius + Ground.shoulder - 0.01 }) {
                slim = 0
            }
        }

        /// Sideways, with the belly in.
        fileprivate static let slimmest: Float = 0.4

        fileprivate mutating func sit(on seat: Seat, at time: Double, troupe: Troupe) {
            front = seat.front
            walker.sit(on: seat.place, facing: seat.facing, at: time, troupe: troupe, into: &track)
        }

        /// Up from the chair, and back to where they came from when a table leaves no room before it.
        fileprivate mutating func standUp(at time: Double, ground: Ground, troupe: Troupe) {
            let before = place + SIMD2(sin(walker.facing), cos(walker.facing)) * 0.4
            walker.standUp(at: time, to: ground.isFree(before, radius: 0.15) ? nil : front, troupe: troupe, into: &track)
        }

        fileprivate mutating func ride(to place: SIMD3<Float>?, facing: Float, dt: Float) { walker.ride(to: place, facing: facing, dt: dt, into: &track) }

        /// How they look to the renderer.
        public var state: ActorState {
            ActorState(id: id, cast: cast, position: walker.position, facing: walker.facing, posture: walker.posture == .sitting ? .sit : .stand, wardrobe: wardrobe, powder: powder)
        }
    }

    public let ground: Ground
    public let troupe: Troupe
    public private(set) var time = 0.0
    public private(set) var people: [Person] = []
    /// Lamps on stands, the camera, a cart: whatever nobody walks through. It may change at any time.
    public var obstacles: [Walker.Obstacle] = []
    /// What somebody has in their hands and everybody else walks round, by the name of whoever has it.
    public var belongings: [String: Walker.Obstacle] = [:]
    /// A take is running. Whoever has no order stands still, and nobody scratches their head.
    public var isRolling = false
    /// From here on nothing is forgotten, because somebody is being filmed.
    public var remembersFrom: Double?
    /// What was said between two moments.
    private var uttered: [Event] = []

    public init(ground: Ground, troupe: Troupe) {
        self.ground = ground
        self.troupe = troupe
    }

    // MARK: Who is here

    @discardableResult
    public mutating func add(_ id: String, cast: String, isFemale: Bool, at place: SIMD2<Float>, facing: Float, habits: [String] = [], manner: String? = nil) -> Int {
        let free = ground.nearest(place), position = SIMD3(free.x, ground.height(at: free), free.y)
        var walker = Walker(at: position, facing: facing, isFemale: isFemale)
        walker.manner = manner
        var track = ActorTrack(start: position, facing: facing, posture: .stand, isFemale: isFemale)
        track.manner = manner
        track.treads = ground.treads.isEmpty ? nil : ground.treads
        // A name always has the same number, so everybody is always restless in their own way.
        let seed = id.unicodeScalars.reduce(UInt64(7)) { $0 &* 31 &+ UInt64($1.value) }
        track.clips = [.init(time: time, clip: Self.standing(.neutral, isFemale, Int(seed % 2)), offset: Double(seed % 70) / 10)]
        track.moods = [.init(time: time, emotion: .neutral, strength: 0.7)]
        track.path = [.init(time: time, position: position, facing: facing)]
        people.removeAll { $0.id == id }
        people.append(Person(
            id: id, cast: cast, isFemale: isFemale, walker: walker, track: track, home: (free, facing), habits: habits, restless: time + 2 + Double(seed % 90) / 10, dice: Dice(seed: seed)
        ))
        return people.count - 1
    }

    public mutating func remove(_ id: String) { people.removeAll { $0.id == id } }
    public func index(of id: String) -> Int? { people.firstIndex { $0.id == id } }
    public subscript(_ id: String) -> Person? { index(of: id).map { people[$0] } }

    /// Changes what somebody wears or how they go about.
    public mutating func change(_ id: String, _ change: (inout Person) -> Void) { if let i = index(of: id) { change(&people[i]) } }

    // MARK: What they are told

    /// Puts something at the end of somebody's list.
    public mutating func tell(_ id: String, _ orders: Order...) { tell(id, orders) }
    public mutating func tell(_ id: String, _ orders: [Order]) {
        guard let i = index(of: id), !orders.isEmpty else { return }
        if people[i].isDawdling {
            people[i].isDawdling = false
            people[i].orders = [.keep(nil)]
            people[i].began = nil
        }
        people[i].orders += orders
    }

    /// Throws the list away and starts another one. Somebody who sits gets up when the new one begins with a walk.
    public mutating func command(_ id: String, _ orders: [Order]) {
        guard let i = index(of: id) else { return }
        // Whoever was looking at their papers takes the arms down again.
        people[i].orders = people[i].isDawdling ? [.keep(nil)] + orders : orders
        people[i].isDawdling = false
        people[i].route = []
        people[i].began = nil
        if people[i].walker.posture == .sitting, case .go = orders.first { people[i].orders.insert(.stand, at: 0) }
    }

    /// Something that is done at once and does not get into the way of anything else: a look, a hand on a thing, a nod.
    public mutating func now(_ id: String, _ orders: [Order]) {
        guard let i = index(of: id) else { return }
        for order in orders {
            switch order {
            case let .keep(motion): if let motion { keep(i, motion) } else { stand(i) }
            case let .gesture(motion, seconds): gesture(i, motion, seconds)
            case let .grasp(hand, place, along): grasp(i, hand, place, along)
            case let .look(target): look(i, target)
            case let .feel(emotion, strength): people[i].track.moods.append(.init(time: time, emotion: emotion, strength: strength))
            case let .attend(emotion): attend(i, emotion)
            case let .say(text, emotion, cue):
                speak(i, text, emotion, cue)
                uttered.append(.speech(person: id, text: text, emotion: emotion, cue: cue))
            default: tell(id, [order])
            }
        }
    }

    /// The end of somebody's last line, on the clock of the floor. Nil before they have said anything.
    public func lastWord(_ id: String) -> Double? { self[id]?.track.lines.last.map { $0.time + $0.duration } }
    public func isSpeaking(_ id: String) -> Bool { lastWord(id).map { $0 > time } ?? false }
    /// Busy with their feet only.
    public func isOnTheWay(_ id: String) -> Bool {
        switch self[id]?.orders.first {
        case .go, .shift, .face: true
        default: false
        }
    }

    /// Back to where they belong.
    public mutating func sendHome(_ id: String, pace: Float = 0.8) {
        guard let home = self[id]?.home else { return }
        command(id, [.go(home.place, pace: pace), .face(home.facing)])
    }

    public mutating func setHome(_ id: String, _ place: SIMD2<Float>, facing: Float) { if let i = index(of: id) { people[i].home = (ground.nearest(place), facing) } }

    /// Puts somebody somewhere at once, as when everybody goes back to one while the lights are off.
    public mutating func put(_ id: String, at place: SIMD2<Float>, facing: Float) {
        guard let i = index(of: id) else { return }
        let free = ground.nearest(place)
        people[i].orders = []
        people[i].route = []
        people[i].began = nil
        people[i].walker.reset(to: SIMD3(free.x, ground.height(at: free), free.y), facing: facing)
        people[i].track.stances?.append(.init(time: time, posture: .stand))
        stand(i)
    }

    /// Somebody stands on something that rolls. Nil, and they step down from it.
    public mutating func ride(_ id: String, to place: SIMD3<Float>?, facing: Float, dt: Float) {
        guard let i = index(of: id) else { return }
        people[i].ride(to: place, facing: facing, dt: dt)
    }

    /// Somebody who speaks into a microphone is not finished before the microphone is: the line stays open.
    public mutating func keepSpeaking(_ id: String) {
        guard let i = index(of: id), !people[i].track.lines.isEmpty else { return }
        let last = people[i].track.lines.count - 1
        people[i].track.lines[last].duration = max(people[i].track.lines[last].duration, time - people[i].track.lines[last].time + 0.25)
    }

    /// The line that was open is over. It lasted this long, and these were the lips.
    public mutating func finishSpeaking(_ id: String, duration: Double, visemes: [VisemeKey]?) {
        guard let i = index(of: id), !people[i].track.lines.isEmpty else { return }
        let last = people[i].track.lines.count - 1
        people[i].track.lines[last].duration = duration
        if let visemes { people[i].track.lines[last].visemes = visemes }
    }

    /// A line whose sound has been made: the mouth goes with the voice from now on.
    public mutating func voice(_ id: String, duration: Double, visemes: [VisemeKey]?) {
        guard let i = index(of: id), var line = people[i].track.lines.last else { return }
        line.time = time
        line.duration = duration
        line.visemes = visemes ?? LipSync.keys(for: line.text, duration: duration)
        people[i].track.lines[people[i].track.lines.count - 1] = line
    }

    // MARK: One moment

    /// Everybody goes on for a moment. `lead` is what the hands of the player want.
    public mutating func step(_ dt: Float, player: String?, lead: Walker.Wish) -> [Event] {
        time += Double(dt)
        var events = uttered
        uttered = []
        for i in people.indices {
            var wish = Walker.Wish()
            let isLed = people[i].id == player
            if isLed, simd_length(lead.go) > 0.15 {
                // A hand on the stick is stronger than any list.
                if !people[i].walker.isBusy, !people[i].orders.isEmpty, people[i].orders.first != .stand {
                    people[i].orders = []
                    drop(i)
                }
                if people[i].walker.posture == .sitting, !people[i].walker.isBusy, people[i].orders.isEmpty { people[i].orders = [.stand] }
            }
            if people[i].orders.isEmpty {
                if isLed { wish = lead } else { idle(i) }
            } else {
                wish = obey(i, &events)
            }
            var others = obstacles
            for k in people.indices where k != i { others.append(.init(at: people[k].place, radius: 0.2)) }
            for (owner, thing) in belongings where owner != people[i].id { others.append(thing) }
            people[i].squeeze(wish, past: others, dt)
            if people[i].slim > 0 {
                let bodies = obstacles.count ..< obstacles.count + people.count - 1
                for k in others.indices { others[k] = others[k].passed(by: people[i].slim, isBody: bodies.contains(k)) }
            }
            if !isLed, simd_length(wish.go) > 0.1 { wish.go = aside(i, wish.go, others) }
            let feet = people[i].step(wish, at: time, dt: dt, ground: ground, others: others, troupe: troupe)
            if feet > 0 { events.append(.footstep(person: people[i].id, at: people[i].walker.position, isRunning: people[i].walker.speed > 2)) }
            if remembersFrom == nil { people[i].track.forget(before: time - 1.5) }
        }
        return events
    }

    /// Goes round whoever is in the way, to the right as everybody does.
    private func aside(_ i: Int, _ go: SIMD2<Float>, _ others: [Walker.Obstacle]) -> SIMD2<Float> {
        let here = people[i].place, way = simd_normalize(go), right = SIMD2(-way.y, way.x)
        var out = go
        for other in others {
            let gap = other.at - here, far = simd_length(gap)
            guard far < other.radius + 0.95, far > 0.01, simd_dot(gap / far, way) > 0.45 else { continue }
            let off = simd_dot(gap, right), near = 1 - max(0, far - other.radius - Ground.shoulder) / 0.75
            out += right * (off > 0.04 ? -1 : 1) * near * simd_length(go) * 0.9
        }
        let length = simd_length(out)
        guard length > 0.001 else { return go }
        // Never into a wall or a desk. There the way as it was planned is the better one.
        return ground.isFree(here + out / length * 0.2, radius: Ground.shoulder * 0.9) ? out / length * simd_length(go) : go
    }

    private mutating func drop(_ i: Int) {
        if !people[i].orders.isEmpty { people[i].orders.removeFirst() }
        if people[i].orders.isEmpty { people[i].isDawdling = false }
        people[i].began = nil
        people[i].route = []
    }

    /// Carries out the order in hand. Quick ones are done one after another in the same moment.
    private mutating func obey(_ i: Int, _ events: inout [Event]) -> Walker.Wish {
        for _ in 0 ..< 12 {
            guard let order = people[i].orders.first else { return .init() }
            let isNew = people[i].began == nil, began = people[i].began ?? time
            // Legs in the middle of a turn begin with the next thing when they are through with it.
            if isNew, people[i].walker.isBusy, order.needsLegs { return .init() }
            people[i].began = began
            switch order {
            case let .go(place, pace):
                if people[i].walker.isBusy { return .init() }
                // Somebody who was still sitting down when the order came gets up again first.
                if people[i].walker.posture == .sitting {
                    people[i].orders.insert(.stand, at: 0)
                    people[i].began = nil
                    continue
                }
                if isNew { setOut(i, to: place) }
                if let wish = goOn(i, pace) { return wish }
            case let .face(angle):
                let off = abs(Walker.difference(people[i].walker.facing, angle))
                if people[i].walker.isBusy || off > 0.09, time - began < 3.5 { return .init(face: angle) }
            case let .shift(place, facing):
                let gap = place - people[i].place, far = simd_length(gap)
                if people[i].walker.isBusy { return .init() }
                if far > 0.03 || abs(Walker.difference(people[i].walker.facing, facing)) > 0.03, time - began < 3 {
                    return .init(go: far > 0.03 ? gap / far * min(0.95, max(0.12, far / 0.42)) : .zero, face: facing, isBound: true)
                }
            case let .sit(seat):
                if isNew { people[i].sit(on: seat, at: time, troupe: troupe) }
                if people[i].walker.isBusy { return .init() }
            case .stand:
                if isNew { people[i].standUp(at: time, ground: ground, troupe: troupe) }
                if people[i].walker.isBusy { return .init() }
            case let .wait(seconds):
                if time - began < seconds { return .init() }
            case let .keep(motion):
                if let motion { keep(i, motion) } else { stand(i) }
            case let .gesture(motion, seconds):
                gesture(i, motion, seconds)
            case let .grasp(hand, place, along):
                grasp(i, hand, place, along)
            case let .look(target):
                look(i, target)
            case let .feel(emotion, strength):
                people[i].track.moods.append(.init(time: time, emotion: emotion, strength: strength))
            case let .attend(emotion):
                attend(i, emotion)
            case let .say(text, emotion, cue):
                if isNew {
                    speak(i, text, emotion, cue)
                    events.append(.speech(person: people[i].id, text: text, emotion: emotion, cue: cue))
                }
                if let line = people[i].track.lines.last, time < line.time + line.duration + 0.15 { return .init() }
            case let .signal(name):
                events.append(.signal(name, from: people[i].id))
            }
            drop(i)
        }
        return .init()
    }

    // MARK: Walking by themselves

    private mutating func setOut(_ i: Int, to place: SIMD2<Float>) {
        take(way(i, to: place), i)
        // Whatever the arms were doing, now they walk.
        if people[i].track.clips.last.map({ $0.clip != Self.standing(people[i].track.moods.last?.emotion ?? .neutral, people[i].isFemale, 0) }) ?? true { stand(i) }
    }

    private typealias Way = (corners: [SIMD2<Float>], isNarrow: Bool)

    private mutating func take(_ way: Way, _ i: Int) {
        (people[i].route, people[i].isNarrow) = way
        (people[i].left, people[i].lastMoved, people[i].looksAgain) = (.infinity, time, nil)
    }

    /// The way there: round everybody who stands about, or straight through them when there is no other.
    private func way(_ i: Int, to place: SIMD2<Float>) -> Way {
        wayRound(i, to: place) ?? (ground.path(from: people[i].place, to: place) ?? [ground.nearest(place)], false)
    }

    /// Round everybody and everything, and sideways past things when nothing else is left.
    private func wayRound(_ i: Int, to place: SIMD2<Float>) -> Way? {
        if let wide = openWay(i, to: place) { return (wide, false) }
        return openWay(i, to: place, slim: Person.slimmest).map { ($0, true) }
    }

    /// The way round everybody and everything that stands about, when there is one. Whoever makes themselves slim gets past more
    /// things, but not past more people.
    private func openWay(_ i: Int, to place: SIMD2<Float>, slim: Float = 0) -> [SIMD2<Float>]? {
        var others = obstacles + belongings.filter { $0.key != people[i].id }.map(\.value)
        if slim > 0 { others = others.map { $0.passed(by: slim, isBody: false) } }
        for k in people.indices where k != i && people[k].walker.speed < 0.3 { others.append(.init(at: people[k].place, radius: 0.2)) }
        return ground.path(from: people[i].place, to: place, round: others)
    }

    /// Whether somebody could go there now without anybody moving.
    public func hasWay(_ id: String, to place: SIMD2<Float>) -> Bool { index(of: id).map { openWay($0, to: place) != nil } ?? false }

    /// The first corner on the way to a place that is more than a step away.
    func nextCorner(_ id: String, to place: SIMD2<Float>) -> SIMD2<Float>? {
        guard let i = index(of: id) else { return nil }
        let corners = way(i, to: place).corners, here = people[i].place
        for (k, corner) in corners.enumerated() {
            if simd_distance(corner, here) > 0.3 || k + 1 < corners.count && !isTurned(corner, before: corners[k + 1], from: here) { return corner }
        }
        return nil
    }

    /// A corner is behind somebody when they stand on it, or near it with a free way to the next one. A step too early they
    /// would walk against the desk that it leads round.
    private func isTurned(_ corner: SIMD2<Float>, before next: SIMD2<Float>, from here: SIMD2<Float>) -> Bool {
        let far = simd_distance(here, corner)
        return far < 0.08 || far < 0.28 && ground.isClear(from: here, to: next, radius: Ground.shoulder * 0.8)
    }

    /// Where somebody is on their way to.
    public func destination(_ id: String) -> SIMD2<Float>? {
        guard let person = self[id], !person.isIdle else { return nil }
        for order in person.orders { if case let .go(place, _) = order { return place } }
        return nil
    }

    /// The next bit of the way, or nil when they are there.
    private mutating func goOn(_ i: Int, _ pace: Float) -> Walker.Wish? {
        let here = people[i].place
        while people[i].route.count > 1, isTurned(people[i].route[0], before: people[i].route[1], from: here) { people[i].route.removeFirst() }
        guard let next = people[i].route.first else { return nil }
        let gap = next - here, far = simd_length(gap)
        var left = far
        for k in people[i].route.indices.dropFirst() { left += simd_distance(people[i].route[k - 1], people[i].route[k]) }
        if left < people[i].left - 0.12 { (people[i].left, people[i].lastMoved) = (left, time) }
        if people[i].route.count == 1, far < 0.05 || far < 0.3 && time - people[i].lastMoved > 0.8 { return nil }
        // Somebody stands in the way and does not move: ask for another way, wait when there is none, and in the end stay here.
        if time >= people[i].looksAgain ?? (people[i].lastMoved + 1.6) {
            let goal = people[i].route[people[i].route.count - 1]
            // Nearly there is there, when somebody else has the place.
            if time - (people[i].began ?? time) > 25 || simd_distance(here, goal) < 0.7 { return nil }
            if let round = wayRound(i, to: goal) { take(round, i) } else { (people[i].lastMoved, people[i].looksAgain) = (time, time + 1) }
        }
        if people[i].looksAgain != nil { return .init() }
        let slow: Float = people[i].route.count == 1 ? min(1, max(0.24, far / 0.55)) : 1
        let isRunning = pace > 1.05
        return .init(go: gap / max(far, 0.001) * min(1, isRunning ? pace / 2 : pace) * slow, isRunning: isRunning)
    }

    // MARK: Bodies

    static func standing(_ emotion: Emotion, _ isFemale: Bool, _ variant: Int) -> String { emotion.clip(.idle, female: isFemale, variant: variant) }

    /// The name of a motion for this body, when there is one.
    private func motion(_ name: String, _ isFemale: Bool) -> String? {
        let whole = (isFemale ? "f_" : "m_") + name
        return troupe.library.clips[whole] != nil ? whole : nil
    }

    private mutating func stand(_ i: Int) {
        let mood = people[i].track.moods.last?.emotion ?? .neutral, isSitting = people[i].walker.posture == .sitting
        people[i].track.clips.append(.init(time: time, clip: mood.clip(isSitting ? .sit : .idle, female: people[i].isFemale, variant: 0), offset: 0.3, fade: 0.5))
    }

    private mutating func keep(_ i: Int, _ name: String) {
        guard let clip = motion(name, people[i].isFemale) else { return }
        people[i].track.clips.append(.init(time: time, clip: clip, offset: 0, fade: 0.6))
    }

    private mutating func gesture(_ i: Int, _ name: String, _ seconds: Double) {
        guard let clip = motion(name, people[i].isFemale) else { return }
        if people[i].track.gestures == nil { people[i].track.gestures = [] }
        people[i].track.gestures?.append(.init(time: time, duration: seconds, clip: clip))
    }

    private mutating func grasp(_ i: Int, _ hand: ActorTrack.Grasp.Hand, _ place: SIMD3<Float>?, _ along: SIMD3<Float>?) {
        var all = people[i].track.grasps ?? []
        // A hand that holds something already stays on it, wherever the thing goes.
        if let place, let last = all.lastIndex(where: { $0.hand == hand }), let there = all[last].place, simd_distance(there, place) < 0.07 {
            (all[last].place, all[last].along) = (place, along)
        } else {
            all.append(.init(time: time, hand: hand, place: place, along: along))
        }
        people[i].track.grasps = all
    }

    private mutating func look(_ i: Int, _ target: ActorTrack.Gaze.Target) {
        if people[i].track.gazes.last?.target == target { return }
        people[i].track.gazes.append(.init(time: time, target: target))
    }

    private mutating func attend(_ i: Int, _ emotion: Emotion) {
        guard !people[i].walker.isBusy else { return }
        let isSitting = people[i].walker.posture == .sitting, from = Double(people[i].dice.next() % 60) / 10
        people[i].track.clips.append(.init(time: time, clip: emotion.clip(isSitting ? .sit : .listen, female: people[i].isFemale, variant: 0), offset: from, fade: 0.7))
        people[i].track.moods.append(.init(time: time, emotion: emotion, strength: 0.65))
    }

    private mutating func speak(_ i: Int, _ text: String, _ emotion: Emotion, _ cue: Int?) {
        let duration = LipSync.estimatedDuration(text, pace: emotion.pace)
        people[i].track.lines.append(.init(time: time, duration: duration, text: text, visemes: LipSync.keys(for: text, duration: duration), index: cue ?? people[i].track.lines.count))
        people[i].track.moods.append(.init(time: time, emotion: emotion, strength: 0.9))
        // Hands talk along, whatever the legs do.
        let clip = emotion.clip(.talk, female: people[i].isFemale, variant: people[i].track.lines.count)
        if duration > 0.9, people[i].walker.posture == .standing, troupe.library.clips[clip] != nil {
            let from = Double(people[i].dice.next() % 80) / 10
            if people[i].track.gestures == nil { people[i].track.gestures = [] }
            people[i].track.gestures?.append(.init(time: time, duration: duration + 0.5, clip: clip, offset: from))
        }
    }

    /// Nobody stands quite still, except while the camera runs.
    private mutating func idle(_ i: Int) {
        guard !people[i].walker.isBusy, time > people[i].restless else { return }
        guard !isRolling, !people[i].habits.isEmpty, people[i].walker.posture == .standing else { people[i].restless = time + 1; return }
        let habit = people[i].habits[Int(people[i].dice.next() % UInt64(people[i].habits.count))]
        guard let clip = motion(habit, people[i].isFemale) else { people[i].restless = time + 3; return }
        let seconds = min(troupe.library.duration(clip), 9)
        people[i].track.clips.append(.init(time: time, clip: clip, offset: 0, fade: 0.7))
        people[i].orders = [.wait(seconds - 0.6), .keep(nil)]
        people[i].began = nil
        people[i].isDawdling = true
        people[i].restless = time + seconds + 3 + people[i].dice.share() * 9
    }

    /// Everybody as the troupe wants them: who does what on one clock.
    public var performance: Performance { Performance(duration: time + 3600, tracks: Dictionary(people.map { ($0.id, $0.track) }, uniquingKeysWith: { a, _ in a })) }
}

private extension Walker.Obstacle {
    /// What is left of it for somebody who has made themselves slimmer by so many metres. Nobody goes through the middle of a
    /// thing, and nobody is nearer to somebody else than shoulder to shoulder.
    func passed(by slim: Float, isBody: Bool) -> Walker.Obstacle {
        let least: Float = (isBody ? 0.3 : 0.16) - Ground.shoulder
        return .init(at: at, radius: min(radius, max(least, radius - slim)))
    }
}
