import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// What lies on the desk of somebody who walks about in a scene and changes it. Whoever draws it sends back the name of what was
/// touched, as `FloorAct.pick`.
public struct InsideBoard: Hashable, Sendable {
    /// Something to read, for as long as one stands there.
    public struct Card: Hashable, Sendable {
        public var title: String
        public var text: String
    }

    public struct Part: Hashable, Identifiable, Sendable {
        public var id: String
        public var name: String
    }

    public var stations: [Variation.Station] = []
    /// Where it is not as in the film any more.
    public var changed: [Variation.Station] = []
    /// The station that is open, what there is to choose from, and what has been chosen.
    public var open: Variation.Station?
    public var ways: [Variation] = []
    public var way: Variation?
    /// Something that came along with it and that nobody has asked for.
    public var note: String?
    public var parts: [Part] = []
    /// Whom the picture stays with. Nil leaves that to the cuts.
    public var about: String?
    public var card: Card?
    public var isRunning = true
    public var isSlow = false
    /// The film as it was is on the screen, to look at the difference.
    public var isComparing = false
    /// The whole set looks as the film does.
    public var isEverywhere = false
    /// The player stands in the picture of the film.
    public var isInPicture = false
    /// Through the camera of the film, from one of its own places.
    public var isVisiting = false
    /// The number of the wish in hand, from 1. Nil when there is none.
    public var wish: Int?
    public var wishes = 0
    /// Whom it is about.
    public var wished: String?
    /// What there is to do now.
    public var step = InsideStep.watch
    /// Where to begin, for whoever may know it.
    public var help: Variation.Station?
    /// Nobody answers while the director speaks.
    public var isHeard = false
    public var found = 0
    public var places = 0
    /// Where the picture jumps, in shares of the whole.
    public var cuts: [Double] = []

    public init() {}

    /// What somebody with keys or a controller in their hands does on it.
    public enum Move: Hashable, Sendable { case back, next, up, down, compare, show, pause }

    /// The thing with this number, from 0: a station, or one of the ways when a station is open.
    public func pick(at i: Int) -> String? {
        if open != nil { return ways.indices.contains(i) ? "way.\(ways[i].id)" : nil }
        return stations.indices.contains(i) ? "station.\(stations[i].rawValue)" : nil
    }

    /// The name of what such a move touches. Sideways goes from station to station, and up and down through its ways.
    public func pick(_ move: Move) -> String? {
        switch move {
        case .back, .next:
            guard let open, let now = stations.firstIndex(of: open) else { return (move == .next ? stations.first : stations.last).map { "station.\($0.rawValue)" } }
            let to = now + (move == .next ? 1 : -1)
            return "station.\(stations[(to + stations.count) % stations.count].rawValue)"
        case .up, .down:
            guard open != nil, !ways.isEmpty else { return pick(.next) }
            let now = ways.firstIndex { $0.id == way?.id } ?? 0, to = now + (move == .down ? 1 : -1)
            return "way.\(ways[(to + ways.count) % ways.count].id)"
        case .compare: return changed.isEmpty ? nil : "compare"
        case .show: return wish == nil ? isHeard ? "enough" : nil : isHeard ? "show" : nil
        case .pause: return "reel.pause"
        }
    }
}

/// The next thing that somebody does who walks about in a scene and changes it. There is always one, and it is always said, so nobody has to
/// ask themselves what they should do now.
public enum InsideStep: Hashable, Sendable {
    /// They play, and nobody wants anything yet.
    case watch
    /// Something is wanted, and this is where to begin.
    case begin(Variation.Station)
    /// Something is wanted. Where to begin is the question.
    case think
    /// Something lies open, and nothing has been tried yet.
    case choose
    /// Something is different now, and somebody wants to see it. Whether it is there is what the director would say, if there are needles for it.
    case show(isThere: Bool?)
    /// Nobody wants anything any more, but the camera of the film has stood in more places than one.
    case walk
    /// All of it has been seen.
    case leave

    /// It in one sentence, for somebody who has never done this.
    public var words: String {
        switch self {
        case .watch: "Watch them for a moment. Frank is about to ask you for something.".said
        case let .begin(station): say("Begin here: \(station.name)")
        case .think: "What would you change? Touch one of the keys.".said
        case .choose: "Choose one, and look at the picture.".said
        case .show(isThere: true?): "That is it. Show it to Frank.".said
        case .show(isThere: false?): "Not there yet. Try another one.".said
        case .show(isThere: nil): "Do you feel it? Then show it to Frank.".said
        case .walk: "Follow the yellow arrow. The film camera stood there.".said
        case .leave: "You have seen it all.".said
        }
    }
}

/// The player walks into a scene while it is played, changes its light, its camera and its colours, and sees at once what that does
/// to them. A director says what people should feel, and there is more than one way to get there. On the floor lie crosses where the
/// camera of the film stood.
public struct InsideGame: FloorGame {
    /// So near to a cross somebody stands on it: nothing leads there any more, and looking comes before anybody else within reach.
    static let cross: Float = 0.7

    /// A place of the film camera, with the tape that lies on the floor for it.
    struct Spot: Sendable {
        var place: InsideScene.Place
        var at: SIMD2<Float>
        var facing: Float
        /// How often somebody has looked from there.
        var looks = 0
    }

    /// Somebody stands where the camera of the film stood, and looks through it.
    private struct Visit: Sendable {
        var spot: Int
        var piece: InsideScene.Visit
        /// Where the play was before, and whether it was running.
        var before: Double
        var wasRunning: Bool
        var since: Double
    }

    public let task = FloorTask.inside
    public let scene: InsideScene
    private let film: SceneWork
    private let cast: String
    /// What Frank will ask for, one after the other.
    public private(set) var wishes: [InsideWish] = []
    public private(set) var verdict: FloorVerdict?

    /// The scene as the player wants to have it.
    public private(set) var version = Version()
    private var open: Variation.Station?
    /// How loud they speak, next to how it is in the film.
    public var loudness: Float { shown[.acting] == "smaller" ? 0.55 : shown[.acting] == "bigger" ? 1.5 : 1 }
    /// How big they play it right now.
    private var played = Version.film
    private var isComparing = false, isEverywhere = false, isInPicture = false, isRunning = true, isSlow = false
    private var card: (card: InsideBoard.Card, at: SIMD2<Float>, until: Double)?
    private var cuts: [Double] = []

    // What the picture needs from one moment to the next
    private var moments: [InsideScene.Moment] = []
    private var actors: [ActorState] = []
    /// Where everybody was when their lamps were set, where their heads were a moment ago, and how long they have been somewhere else.
    private var marks: People = [:], heads: [String: SIMD3<Float>] = [:], away: [String: Float] = [:]
    /// The last version of theirs that the director was content with.
    private var liked: Keepsake?
    private var irises: [String: ExposureSettings] = [:], iris = "", readAt = 0.0
    private var picture = 0
    private(set) var feeling = Impression()
    /// Where the eye of the player turns to, and where it was a moment ago. As soon as they turn it themselves they have it back.
    private var glance: (to: Float, was: Float)?
    private var before: (camera: CameraState, lamps: [FilmLight])?

    private(set) var spots: [Spot] = []
    private var visit: Visit?

    // What the director hears
    /// Which wish is in hand, how often somebody has shown something for it, and what came of the ones before.
    private(set) var wish = 0
    private var tries = 0
    /// The director would be content with what there is now. The needles speak only of whoever is in the picture at this moment.
    private var isMet = false
    /// Somebody has told the player where to begin.
    private var isTipped = false
    private(set) var results: [Double] = []
    private var tried: Set<String> = []
    private var hasAsked = false
    /// When the next wish comes. First everybody watches for a moment.
    private var asksAt = Double.infinity

    init(_ film: SceneWork, story: Story, cast: String, scene: InsideScene) {
        (self.film, self.cast, self.scene) = (film, cast, scene)
    }

    private var stations: [Variation.Station] { [Variation.Station.light, .camera, .lens, .move, .hour, .print, .acting, .cuts].filter { scene.variations($0).count > 1 } }
    private var current: InsideWish? { wishes.indices.contains(wish) ? wishes[wish] : nil }
    /// What there is to take home: the scene as it is now, or the last way that the director liked when the player has gone back to the film.
    public var keepsake: Keepsake? {
        guard !version.isFilm || version.about != nil else { return liked }
        let settled = scene.settled(version)
        return Keepsake(version: version, exposure: irises["\(settled[.hour])/\(settled[.light])"])
    }
    /// The film and that version, to be laid beside each other, and the share of the scene that is over.
    public func beside(_ world: FloorWorld) -> (pair: Beside, share: Double)? {
        guard let mine = keepsake, let pair = Beside(scene, world.floor.troupe, mine) else { return nil }
        return (pair, world.living?.share ?? 0)
    }
    /// What is on the screen right now.
    private var shown: Version { isComparing || visit != nil ? Version() : version }
    private func name(_ part: String) -> String { scene.story.character(part).said }

    // MARK: Walking in

    public mutating func begin(_ world: inout FloorWorld) {
        guard let play = scene.work.performance else { return }
        before = (world.camera, world.lamps)
        actors = film.state.actors
        let range = scene.work.range, troupe = world.floor.troupe
        world.living = LivingScene(actors: actors, play: play, range: range)
        moments = scene.moments(troupe)
        wishes = scene.questions(InsideWish.of(film.script), at: moments)
        cuts = scene.jumps(version)
        marks = scene.people(troupe, at: range.lowerBound)
        let (here, facing, look) = entry(world)
        // Nobody meets themselves in there.
        if let double = SetDay.double(for: cast, in: film.script) { world.floor.add(FloorWorld.player, cast: double, isFemale: CastMember.named(double).isFemale, at: here, facing: facing) } else { world.floor.put(FloorWorld.player, at: here, facing: facing) }
        bringFrank(beside: here, facing: facing, &world)
        layTape(from: here, &world)
        (world.inScene, world.isFeedWanted, world.isWorkLit, world.isInFinder) = (scene.parts, true, false, false)
        world.happenings.append(.blink)
        let welcome = scene.story.source.map { say("This is “\($0.film.title)”, \($0.film.year). They play, and nobody sees us.") } ?? "They play their scene, and nobody sees us.".said
        world.happenings.append(.look(yaw: look, pitch: -0.1))
        world.perform([.line("frank", welcome, .warm)])
        world.title = "Walk into the scene"
        world.hint = "Whatever you change on your desk, you see at once."
        step(0, &world)
    }

    /// What the eye behind somebody's shoulder sees when it looks that way.
    private struct View {
        var eye: SIMD2<Float>
        private var at: SIMD2<Float>
        private var look: Float

        init(from at: SIMD2<Float>, look: Float, _ ground: Ground) { (self.at, self.look, eye) = (at, look, Companion.place(behind: at, yaw: look, ground: ground)) }

        /// How far to the right of the middle something stands, in radians.
        func angle(_ p: SIMD2<Float>) -> Float { atan2(simd_dot(p - eye, SIMD2(cos(look), -sin(look))), simd_dot(p - eye, SIMD2(-sin(look), -cos(look)))) }

        /// A face is in the picture, with nothing before it, and least of all one's own head.
        func sees(_ body: Landmarks, _ ground: Ground, within side: Float = 0.36) -> Bool {
            let place = SIMD2(body.eyes.x, body.eyes.z), a = angle(place)
            return abs(a) < side && abs(a - angle(at)) >= 0.15 && ground.sight(from: eye, to: place, margin: 0.02) > 0.97
        }
    }

    /// Whoever opens the desk wants to see what it does. So the eye turns to the scene, unless it looks there already. When two of them stand too far
    /// from each other for one picture, it goes to the one that all this is about.
    private mutating func lookAtScene(_ world: FloorWorld) {
        guard let time = world.living?.time, visit == nil else { return }
        let about = scene.subject(shown, at: time), at = world.place, ground = world.floor.ground
        let faces = scene.parts.compactMap { part in world.people[part].map { (body: $0, weight: part == about ? Float(1.5) : 1) } }, all = faces.reduce(0) { $0 + $1.weight }
        guard let main = faces.first(where: { $0.weight > 1 })?.body, simd_distance(at, SIMD2(main.eyes.x, main.eyes.z)) > 0.8 else { return }
        func seen(_ look: Float) -> Float { let view = View(from: at, look: look, ground); return faces.reduce(0) { $0 + (view.sees($1.body, ground, within: 0.27) ? $1.weight : 0) } }
        let now = seen(world.yaw)
        guard now < all else { return }
        /// How far the middle of those in the picture is from the middle of the picture.
        func off(_ look: Float) -> Float {
            let view = View(from: at, look: look, ground), there = faces.filter { view.sees($0.body, ground, within: 0.27) }.map { view.angle(SIMD2($0.body.eyes.x, $0.body.eyes.z)) }
            return there.isEmpty ? 1 : abs(there.reduce(0, +) / Float(there.count))
        }
        let straight = Walker.angle(from: at, to: SIMD2(main.eyes.x, main.eyes.z)) + .pi, tries = stride(from: Float(-0.6), through: 0.6, by: 0.05).map { straight + $0 }
        func worth(_ look: Float) -> Float { seen(look) - off(look) - abs(Walker.difference(world.yaw, look)) * 0.05 }
        if let best = tries.map({ (look: $0, worth: worth($0)) }).max(by: { $0.worth < $1.worth })?.look, seen(best) > now { glance = (best, world.yaw); return }
        // With a pillar at one's back no face is free of one's own shoulder. Then it is enough to look the right way, and not at a wall.
        if now == 0, abs(Walker.difference(world.yaw, straight)) > 0.6, ground.sight(from: at, to: SIMD2(main.eyes.x, main.eyes.z), margin: 0.02) > 0.97 { glance = (straight + 0.16, world.yaw) }
    }

    private mutating func turn(_ dt: Float, _ world: inout FloorWorld) {
        guard let now = glance else { return }
        let off = Walker.difference(world.yaw, now.to), share = 1 - exp(-dt / 0.18)
        guard dt > 0, abs(Walker.difference(world.yaw, now.was)) < 0.01, abs(off) > 0.008, simd_length(world.lead.go) < 0.1, !world.isInFinder else { glance = nil; return }
        let yaw = world.yaw + off * share
        world.happenings.append(.look(yaw: yaw, pitch: world.pitch + (-0.1 - world.pitch) * share))
        glance = (now.to, yaw)
    }

    /// Where two people begin so far from each other that no place shows both of them, somebody has looked for the place: where one stands, and what one looks at.
    private static let entries: [String: (at: SIMD2<Float>, to: SIMD2<Float>)] = ["arrival1": (SIMD2(1.5, 2.3), SIMD2(-0.7, -1.2))]

    /// Where somebody comes into the scene: a few steps away and beside the camera, out of its picture, with every face to be seen past their own shoulder.
    private func entry(_ world: FloorWorld) -> (at: SIMD2<Float>, facing: Float, look: Float) {
        func flat(_ p: SIMD3<Float>) -> SIMD2<Float> { SIMD2(p.x, p.z) }
        let faces = marks.values.map { flat($0.eyes) }, middle = faces.reduce(.zero, +) / Float(max(1, faces.count)), side = flat(scene.wide.position) - middle, front = simd_length(side) > 0.1 ? atan2(side.x, side.y) : 0
        if let known = Self.entries[film.script.id] {
            func near(_ k: Int) -> SIMD2<Float> { known.at + SIMD2(sin(Float(k) * 2.4), cos(Float(k) * 2.4)) * (Float(k) * 0.025) }
            let at = (0 ... 40).first { world.isClear(near($0), radius: 0.3) }.map(near) ?? known.at
            let way = Walker.angle(from: at, to: known.to)
            return (at, way, way + .pi)
        }
        let ground = world.floor.ground, early = moments.prefix(4).flatMap(\.people.values), cameras = moments.map { scene.setup(Version(), at: $0.time, people: $0.people, marks: marks).camera }, others = world.floor.people.first { $0.id != FloorWorld.player }?.place
        var best: (worth: Float, at: SIMD2<Float>, look: Float)?
        for far in [Float(2.3), 1.9, 2.8, 3.4] {
            for turn in stride(from: Float(-1.5), through: 1.5, by: 0.15) {
                let at = middle + SIMD2(sin(front + turn), cos(front + turn)) * far
                guard world.isClear(at, radius: 0.3), others.map({ ground.path(from: at, to: ground.nearest($0)) != nil }) ?? true else { continue }
                let seen = cameras.isEmpty ? 0 : Float(cameras.count { world.sees(at, FilmFrame($0)) && !scene.isCovered($0.position, SIMD3(at.x, 1.5, at.y)) }) / Float(cameras.count), gap = cameras.map { simd_distance(flat($0.position), at) }.min() ?? 9
                for swing in [Float(0.1), 0.2, 0.3, 0, -0.1, -0.2, -0.3] {
                    let look = Walker.angle(from: at, to: middle) + .pi + swing, view = Self.View(from: at, look: look, ground)
                    var worth = early.reduce(Float(0)) { sum, body in
                        let a = view.angle(flat(body.eyes)), isBehindGear = cameras.first.map { simd_distance(flat($0.position), view.eye) < simd_distance(flat(body.eyes), view.eye) && abs(a - view.angle(flat($0.position))) < 0.08 } ?? false
                        guard view.sees(body, ground), !scene.film.grip.contains(where: { $0.stands(between: SIMD3(view.eye.x, 1.8, view.eye.y), and: body.eyes) }) else { return sum }
                        return sum + (isBehindGear ? 0.4 : 1) * (0.8 + 0.2 * simd_dot(flat(body.facing), simd_normalize(view.eye - flat(body.eyes))))
                    } / Float(max(1, early.count))
                    // With a wall behind the back one sees one's own head and nothing else, and from behind the walls one sees how they are made.
                    if let hall = world.manifest.hall, view.eye.y < hall.roomHigh.z + 0.3, !(hall.roomLow.x + 0.15 ... hall.roomHigh.x - 0.15).contains(view.eye.x) { worth -= 0.6 }
                    worth -= max(0, 2.1 - simd_distance(view.eye, at)) * 0.45 + seen * 0.6 + (gap < 0.9 ? 0.4 : 0) + abs(far - 2.3) * 0.08 + abs(turn) * 0.05 + abs(swing) * 0.05
                    if worth > best?.worth ?? -.infinity { best = (worth, at, look) }
                }
            }
        }
        let at = best?.at ?? ground.nearest(middle + SIMD2(sin(front), cos(front)) * 2.3), facing = Walker.angle(from: at, to: middle)
        return (at, facing, best?.look ?? facing + .pi)
    }

    /// Whoever has the wishes comes along, and stands beside the player.
    private func bringFrank(beside here: SIMD2<Float>, facing: Float, _ world: inout FloorWorld) {
        let across = SIMD2<Float>(cos(facing), -sin(facing)), back = SIMD2<Float>(sin(facing), cos(facing)) * -0.25
        let steps: [Float] = [1.4, -1.4, 1.75, -1.75, 1.15, -1.15], places: [SIMD2<Float>] = steps.map { here + across * $0 + back }
        guard let place = places.first(where: { world.isClear($0) }) else { return }
        world.floor.put("frank", at: place, facing: facing)
        world.floor.now("frank", [.look(.actor(FloorWorld.player))])
    }

    /// A cross of tape for each place of the film camera. Two of them never lie on each other.
    private mutating func layTape(from here: SIMD2<Float>, _ world: inout FloorWorld) {
        let ground = world.floor.ground
        var bodies: [Walker.Obstacle] = []
        for body in moments.flatMap(\.people.values) {
            let at = SIMD2(body.hips.x, body.hips.z)
            if !bodies.contains(where: { simd_distance($0.at, at) < 0.15 }) { bodies.append(.init(at: at, radius: 0.24)) }
        }
        spots = []
        for place in scene.places {
            let eye = SIMD2<Float>(place.eye.x, place.eye.z)
            var free: [SIMD2<Float>] = [ground.nearest(eye)]
            for i in 0 ..< 12 {
                let angle = Float(i) * .pi / 6, way = SIMD2<Float>(sin(angle), cos(angle))
                for far: Float in [0.45, 0.8, 1.2] { free.append(ground.nearest(eye + way * far)) }
            }
            let taken: [SIMD2<Float>] = spots.map(\.at)
            free.removeAll { one in taken.contains { simd_distance($0, one) < 0.75 } }
            free.sort { simd_distance($0, eye) < simd_distance($1, eye) }
            // Some sets are narrow, and nobody in the scene steps aside. So the way there leads past all the places where somebody plays.
            guard let at = free.first(where: { ground.path(from: here, to: $0, round: bodies) != nil }) else { continue }
            let to = marks.values.map { SIMD2($0.eyes.x, $0.eyes.z) }.min { simd_distance($0, at) < simd_distance($1, at) } ?? at
            spots.append(Spot(place: place, at: at, facing: Walker.angle(from: at, to: to)))
        }
        tape(&world)
    }

    private func tape(_ world: inout FloorWorld) {
        world.tape = spots.enumerated().map { i, spot in TapeMark("place.\(i)", at: spot.at, facing: spot.facing, colour: spot.looks > 0 ? "green" : "yellow", shape: .cross) }
    }

    // MARK: The director

    /// The next thing that somebody should feel.
    private mutating func ask(_ world: inout FloorWorld) {
        (tries, isTipped) = (0, false)
        (asksAt, hasAsked) = (.infinity, true)
        guard let current else {
            (world.title, world.hint) = ("", "")
            world.perform([.line("frank", (spots.contains { $0.looks == 0 } ? "That was all from me. Now look for the crosses on the floor. The camera of the film stood there." : "That was all from me. Stay for as long as you like.").said, .warm)])
            return
        }
        // Every question begins with the film as it is, or nobody knows any more what did it. And while somebody is wanted small, or lonely, the
        // picture stays with them, so that one sees at once what each hand does to them.
        isComparing = false
        let isFirst = wish == 0
        change(&world) {
            if !isFirst { $0 = Version() }
            if $0.about == nil, !current.kind.targets.isEmpty { $0.about = current.about }
        }
        world.perform([.line("frank", current.ask.said, .neutral)])
        world.title = current.title(name(current.about))
        world.hint = ""
    }

    /// Where to begin, for whoever asks for it.
    private mutating func tip(_ world: inout FloorWorld) {
        guard let current, hasAsked else { return }
        isTipped = true
        world.stopPerforming()
        world.perform([.line("frank", current.kind.tip.said, .warm)])
    }

    /// The first question of a scene shows where to begin. Later one asks for that, or has shown the wrong thing twice. Whoever has all that is needed
    /// and still is not there has changed something else as well, and that is where to go.
    private var help: Variation.Station? {
        guard let current, hasAsked, wish == 0 || isTipped || tries > 1 else { return nil }
        let wanted = scene.solution(to: current)
        return [Variation.Station.camera, .light, .hour, .cuts].first { wanted[$0] != Version.film && version[$0] != wanted[$0] } ?? [.cuts, .move, .lens, .light, .hour, .camera, .acting, .print].first { version[$0] != wanted[$0] }
    }

    private var step: InsideStep {
        guard hasAsked else { return .watch }
        guard let current else { return spots.contains { $0.looks == 0 } ? .walk : .leave }
        let isThere = current.kind.targets.isEmpty ? nil : isMet
        if isThere == true { return .show(isThere: true) }
        if open == nil, let help { return .begin(help) }
        if !version.isFilm { return .show(isThere: isThere) }
        return open == nil ? .think : .choose
    }

    /// The player shows what they have, and somebody says what it does to them.
    private mutating func show(_ world: inout FloorWorld) {
        guard let current, hasAsked else { return }
        isComparing = false
        tries += 1
        let answer = scene.answer(current, version, at: moments)
        world.stopPerforming()
        world.floor.now("frank", [.look(.actor(FloorWorld.player))])
        guard answer.isMet else {
            world.perform([.line("frank", answer.words, .suspicious)] + (tries > 1 ? [.line("frank", current.kind.tip.said, .warm)] : []))
            isTipped = isTipped || tries > 1
            return
        }
        world.floor.now("frank", [.gesture("gestic_presentation_left_01", 2)])
        world.perform([.line("frank", answer.words, .warm)])
        liked = keepsake
        close(with: tries == 1 ? 1 : tries == 2 ? 0.7 : tries == 3 ? 0.5 : 0.35, &world)
    }

    private mutating func close(with share: Double, _ world: inout FloorWorld) {
        results.append(share)
        wish += 1
        (hasAsked, open) = (false, nil)
        (world.title, world.hint) = ("", "")
    }

    private func judged() -> FloorVerdict {
        let done = results.count { $0 >= 0.3 }, first = results.count { $0 == 1 }, found = spots.count { $0.looks > 0 }
        var notes = [
            SheetNote("What Frank wanted", results.reduce(0, +) / Double(max(1, wishes.count)), say("\(done) of \(wishes.count), and \(first) of them at once"), weight: 6, good: "You never touched anything without knowing what for. That is directing.",
                      bad: "You touched the lamps before you knew what for. Ask first what somebody should feel."),
            SheetNote("Tried out", Double(tried.count) / 6, say("\(tried.count) ways to do it"), weight: 2, good: "You tried a lot. So you know why you decide.", bad: "You stopped too early. Behind every button on that desk is a film that nobody has seen yet."),
        ]
        if !spots.isEmpty {
            notes.append(SheetNote("Where the film camera stood", Double(found) / Double(min(3, spots.count)), say("\(found) of \(spots.count) places"), weight: 2, good: "You stood where they stood. One learns more there than from any book.",
                                   bad: "There are crosses on the floor. Stand on one of them, and the film tells you why it looks from there."))
        }
        return FloorVerdict(notes, by: "frank")
    }

    // MARK: Hands

    public mutating func act(_ act: FloorAct, on prompt: FloorPrompt?, _ world: inout FloorWorld) -> Bool {
        switch act {
        case let .pick(id):
            pick(id, &world)
            return true
        case .finder, .leave:
            guard visit != nil else { return false }
            stepBack(&world)
            return true
        case .use:
            guard let prompt else { return false }
            let (kind, rest) = SetDay.split(prompt.id)
            switch kind {
            case "place":
                if rest == "leave" { stepBack(&world) } else if let i = Int(rest) { look(from: i, &world) }
            case "mind": read(rest, &world)
            case "desk": open = Variation.Station(rawValue: rest)
            default: return false
            }
            return true
        default: return false
        }
    }

    private mutating func pick(_ id: String, _ world: inout FloorWorld) {
        let (kind, rest) = SetDay.split(id)
        switch kind {
        case "station":
            let station = Variation.Station(rawValue: rest)
            if open == nil { lookAtScene(world) }
            open = open == station ? nil : station
            card = nil
            asksAt = asksAt.isFinite ? min(asksAt, world.time + 1.2) : asksAt
        case "way":
            let (station, way) = SetDay.split(rest)
            if let station = Variation.Station(rawValue: station), scene.variation(station, way) != nil { choose(station, way, &world) }
        case "about":
            isComparing = false
            change(&world) { $0.about = rest == Version.film ? nil : rest }
        case "reel": wind(rest, &world)
        case "compare": change(&world) { _ in }; isComparing.toggle(); cuts = scene.jumps(shown)
        case "everywhere": isEverywhere.toggle()
        case "reset":
            isComparing = false
            change(&world) { $0 = Version() }
        case "show": show(&world)
        case "tip": tip(&world)
        case "skip": if current != nil { world.stopPerforming(); close(with: 0.1, &world) }
        case "close": (open, card) = (nil, nil)
        case "enough": verdict = judged()
        default: break
        }
    }

    private mutating func choose(_ station: Variation.Station, _ way: String, _ world: inout FloorWorld) {
        (isComparing, open) = (false, station)
        if way != Version.film { tried.insert("\(station.rawValue).\(way)") }
        guard version[station] != way else { return }
        change(&world) {
            $0[station] = way
            // Whoever stays with one of them has no cuts to choose, so the last word counts.
            if station == .cuts { $0.about = nil }
        }
        if [.light, .hour].contains(station) { world.noise(.breaker, at: world.lamps.first { $0.id.hasPrefix(InsideScene.key) }?.position) }
    }

    /// Something else is wanted. The camera goes there without a cut, as long as it looks at the same one.
    private mutating func change(_ world: inout FloorWorld, _ change: (inout Version) -> Void) {
        guard let time = world.living?.time else { return }
        let before = scene.subject(shown, at: time)
        if world.isPerforming, hasAsked { world.stopPerforming() }
        change(&version)
        cuts = scene.jumps(shown)
        isMet = !version.isFilm && current.map { scene.answer($0, version, at: moments).isMet } == true
        picture = scene.subject(shown, at: time) == before ? scene.picture(shown, at: time) : -1
    }

    /// The buttons of a tape machine.
    private mutating func wind(_ way: String, _ world: inout FloorWorld) {
        let (kind, rest) = SetDay.split(way)
        switch kind {
        case "pause": isRunning.toggle()
        case "slow": isSlow.toggle(); isRunning = true
        case "top": world.living?.go(to: 0); isRunning = true
        case "at": if let share = Double(rest) { world.living?.go(to: share) }
        default: break
        }
    }

    // MARK: Through the camera of the film

    private mutating func look(from i: Int, _ world: inout FloorWorld) {
        guard spots.indices.contains(i), visit == nil, let living = world.living, !spots[i].place.visits.isEmpty else { return }
        let all = spots[i].place.visits, piece = all[spots[i].looks % all.count]
        spots[i].looks += 1
        visit = Visit(spot: i, piece: piece, before: living.share, wasRunning: isRunning, since: world.time)
        world.stopPerforming()
        isRunning = true
        world.living?.go(to: share(of: piece.from))
        world.isInFinder = true
        card = (.init(title: spots[i].place.name.said, text: piece.why.said), spots[i].at, .infinity)
        tape(&world)
    }

    private mutating func stepBack(_ world: inout FloorWorld) {
        guard let visit else { return }
        self.visit = nil
        world.isInFinder = false
        world.living?.go(to: visit.before)
        isRunning = visit.wasRunning
        // The words stay for a moment, so that one can read them to the end.
        card?.until = world.time + 6
        cuts = scene.jumps(shown)
    }

    private func share(of time: Double) -> Double { (time - scene.work.range.lowerBound) / max(0.1, scene.work.range.upperBound - scene.work.range.lowerBound) }

    /// What somebody in the scene wants. It is what a director tells an actor, and no line of the film.
    private mutating func read(_ part: String, _ world: inout FloorWorld) {
        guard let want = Staging.of(film.script.id).wants[part], let body = world.people[part] else { return }
        card = (.init(title: say("What \(name(part).within) wants"), text: want.said), SIMD2(body.chest.x, body.chest.z), world.time + 14)
    }

    // MARK: One moment

    public mutating func step(_ dt: Float, _ world: inout FloorWorld) {
        guard var living = world.living else { return }
        // First they play for a moment, and whoever cannot wait gets the wish when they touch something. Nobody asks for anything while somebody learns
        // to walk, or talks to somebody else.
        let isTalking = !world.choices.isEmpty
        if !hasAsked, !world.isPerforming, visit == nil {
            if world.isTaught || isTalking { asksAt = world.time + 1.5 } else if asksAt == .infinity { asksAt = world.time + (results.isEmpty ? 6 : 2.5) } else if world.time >= asksAt { ask(&world) }
        }
        // What they have said stays there to be read when they are done.
        if hasAsked, let current, world.hint.isEmpty, !world.isPerforming { world.hint = current.ask.said }
        if visit != nil, !world.isInFinder { stepBack(&world); living = world.living ?? living }
        (living.isRunning, living.isSlow) = (isRunning, isSlow)
        if played != shown[.acting], let play = scene.play(shown) { (living.play, played) = (play, shown[.acting]) }
        // Nobody can listen to two people at once: while the director speaks, or anybody else to the player, the scene holds its breath.
        for sound in living.step(dt, isHeld: (world.isPerforming || isTalking) && visit == nil) {
            switch sound {
            case let .voice(part, beat, from): world.happenings.append(.line(part: part, beat: beat, from: from))
            case let .hush(part): world.happenings.append(.hush(part: part))
            case .again: if visit == nil { world.happenings.append(.blink) }
            }
        }
        // From one of the places of the film one sees its piece, again and again.
        if let piece = visit?.piece, living.time >= piece.to - 0.02 || living.time < piece.from - 0.05 { living.go(to: share(of: piece.from)) }
        world.living = living
        paint(dt, living, &world)
        turn(dt, &world)
        if let until = card?.until, let at = card?.at, visit == nil, world.time > until || simd_distance(at, world.place) > 3 { card = nil }
        // When nobody wants anything any more, an arrow leads to the next cross.
        let next = current == nil && !world.isPerforming && visit == nil ? nearest(world) : nil
        world.goal = next.map { FloorGoal(world.over(spots[$0].at), radius: Self.cross, "Here stood the film camera") }
        if current == nil, hasAsked, !world.isPerforming { world.title = next == nil ? "" : "Where did the film camera stand?" }
    }

    /// The nearest cross on which nobody has stood yet.
    private func nearest(_ world: FloorWorld) -> Int? { spots.indices.filter { spots[$0].looks == 0 }.min { simd_distance(spots[$0].at, world.place) < simd_distance(spots[$1].at, world.place) } }

    /// Camera, lamps, sky and print for this moment.
    private mutating func paint(_ dt: Float, _ living: LivingScene, _ world: inout FloorWorld) {
        // As high as the eyes, and an arm’s length ahead.
        if version[.light] == Variation.hand, !isComparing, visit == nil, let me = world.player {
            version.lamp = world.over(me.place) + SIMD3(sin(me.walker.facing) * 0.5, 1.6, cos(me.walker.facing) * 0.5)
        }
        let time = living.time, version = shown, isNew = living.hasJumped || marks.isEmpty
        // After a jump nobody has been drawn at their new place yet.
        let known = world.people.filter { marks[$0.key] != nil || scene.parts.contains($0.key) }, people = isNew || known.isEmpty ? scene.people(world.floor.troupe, at: time) : known
        guard !people.isEmpty else { return }
        settle(people, dt, isNew: isNew)
        let settled = scene.settled(version), key = "\(settled[.hour])/\(settled[.light])"
        open(key, settled, people, world)
        let setup = scene.setup(version, at: time, people: people, marks: marks, exposure: irises[key])
        let now = scene.picture(version, at: time), isCut = isNew || now != picture || dt == 0
        picture = now
        var camera = isCut || scene.isWhipping(version, at: time) ? setup.camera : Self.glide(world.camera, to: setup.camera, 1 - exp(-dt / 0.17))
        camera.support = .sticks
        world.camera = camera
        world.lamps = isNew || dt == 0 ? setup.state.lights : Self.glide(world.lamps, to: setup.state.lights, 1 - exp(-dt / 0.14))
        world.look = .init(atmosphere: setup.state.atmosphere, practicals: setup.state.practicals, grade: setup.grade, isEverywhere: isEverywhere)
        world.isCameraHidden = settled[.camera] == "eyes" || world.isInFinder
        var unseen = Set(world.floor.people.map(\.id)).union(scene.hidden(version, at: time))
        // Whoever looks through a camera stands behind it, and right in front of the glass one sees nothing but a back.
        if !world.isInFinder, world.distance(to: camera.position) > 0.75 { unseen.remove(FloorWorld.player) }
        world.unseen = unseen
        isInPicture = !unseen.contains(FloorWorld.player) && world.sees(world.place, FilmFrame(camera)) && (world.people[FloorWorld.player].map { !scene.isCovered(camera.position, $0.eyes) } ?? false)
        // What it does to somebody who looks at it.
        let about = scene.subject(version, at: time), felt = scene.impression(setup, settled, people: people, about: about), share = isNew || dt == 0 ? 1 : 1 - exp(-Double(dt) / 0.22), targets = visit == nil && hasAsked ? current?.kind.targets ?? [:] : [:]
        for needle in Impression.Needle.allCases { feeling[needle] += (felt[needle] - feeling[needle]) * share }
        world.gauges = Impression.Needle.allCases.map { FloorGauge($0.rawValue, $0.name, feeling[$0], good: targets[$0] ?? 0 ... 1, text: $0.word(feeling[$0]).said) }
    }

    /// A lamp waits until somebody has really gone somewhere else, and only then it follows them.
    private mutating func settle(_ people: People, _ dt: Float, isNew: Bool) {
        if isNew { (marks, heads, away) = (people, people.mapValues(\.eyes), [:]) }
        for (part, face) in people {
            guard let mark = marks[part], dt > 0 else { continue }
            let speed = simd_distance(heads[part] ?? face.eyes, face.eyes) / dt, isElsewhere = simd_distance(mark.eyes, face.eyes) > 0.4 || simd_dot(mark.facing, face.facing) < 0.7
            heads[part] = face.eyes
            away[part] = isElsewhere && speed < 0.35 ? away[part, default: 0] + dt : 0
            if away[part, default: 0] > 0.6 { (marks[part], away[part]) = (face, 0) }
        }
    }

    /// The iris follows the light when somebody has changed the hour, a few times a second and never at once.
    private mutating func open(_ key: String, _ version: Version, _ people: People, _ world: FloorWorld) {
        guard let wish = scene.wish(version) else { return }
        guard key == iris else { (iris, readAt) = (key, world.time + 0.45); return }
        guard world.time >= readAt else { return }
        readAt = world.time + 0.25
        var state = scene.film
        state.camera = world.camera
        let reading = StageReading(state: state, people: people, meters: world.meters), stops = people.keys.compactMap { Metric.faceStops($0).value(reading) }
        guard let brightest = stops.max() else { return }
        let now = max(stops.reduce(0, +) / Double(stops.count), brightest - 1)
        if abs(now - wish) > 0.2 { irises[key] = AutoCrew.expose(world.camera.exposure, faceStops: now, target: wish) }
    }

    static func glide(_ from: CameraState, to: CameraState, _ share: Float) -> CameraState {
        var out = to
        out.position = simd_mix(from.position, to.position, SIMD3(repeating: share))
        out.yaw = from.yaw + Walker.difference(from.yaw, to.yaw) * share
        out.pitch = from.pitch + (to.pitch - from.pitch) * share
        out.roll = from.roll + (to.roll - from.roll) * share
        out.focalLength = from.focalLength * pow(to.focalLength / from.focalLength, Double(share))
        out.focusDistance = from.focusDistance + (to.focusDistance - from.focusDistance) * Double(share)
        return out
    }

    /// Lamps walk to their new places, come up and go down.
    static func glide(_ from: [FilmLight], to: [FilmLight], _ share: Float) -> [FilmLight] {
        let old = Dictionary(from.map { ("\($0.id)/\($0.fixture)", $0) }) { a, _ in a }, wanted = Set(to.map { "\($0.id)/\($0.fixture)" }), k = Double(share)
        var out = to.map { lamp -> FilmLight in
            var new = lamp
            guard let was = old["\(lamp.id)/\(lamp.fixture)"] else { new.dimmer *= k; return new }
            let dimmer = was.isOn ? was.dimmer : 0
            new.dimmer = abs(lamp.dimmer - dimmer) < 0.002 ? lamp.dimmer : dimmer + (lamp.dimmer - dimmer) * k
            guard simd_distance(was.position, lamp.position) > 0.004 || abs(Walker.difference(was.yaw, lamp.yaw)) + abs(was.pitch - lamp.pitch) > 0.002 else { return new }
            new.position = simd_mix(was.position, lamp.position, SIMD3(repeating: share))
            new.yaw = was.yaw + Walker.difference(was.yaw, lamp.yaw) * share
            new.pitch = was.pitch + (lamp.pitch - was.pitch) * share
            return new
        }
        for lamp in from where lamp.isOn && !wanted.contains("\(lamp.id)/\(lamp.fixture)") {
            var dying = lamp
            dying.dimmer *= 1 - k
            if dying.dimmer > 0.004 { out.append(dying) }
        }
        return out
    }

    // MARK: What there is

    public func prompts(_ world: FloorWorld) -> [FloorPrompt] {
        if visit != nil { return [FloorPrompt("place.leave", "Step back from the camera", at: world.camera.position)] }
        guard !world.isInFinder else { return [] }
        let near = spots.indices.map { ($0, simd_distance(spots[$0].at, world.place)) }.filter { $0.1 < 0.95 }.sorted { $0.1 < $1.1 }
        var out = near.map { FloorPrompt("place.\($0.0)", "Look as the film looked", at: world.over(spots[$0.0].at, 1.2)) }
        // Whoever stands on a cross wants to look, even if a lamp or an actor is closer to their hands.
        if let on = near.first, on.1 < Self.cross { return [out[0]] }
        for part in scene.parts { if let body = world.people[part], world.distance(to: body.chest) < 1.5 { out.append(FloorPrompt("mind.\(part)", "Read the thoughts of", name(part).within, at: body.chest)) } }
        if let lamp = world.lamps.filter({ $0.id != InsideScene.held && world.distance(to: $0.position) < 1.2 && $0.position.y > 0.6 }).min(by: { world.distance(to: $0.position) < world.distance(to: $1.position) }) { out.append(FloorPrompt("desk.light", "Move this lamp", at: SIMD3(lamp.position.x, 1.3, lamp.position.z))) }
        return out
    }

    public var isBusy: Bool { false }

    public var board: InsideBoard {
        var out = InsideBoard()
        out.stations = stations
        out.changed = version.changed
        if let open, visit == nil {
            (out.open, out.ways) = (open, scene.variations(open))
            // While one compares, the desk shows what the film did.
            out.way = scene.variation(open, shown[open])
            if scene.settled(version) != version, [.light, .hour].contains(open), !isComparing { out.note = "Nobody lights against the sun. So it has just gone down.".said }
            if open == .print, scene.story.prints.first(where: { $0.id == shown[.print] })?.isOriginal == false { out.note = "The film itself did not look like this. These colours are ours.".said }
        }
        out.parts = scene.parts.map { .init(id: $0, name: name($0)) }
        out.about = version.about
        out.card = card?.card
        (out.isRunning, out.isSlow, out.isComparing, out.isEverywhere, out.isInPicture) = (isRunning, isSlow, isComparing, isEverywhere, isInPicture)
        out.isVisiting = visit != nil
        out.wish = current == nil ? nil : wish + 1
        (out.wishes, out.isHeard, out.wished) = (wishes.count, hasAsked, hasAsked ? current?.about : nil)
        (out.step, out.help) = (step, help)
        (out.found, out.places) = (spots.count { $0.looks > 0 }, spots.count)
        let range = scene.work.range, long = max(0.1, range.upperBound - range.lowerBound)
        out.cuts = cuts.map { ($0 - range.lowerBound) / long }
        return out
    }

    public mutating func end(_ world: inout FloorWorld) {
        for part in scene.parts { world.happenings.append(.hush(part: part)) }
        (world.living, world.look, world.unseen, world.isCameraHidden) = (nil, nil, [], false)
        world.tape.removeAll { $0.id.hasPrefix("place.") }
        if let before { (world.camera, world.lamps) = (before.camera, before.lamps) }
        if SetDay.double(for: cast, in: film.script) != nil, let me = world.player { world.floor.add(FloorWorld.player, cast: cast, isFemale: CastMember.named(cast).isFemale, at: me.place, facing: me.walker.facing) }
    }

    // MARK: Somebody who has done this for years

    public func expert(_ world: FloorWorld) -> FloorMove {
        if let visit { return world.time - visit.since > 3 ? FloorMove(.use, on: "place.leave") : FloorMove() }
        guard !world.isPerforming, hasAsked else { return FloorMove() }
        if let current {
            let wanted = scene.solution(to: current)
            // First back to the film, and then one thing after the other. Otherwise nobody knows what did it.
            for isBack in [true, false] {
                for station in stations where version[station] != wanted[station] && (wanted[station] == Version.film) == isBack { return FloorMove(.pick("way.\(station.rawValue).\(wanted[station])")) }
            }
            if version.about != wanted.about { return FloorMove(.pick("about.\(wanted.about ?? Version.film)")) }
            return FloorMove(.pick("show"))
        }
        guard let next = nearest(world) else { return FloorMove(.pick("enough")) }
        let gap = marks.values.map { SIMD2($0.eyes.x, $0.eyes.z) - world.place }.min { simd_length($0) < simd_length($1) } ?? SIMD2(0, 1), look = SIMD2(atan2(-gap.x, -gap.y), Float(-0.12))
        if let go = world.stepping(to: spots[next].at, within: 0.45) { return FloorMove(go: go, look: look) }
        return FloorMove(.use, on: "place.\(next)", look: look)
    }
}
