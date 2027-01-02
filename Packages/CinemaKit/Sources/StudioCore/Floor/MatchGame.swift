import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// The minutes after a break. Somebody has moved things, and in the finished film they would jump from one take to the next.
/// The player has a photograph of the last take, finds what is different, and puts it back to where it was, to the hand's breadth.
public struct MatchGame: FloorGame {
    enum Phase: Equatable { case brief, search, place, check, notes, over }

    /// What can have become of something since the last take.
    enum Change: String, CaseIterable, Hashable, Sendable { case moved, turned, state, gone, extra }

    /// One of the things in the picture, with its place in the photograph and the one that it has now.
    struct Piece: Hashable, Sendable {
        var id: String
        var model: String
        var name: String
        /// Where it belongs. Something that was not in the last take belongs nowhere.
        var right: Exhibit?
        var now: Exhibit?
        var change: Change?
        var feet = SIMD2<Float>.zero
        /// From how far one can lay a hand on it.
        var reach: Float = 1.2
        var isDone = false
        /// How well it lies there again: 1 to the hand's breadth, 0.5 nearly.
        var share = 0.0
        /// An arrow has shown it.
        var isShown = false
        /// Somebody has laid hands on it although it was right.
        var isTouched = false
    }

    public let task = FloorTask.named("set.match")!
    let film: SceneWork
    let story: Story
    let cast: String
    private let surfaces: Surfaces?
    private(set) var phase = Phase.brief
    public private(set) var verdict: FloorVerdict?
    private var best: FloorVerdict?
    private var final: FloorVerdict?
    private(set) var pieces: [Piece] = []
    private var round = 0
    private var limit = 150.0
    private var left = 150.0
    /// When the last thing was put right.
    private var since = 0.0
    private var hasHinted = false
    /// The thing in the arms of the player, which was gone from the picture.
    private var carried: Int?
    /// The thing under the finger, how often it was said to be right, and how the film camera looked before.
    private var placed: Int?
    /// Where the finger wants it. That may be a place where it would fall down, and then it waits at the edge.
    private var wanted = SIMD2<Float>.zero
    private var tries = 0
    /// The thing to which the player has just walked. Whatever else lies there waits.
    private var aimed: Int?
    private var flips = 0
    private var turnOver = 0.0

    /// Within this it lies where it lay, and within that nobody in the last row sees it.
    static let exact: (far: Float, turn: Float) = (0.06, 10 * .pi / 180), near: (far: Float, turn: Float) = (0.15, 25 * .pi / 180)
    /// Where the eyes point while a hand moves something: straight on.
    private static let level: Float = -0.14

    init(_ film: SceneWork, story: Story, cast: String, surfaces: Surfaces?) { (self.film, self.story, self.cast, self.surfaces) = (film, story, cast, surfaces) }

    public var isBusy: Bool { phase != .notes }
    public var ownsFinder: Bool { phase == .place || phase == .check }
    /// The things that are not as they were in the last take.
    var wrong: [Int] { pieces.indices.filter { pieces[$0].change != nil } }
    var found: Int { wrong.count(where: { pieces[$0].isDone }) }
    var isSearching: Bool { phase == .search }

    // MARK: What lies there

    /// A thing that can lie in a picture: how much room it takes, whether one sees which way it looks, and whether it has a face.
    struct Kind: Sendable {
        var name: String
        var radius: Float
        var turns: Bool
        var hasFace = false
    }

    static let kinds: [String: Kind] = [
        "cup": Kind(name: "the paper cup", radius: 0.05, turns: false), "mobile": Kind(name: "the mobile phone", radius: 0.09, turns: true),
        "mug": Kind(name: "the mug", radius: 0.075, turns: true), "tin": Kind(name: "the tin mug", radius: 0.075, turns: true), "bottle": Kind(name: "the bottle", radius: 0.045, turns: false),
        "canteen": Kind(name: "the canteen", radius: 0.12, turns: true), "book": Kind(name: "the book", radius: 0.12, turns: true), "letter": Kind(name: "the letter", radius: 0.12, turns: true),
        "hat": Kind(name: "the hat", radius: 0.145, turns: false), "phone": Kind(name: "the telephone", radius: 0.12, turns: true, hasFace: true), "clock": Kind(name: "the clock", radius: 0.06, turns: true, hasFace: true),
        "reel": Kind(name: "the film reel", radius: 0.19, turns: false), "photo": Kind(name: "the picture frame", radius: 0.085, turns: true, hasFace: true), "news": Kind(name: "the newspaper", radius: 0.165, turns: true),
        "torch": Kind(name: "the torch", radius: 0.1, turns: true), "candle": Kind(name: "the candle", radius: 0.07, turns: false), "vase": Kind(name: "the vase", radius: 0.065, turns: false),
    ]

    /// What belongs to the scene, by the place where it plays. The first ones lie there first.
    private static let belongings: [String: [String]] = [
        "office": ["clock", "letter", "phone", "book", "hat", "bottle", "photo", "mug"], "alley": ["bottle", "news", "torch", "hat", "tin", "book", "candle"], "living": ["clock", "book", "news", "photo", "vase", "mug", "letter"],
        "desert": ["canteen", "book", "candle", "torch", "tin", "letter", "hat"], "stage": ["candle", "letter", "book", "photo", "tin", "hat", "vase"], "cafe": ["news", "mug", "clock", "book", "hat", "bottle", "vase"],
        "interview": ["phone", "clock", "mug", "news", "book", "photo", "hat"], "ward": ["clock", "news", "book", "vase", "letter", "mug", "hat"], "yard": ["candle", "book", "news", "tin", "letter", "bottle", "hat"],
        "school": ["clock", "book", "letter", "news", "mug", "candle", "hat"], "roof": ["candle", "letter", "torch", "book", "canteen", "bottle", "hat"], "bureau": ["clock", "letter", "book", "photo", "mug", "news", "bottle"],
        "parlour": ["book", "letter", "candle", "clock", "news", "photo", "mug"], "cinema": ["news", "hat", "book", "bottle", "letter", "candle", "mug"],
        "vault": ["letter", "candle", "book", "hat", "bottle", "vase", "photo"], "castle": ["candle", "letter", "book", "hat", "vase", "bottle", "photo"],
        "tower": ["bottle", "book", "letter", "candle", "hat", "mug", "photo"], "premiere": ["hat", "letter", "photo", "news", "book", "vase", "bottle"], "florist": ["news", "vase", "hat", "book", "letter", "bottle", "mug"],
    ]

    /// A place where something could lie: on a piece of furniture, or on the floor.
    private struct Spot {
        var at: SIMD3<Float>
        var isOnFloor: Bool
        /// Where it is in the view of the camera: to the side, up, and how far away.
        var side: Float
        var up: Float
        var away: Float
    }

    // MARK: Getting ready

    public mutating func begin(_ world: inout FloorWorld) {
        for lamp in film.state.lights { world.light(lamp) }
        lay(&world)
        brief(&world, [.line("anna", "Everybody is back from the break, and somebody has touched things.".said, .suspicious)])
    }

    private mutating func brief(_ world: inout FloorWorld, _ first: [FloorWorld.Step]) {
        phase = .brief
        world.title = task.title
        world.hint = Self.rule
        world.isFeedWanted = true
        world.perform(first + [.noise(.shutter), .line("anna", say("Here is a photograph of the last take. \(wrong.count) things are different now. Put them back to where they were."), .determined)])
    }

    private static let rule = "The little picture is the last take. Whatever is different would jump in the film."

    /// Puts the things of the scene up as they were in the last take, takes the photograph, and then changes some of them.
    private mutating func lay(_ world: inout FloorWorld) {
        clear(&world)
        (pieces, carried, placed) = ([], nil, nil)
        // Nobody from the crew is in a film.
        world.unseen = Set(world.floor.people.map(\.id))
        for (i, table) in world.plan.tables.enumerated() {
            world.things.append(Exhibit(id: "match.table.\(i)", item: "table", model: "folding", position: world.over(table.place), turn: table.facing))
        }
        let count = round == 0 ? 4 : 5, lens = Self.lens(film, world), spots = choose(from: spots(&world, lens), count: count + 3, &world)
        world.camera = Self.framed(spots.map(\.at), from: lens)
        dress(spots, count: count, &world)
        for i in pieces.indices { stand(&pieces[i], world) }
        world.photograph = world.things.filter { !$0.id.hasPrefix("match.piece.") } + pieces.compactMap(\.right)
        show(&world)
        limit = round == 0 ? 160 : 130
        left = limit
    }

    /// The camera of the wide picture, before anybody has seen what is in it.
    private static func lens(_ film: SceneWork, _ world: FloorWorld) -> CameraState {
        var camera = Tracking(.master, who: "bruno", script: film.script, world: world, stock: film.state.camera).pictures(of: film.script, world: world, stock: film.state.camera).first ?? world.camera
        camera.support = .sticks
        return camera
    }

    /// The middle of what the camera sees near by: where the people are, unless they are far away.
    static func heart(_ film: SceneWork, _ world: FloorWorld) -> SIMD2<Float> {
        let marks = film.script.marks.keys.sorted().compactMap { film.script.mark($0, in: world.manifest) }.map { SIMD2($0.position.x, $0.position.z) }, camera = lens(film, world)
        let from = SIMD2(camera.position.x, camera.position.z), middle = marks.isEmpty ? from + SIMD2(-sin(camera.yaw), -cos(camera.yaw)) * 3 : marks.reduce(.zero, +) / Float(marks.count)
        let gap = middle - from, far = simd_length(gap)
        return far > 3.2 ? from + gap / far * 3.2 : middle
    }

    /// The same place, and a lens that has all of these in the picture and little besides.
    private static func framed(_ places: [SIMD3<Float>], from camera: CameraState) -> CameraState {
        guard !places.isEmpty else { return camera }
        var out = camera
        for _ in 0 ..< 3 {
            // The middle between the outermost ones, and not the average, or one of them stands at the edge.
            let ways = places.map { place -> SIMD2<Float> in
                let gap = place + SIMD3(0, 0.08, 0) - out.position
                return SIMD2(Walker.difference(out.yaw, atan2(-gap.x, -gap.z)), atan2(gap.y, simd_length(SIMD2(gap.x, gap.z))) - out.pitch)
            }
            let low = ways.reduce(ways[0]) { simd_min($0, $1) }, high = ways.reduce(ways[0]) { simd_max($0, $1) }
            out.yaw += (low.x + high.x) / 2
            out.pitch += (low.y + high.y) / 2
        }
        out.focalLength = 16
        // As long a lens as still leaves room round them.
        while out.focalLength < 75 {
            var next = out
            next.focalLength *= 1.06
            let view = CameraGeometry(next)
            guard places.allSatisfy({ place in view.project(place).map { (0.12 ... 0.88).contains($0.frame.x) && (0.16 ... 0.84).contains($0.frame.y) } ?? false }) else { break }
            out = next
        }
        out.focusDistance = Double(places.map { simd_distance($0, out.position) }.reduce(0, +) / Float(places.count))
        return out
    }

    /// Every place that the camera could have in its picture and that a hand gets to.
    private func spots(_ world: inout FloorWorld, _ camera: CameraState) -> [Spot] {
        let marks = film.script.marks.keys.compactMap { film.script.mark($0, in: world.manifest) }.map { SIMD2($0.position.x, $0.position.z) }
        let reach = world.floor.ground, copy = world, lens = camera.position
        func spot(_ at: SIMD3<Float>, isOnFloor: Bool) -> Spot? {
            let gap = at - lens, flat = simd_length(SIMD2(gap.x, gap.z)), side = Walker.difference(camera.yaw, atan2(-gap.x, -gap.z))
            guard (1.3 ... 5).contains(flat), abs(side) < 0.85 else { return nil }
            let place = SIMD2(at.x, at.z), feet = reach.nearest(place)
            guard simd_distance(feet, place) < 0.95, surfaces?.sees(at + SIMD3(0, 0.07, 0), from: lens) != false else { return nil }
            return Spot(at: at, isOnFloor: isOnFloor, side: side, up: atan2(gap.y, flat), away: flat)
        }
        var out = (surfaces?.places(radius: 0.13) ?? []).compactMap { spot($0, isOnFloor: false) }
        // On the floor there is room everywhere, but nobody lays a letter on a mark, or where somebody would step on it.
        let middle = Self.heart(film, world)
        for ring in [Float(0.7), 1, 1.3, 1.7, 2.1, 2.6, 3.1] {
            for step in 0 ..< 18 {
                let angle = Float(step) / 18 * 2 * .pi, place = middle + SIMD2(sin(angle), cos(angle)) * ring, at = copy.over(place, copy.plan.cloth)
                guard copy.isClear(place, radius: 0.24), surfaces?.isOpen(place, radius: 0.16, over: at.y) != false, marks.allSatisfy({ simd_distance($0, place) > 0.5 }) else { continue }
                if let new = spot(at, isOnFloor: true) { out.append(new) }
            }
        }
        out.shuffle(using: &world.dice)
        // Whoever cannot walk there cannot put anything back. That takes longest to find out, so it comes last.
        let walks = world.walks(to: out.map { reach.nearest(SIMD2($0.at.x, $0.at.z)) }, from: world.place)
        return zip(out, walks).compactMap { $1 == nil ? nil : $0 }
    }

    /// The part of the set where most of them fit into one picture that is not too wide, and there as many as are needed: on the furniture first.
    private func choose(from all: [Spot], count: Int, _ world: inout FloorWorld) -> [Spot] {
        func pick(round middle: Float, _ wide: Float) -> [Spot] {
            var out: [Spot] = []
            for isOnFloor in [false, true] {
                for spot in all where spot.isOnFloor == isOnFloor && abs(spot.side - middle) < wide && out.count < count {
                    // Far enough from each other for a hand, and in the picture as well.
                    if out.allSatisfy({ simd_distance($0.at, spot.at) > (isOnFloor ? 0.6 : 0.42) && (abs($0.side - spot.side) > 0.07 || abs($0.up - spot.up) > 0.07) }) { out.append(spot) }
                }
            }
            return out
        }
        func worth(_ spots: [Spot]) -> Float { spots.reduce(0) { $0 + ($1.isOnFloor ? 0.7 : 1) + 0.35 / max(1, $1.away) } }
        var best: [Spot] = []
        for wide in [Float(0.3), 0.42, 0.6, 0.85] {
            for step in -7 ... 7 {
                let now = pick(round: Float(step) * 0.08, wide)
                if worth(now) > worth(best) { best = now }
            }
            if best.count >= count { break }
        }
        return best
    }

    /// Hands the things out to the places, and changes as many of them as the round wants.
    private mutating func dress(_ spots: [Spot], count: Int, _ world: inout FloorWorld) {
        let set = world.manifest.id.replacingOccurrences(of: HallBuilder.suffix, with: ""), lens = world.camera.position
        var models = Self.belongings[set] ?? Self.belongings["stage"]!, free = spots
        // The place for the stranger is kept free: nothing was there in the last take.
        let stranger = free.count > count ? free.removeLast() : nil
        for (i, spot) in free.enumerated() where !models.isEmpty {
            // Something with a face, or something that stands, belongs on a table. What lies flat is well on a floor.
            let k = models.firstIndex { model in !spot.isOnFloor || !(Self.kinds[model]?.hasFace ?? false) && model != "vase" } ?? 0, model = models.remove(at: k)
            guard let kind = Self.kinds[model] else { continue }
            let toLens = atan2(lens.x - spot.at.x, lens.z - spot.at.z), turn = kind.hasFace ? toLens + Float.random(in: -0.35 ... 0.35, using: &world.dice) : Float.random(in: -.pi ... .pi, using: &world.dice)
            var thing = Exhibit(id: "match.piece.\(i)", item: "prop", model: model, position: spot.at, turn: turn)
            if model == "clock" { Self.set(&thing, minutes: Int.random(in: 13 ... 131, using: &world.dice) * 5) }
            pieces.append(Piece(id: thing.id, model: model, name: kind.name, right: thing, now: thing))
        }
        // Nothing but the dice changes in here, so the questions go to a copy.
        let place = world
        var open = Set(pieces.indices)
        func take(_ suits: (Piece) -> Bool, _ dice: inout Dice) -> Int? {
            let all = open.sorted().filter { suits(pieces[$0]) }
            guard !all.isEmpty else { return nil }
            let i = all[Int(dice.next() % UInt64(all.count))]
            open.remove(i)
            return i
        }
        // Each kind of mistake once, and then once more whatever is left.
        var wanted: [Change] = [.moved, .turned] + ([.state, .gone, .extra] as [Change]).shuffled(using: &world.dice) + [.moved, .turned, .gone]
        while wrong.count < count, !wanted.isEmpty {
            let change = wanted.removeFirst()
            switch change {
            case .moved:
                guard let i = take({ $0.right.map { away(from: $0, Self.kinds[$0.model]?.radius ?? 0.1, pieces, place) != nil } ?? false }, &world.dice), let right = pieces[i].right, let aside = away(from: right, Self.kinds[right.model]?.radius ?? 0.1, pieces, place) else { continue }
                pieces[i].now?.position = aside
                pieces[i].change = .moved
            case .turned:
                guard let i = take({ Self.kinds[$0.model]?.turns == true }, &world.dice), let kind = Self.kinds[pieces[i].model] else { continue }
                let way = world.pick([Float(1), -1]), by = Float.random(in: 0.85 ... (kind.hasFace ? 1.2 : 2.4), using: &world.dice) * way
                pieces[i].now?.turn += by
                pieces[i].change = .turned
            case .state:
                guard let i = take({ $0.model == "clock" || $0.model == "candle" }, &world.dice) else { continue }
                if pieces[i].model == "clock", var clock = pieces[i].now {
                    let late = world.pick([95, 130, 200, 265])
                    Self.set(&clock, minutes: Self.minutes(clock) + late)
                    pieces[i].now = clock
                } else { pieces[i].now?.missing = ["flame"] }
                pieces[i].change = .state
            case .gone:
                guard !pieces.contains(where: { $0.change == .gone }), let table = world.plan.tables.first, let i = take({ _ in true }, &world.dice) else { continue }
                pieces[i].now?.position = world.over(table.place, 0.738)
                pieces[i].now?.turn = table.facing + 0.4
                pieces[i].change = .gone
            case .extra:
                guard let stranger else { continue }
                let model = world.pick(story.source == nil ? ["cup"] : ["cup", "mobile"]), id = "match.piece.extra"
                pieces.append(Piece(id: id, model: model, name: Self.kinds[model]?.name ?? "", right: nil, now: Exhibit(id: id, item: "prop", model: model, position: stranger.at, turn: 0.6), change: .extra))
            }
        }
    }

    /// What the hands of a clock show, in minutes after noon.
    private static func set(_ clock: inout Exhibit, minutes: Int) {
        let time = Float(minutes % 720)
        clock.moves = ["hour": time / 720, "minute": (time / 60).truncatingRemainder(dividingBy: 1)]
    }

    private static func minutes(_ clock: Exhibit) -> Int { Int(((clock.moves["hour"] ?? 0) * 720).rounded()) }

    /// Where it is when somebody has pushed it aside: a span or two away, on the same table or on the same piece of floor.
    private func away(from thing: Exhibit, _ radius: Float, _ all: [Piece], _ world: FloorWorld) -> SIMD3<Float>? {
        let place = SIMD2(thing.position.x, thing.position.z)
        // Along the picture first, because there everybody sees it.
        let turns: [Float] = [0, .pi, 0.35, .pi - 0.35, -0.35, .pi + 0.35, 0.8, .pi - 0.8, -0.8, .pi + 0.8, 1.2, -1.2, .pi - 1.2, .pi + 1.2, .pi / 2, -.pi / 2], view = CameraGeometry(world.camera)
        for far in [Float(0.3), 0.26, 0.36, 0.22] {
            for turn in turns {
                let angle: Float = world.camera.yaw + .pi / 2 + turn, to: SIMD2<Float> = place + SIMD2<Float>(sin(angle), cos(angle)) * far
                guard let at = rest(at: to, height: thing.position.y, radius: radius, world), surfaces?.sees(at + SIMD3<Float>(0, 0.07, 0), from: world.camera.position) != false, !all.contains(where: { $0.id != thing.id && Self.isNear($0, to, radius + 0.12) }), let seen = view.project(at) else { continue }
                if (0.04 ... 0.96).contains(seen.frame.x), (0.06 ... 0.94).contains(seen.frame.y) { return at }
            }
        }
        return nil
    }

    /// Something else lies there, or lay there in the last take.
    private static func isNear(_ piece: Piece, _ place: SIMD2<Float>, _ room: Float) -> Bool {
        for thing in [piece.right, piece.now] { if let thing, simd_distance(SIMD2(thing.position.x, thing.position.z), place) < room { return true } }
        return false
    }

    /// Where something comes to lie that is let go over this place, and nil where it would fall. `height` is that of the place it comes from.
    private func rest(at place: SIMD2<Float>, height: Float, radius: Float, _ world: FloorWorld) -> SIMD3<Float>? {
        let floor = world.over(place, world.plan.cloth)
        if let surfaces, height > floor.y + 0.12 { return surfaces.holds(place, radius: min(radius, 0.07), height: height) ? SIMD3(place.x, height, place.y) : nil }
        guard world.floor.ground.isFree(place, radius: 0.1), surfaces?.isOpen(place, radius: min(radius, 0.12), over: floor.y) != false else { return nil }
        return floor
    }

    /// Where somebody stands to reach it.
    private func stand(_ piece: inout Piece, _ world: FloorWorld) {
        guard let thing = piece.now ?? piece.right else { return }
        piece.feet = feet(at: thing.position, world)
        piece.reach = max(1.2, simd_distance(piece.feet, SIMD2(thing.position.x, thing.position.z)) + 0.4)
    }

    private func feet(at place: SIMD3<Float>, _ world: FloorWorld) -> SIMD2<Float> {
        let people: [Walker.Obstacle] = world.floor.people.filter { $0.id != FloorWorld.player && simd_distance($0.place, SIMD2(place.x, place.z)) < 2 }.map { Walker.Obstacle(at: $0.place, radius: 0.24) }
        let camera = Walker.Obstacle(at: SIMD2(world.camera.position.x, world.camera.position.z), radius: 0.3)
        return world.feet(at: SIMD2(place.x, place.z), from: world.place, others: people + [camera])
    }

    /// Everything where it is now. What is in the hands, or under a finger, is not among it.
    private func show(_ world: inout FloorWorld) {
        world.things.removeAll { $0.id.hasPrefix("match.piece.") }
        world.things += pieces.indices.filter { $0 != carried && $0 != placed }.compactMap { pieces[$0].now }
    }

    private func clear(_ world: inout FloorWorld) { world.things.removeAll { $0.id.hasPrefix("match.") } }

    // MARK: Looking

    private mutating func search(_ dt: Float, _ world: inout FloorWorld) {
        tick(dt, &world)
        help(&world)
        if found == wrong.count {
            check(&world, [.line("anna", "That was everything. Now look at both takes.".said, .warm)])
        } else if left <= 0 {
            check(&world, [.line("anna", "The time is over, the lamps are on again. Now look at both takes.".said, .determined)])
        }
    }

    private mutating func tick(_ dt: Float, _ world: inout FloorWorld) {
        left -= Double(dt)
        world.title = say("As it was: \(found) of \(wrong.count)")
        world.gauges = [FloorGauge("time", "Until the next take".said, max(0, left) / limit, good: 0.25 ... 1, text: say("\(max(0, Int(left.rounded(.up)))) seconds"))]
    }

    /// Whoever finds nothing for a while hears where to look, and later sees it.
    private mutating func help(_ world: inout FloorWorld) {
        if let carried, let right = pieces[carried].right {
            world.goal = FloorGoal(right.position, radius: 0.5, "Here it was")
            return
        }
        let past = world.time - since
        guard past > 40, !world.isInFinder, let i = wrong.filter({ !pieces[$0].isDone }).min(by: { far($0, world) < far($1, world) }) else { return }
        if !hasHinted, let change = pieces[i].change {
            hasHinted = true
            world.hint = Self.clue(change)
            if !world.isPerforming { world.perform([.line("anna", Self.clue(change).said)]) }
        }
        guard past > 60 else { return }
        pieces[i].isShown = true
        let aim = wrong.first { pieces[$0].isShown && !pieces[$0].isDone } ?? i
        world.goal = pieces[aim].now.map { FloorGoal($0.position, radius: 0.5, "Look here") }
    }

    private func far(_ i: Int, _ world: FloorWorld) -> Float { pieces[i].now.map { world.distance(to: $0.position) } ?? .infinity }

    private static func clue(_ change: Change) -> String {
        switch change {
        case .moved: "Look at the edges. One thing was nearer to one of them in the last take."
        case .turned: "One thing looks the other way now."
        case .state: "Everything lies where it lay, but not everything looks as it looked. What time was it in the last take, and what was burning?"
        case .gone: "Something is missing in the picture. Somebody has laid it on one of our tables."
        case .extra: "Count the things in the photograph. One more is standing there now."
        }
    }

    // MARK: Hands

    /// A hand on something. What was right stays there, and somebody says so.
    private mutating func take(_ i: Int, _ world: inout FloorWorld) {
        world.stopPerforming()
        switch pieces[i].change {
        case nil:
            pieces[i].isTouched = true
            world.perform([.line("anna", say("Leave it there, please: \(pieces[i].name.said). It lies exactly as it lay in the last take."), .determined)])
        case .extra:
            world.noise(.lift, at: pieces[i].now?.position)
            pieces[i].now = nil
            settle(i, share: 1, words: pieces[i].model == "mobile" ? "Thank you. Nobody in this story has ever seen such a telephone." : "Thank you. The whole world laughs about a paper cup that somebody forgot in a castle.", &world)
        case .state:
            let isClock = pieces[i].model == "clock"
            pieces[i].now = pieces[i].right
            world.noise(isClock ? .rustle : .lift, at: pieces[i].now?.position)
            settle(i, share: 1, words: isClock ? "Good. In the last take it was that time, and in the next one it is no later." : "Good. In a film a candle never goes out by itself. It has a length for every shot.", &world)
        case .gone:
            guard let thing = pieces[i].now else { return }
            carried = i
            show(&world)
            world.hold(FloorWorld.player, Held(thing, at: SIMD3(0, 1.02, 0.34), hands: [SIMD3(0.09, 0.03, 0), SIMD3(-0.09, 0.03, 0)]))
            world.burden = 0.9
            world.noise(.lift, at: thing.position)
            world.hint = "Where was it in the photograph?"
        case .moved, .turned: handle(i, &world)
        }
        if pieces[i].change != .gone { show(&world) }
    }

    /// It is right again, or as right as it gets.
    private mutating func settle(_ i: Int, share: Double, words: String, _ world: inout FloorWorld) {
        pieces[i].isDone = true
        pieces[i].share = share
        (since, hasHinted) = (world.time, false)
        (world.goal, world.hint) = (nil, Self.rule)
        show(&world)
        world.perform([.line("anna", words.said, share > 0.9 ? .warm : .neutral)])
    }

    /// The film camera comes nearer with a longer lens, and the thing goes where the finger goes.
    private mutating func handle(_ i: Int, _ world: inout FloorWorld) {
        guard let right = pieces[i].right, var thing = pieces[i].now else { return }
        if carried == i {
            // Out of the hands it comes down beside its place, and not on it.
            let radius = Self.kinds[thing.model]?.radius ?? 0.1, others = pieces.enumerated().filter { $0.offset != i }.map(\.element)
            thing.position = away(from: right, radius, others, world) ?? right.position
            thing.turn = right.turn + 1.1
            drop(&world)
        }
        (phase, placed, tries, aimed) = (.place, i, 0, nil)
        wanted = SIMD2(thing.position.x, thing.position.z)
        pieces[i].now = thing
        world.stopPerforming()
        show(&world)
        world.handled = thing
        world.goal = nil
        (world.burden, world.isInFinder, world.isPhotoUp) = (0, true, false)
        world.finder = Self.near([thing.position, right.position], world.camera)
        world.title = "Put it down as it was"
        world.hint = "Your finger moves it, and the wheel turns it. Look at the photograph in between."
        world.choices = [FloorChoice("done", "That is how it was")]
        straighten(&world)
        ring(&world)
    }

    /// The film camera from its own place, with a lens for one thing and a span or two round it.
    private static func near(_ places: [SIMD3<Float>], _ camera: CameraState) -> CameraState {
        var out = camera
        let middle = places.reduce(SIMD3<Float>.zero, +) / Float(places.count) + SIMD3(0, 0.06, 0), away = simd_distance(middle, camera.position)
        out.aim(at: middle)
        // A metre and a bit across.
        while out.focalLength < 135, CameraGeometry(out).tangent.x * 2 * away > 1.15 { out.focalLength *= 1.05 }
        out.focusDistance = Double(away)
        return out
    }

    /// The eyes go straight on again, so that a finger never comes to the end of its way.
    private func straighten(_ world: inout FloorWorld) { if let glass = world.finder { world.happenings.append(.look(yaw: glass.yaw, pitch: Self.level)) } }

    private func ring(_ world: inout FloorWorld) {
        guard let thing = world.handled else { return }
        let marks = 72, share = Double((thing.turn / (2 * .pi)).truncatingRemainder(dividingBy: 1)), value = share < 0 ? share + 1 : share
        world.wheel = FloorWheel("Turn it", min(1, value * Double(marks) / Double(marks - 1)), text: say("\(Int((value * 360).rounded()) % 360)°"), marks: (0 ..< marks).map { say("\($0 * 5)°") })
    }

    /// What the finger, the stick and the wheel do to the thing in the picture.
    private mutating func move(_ dt: Float, _ world: inout FloorWorld) {
        tick(dt, &world)
        world.title = "Put it down as it was"
        guard let placed, var thing = world.handled, let glass = world.finder else { return }
        let by = SIMD2(Walker.difference(glass.yaw, world.yaw), world.pitch - Self.level)
        straighten(&world)
        if !world.isPhotoUp {
            let view = CameraGeometry(glass), away = simd_distance(thing.position, glass.position), wide = view.tangent.x * 2 * away, high = view.tangent.y * 2 * away
            let right = SIMD2(cos(glass.yaw), -sin(glass.yaw)), ahead = SIMD2(-sin(glass.yaw), -cos(glass.yaw))
            // A step away from the lens is a small one in the picture, the more so the lower the camera stands.
            let slope = max(0.3, abs(glass.position.y - thing.position.y) / max(0.5, away))
            var way = right * (-by.x / 1.2 * 0.84 * wide) + ahead * (by.y / 0.58 * 0.84 * high / slope)
            way += world.lead.go * 0.2 * dt
            if simd_length(way) > 1e-5 {
                let here = SIMD2(thing.position.x, thing.position.z), radius = Self.kinds[thing.model]?.radius ?? 0.1
                wanted += way
                // The finger is never far ahead of it.
                let ahead = wanted - here, far = simd_length(ahead)
                if far > 0.3 { wanted = here + ahead / far * 0.3 }
                // At an edge it slides along, and nothing falls down. Behind a chair leg it goes on.
                let across = right * simd_dot(wanted - here, right)
                if let at = rest(at: wanted, height: thing.position.y, radius: radius, world) ?? rest(at: here + across, height: thing.position.y, radius: radius, world) ?? rest(at: wanted - across, height: thing.position.y, radius: radius, world) { thing.position = at }
            }
            thing.turn += Float(world.turned) * 2 * .pi
            if world.handled != thing { world.handled = thing; ring(&world) }
        }
        pieces[placed].now = world.handled
        if left <= 0 { release(placed, share: worth(placed), words: "", &world) }
    }

    /// How far it is from where it was: over the table, and round itself where one sees that.
    private func gap(_ i: Int) -> (far: Float, turn: Float) {
        guard let right = pieces[i].right, let now = pieces[i].now else { return (.infinity, 0) }
        let isRound = Self.kinds[right.model]?.turns == false
        return (simd_distance(SIMD2(right.position.x, right.position.z), SIMD2(now.position.x, now.position.z)), isRound ? 0 : abs(Walker.difference(right.turn, now.turn)))
    }

    private func worth(_ i: Int) -> Double {
        let gap = gap(i)
        return gap.far <= Self.exact.far && gap.turn <= Self.exact.turn ? 1 : gap.far <= Self.near.far && gap.turn <= Self.near.turn ? 0.5 : 0
    }

    private mutating func putDown(_ world: inout FloorWorld) {
        guard let placed else { return }
        let share = worth(placed), gap = gap(placed)
        tries += 1
        // To the hand's breadth is good enough, and then it may as well lie exactly there.
        if share == 1 { pieces[placed].now = pieces[placed].right }
        if share == 0, tries < 3 {
            world.stopPerforming()
            world.perform([.line("anna", (gap.far > Self.near.far ? "No. It was in another place. Look where the edge of the table is in the photograph." : "The place is right. But it looked another way.").said)])
            return
        }
        release(placed, share: share, words: share == 1 ? "Exactly like that. Nobody will ever know." : share > 0 ? "Nearly. In a cut one would see it, if one knew." : "We have to go on. Let us see whether anybody notices.", &world)
    }

    private mutating func release(_ i: Int, share: Double, words: String, _ world: inout FloorWorld) {
        placed = nil
        phase = .search
        world.noise(.put, at: pieces[i].now?.position)
        leave(&world)
        world.stopPerforming()
        if words.isEmpty { (pieces[i].isDone, pieces[i].share) = (share > 0, share); show(&world) } else { settle(i, share: share, words: words, &world) }
        stand(&pieces[i], world)
    }

    /// Back from the lens to the player's own eyes.
    private func leave(_ world: inout FloorWorld) {
        (world.handled, world.finder, world.wheel, world.choices) = (nil, nil, nil, [])
        (world.isInFinder, world.isPhotoUp, world.burden) = (false, false, 1)
    }

    private mutating func drop(_ world: inout FloorWorld) {
        guard carried != nil else { return }
        carried = nil
        world.hold(FloorWorld.player, nil)
        world.burden = 1
    }

    // MARK: Both takes

    /// The next take after the last one, on the same monitor: whatever is not where it was jumps.
    private mutating func check(_ world: inout FloorWorld, _ steps: [FloorWorld.Step]) {
        drop(&world)
        show(&world)
        phase = .check
        (flips, turnOver) = (0, .infinity)
        (world.gauges, world.goal, world.hint) = ([], nil, "")
        world.isInFinder = false
        world.stopPerforming()
        world.perform(steps)
    }

    private mutating func compare(_ world: inout FloorWorld) {
        if turnOver == .infinity {
            guard !world.isPerforming else { return }
            (world.isInFinder, world.isPhotoUp, world.isFeedWanted) = (true, true, false)
            world.title = "The last take"
            turnOver = world.time + 1.6
            return
        }
        guard world.time >= turnOver else { return }
        flips += 1
        guard flips < 6 else {
            (world.isInFinder, world.isPhotoUp) = (false, false)
            return judge(&world)
        }
        world.isPhotoUp.toggle()
        world.title = world.isPhotoUp ? "The last take" : "The next take"
        turnOver = world.time + 1.1
    }

    // MARK: What came of it

    private func notes() -> [SheetNote] {
        let wrong = wrong, shares: [Double] = wrong.map { pieces[$0].isDone ? pieces[$0].isShown ? 0.5 : 1 : 0 }, exact: [Double] = wrong.filter { pieces[$0].isDone }.map { pieces[$0].share }
        let touched = pieces.count(where: \.isTouched), right = max(1, pieces.count(where: { $0.change == nil })), early: Double = found == wrong.count ? min(1, 0.6 + left / limit) : 0.2
        return [
            SheetNote("Found|in the picture", TakeSheet.mean(shares), say("\(found) of \(wrong.count)"), weight: 3, good: "You see what has changed. Most people only see that something is strange.",
                      bad: "Some things still jump. Go through the photograph from left to right, thing by thing, and never as a whole."),
            SheetNote("To the hand's breadth", TakeSheet.mean(exact), say("\(exact.count(where: { $0 == 1 })) exactly"), weight: 2, good: "And you put it back to the hand's breadth. That is the whole art.",
                      bad: "You found the things, but they lie beside their places. Look where two edges meet in the photograph, and bring them together again."),
            SheetNote("What was right", 1 - Double(touched) / Double(right), (touched == 0 ? "Nothing touched" : "Touched what was right").said, weight: 1.5, good: "And you left alone what was right.",
                      bad: "You laid hands on things that were right. Compare first, and only then touch."),
            SheetNote("In time|for work", early, found == wrong.count ? say("\(Int(max(0, left))) seconds left") : "Time ran out".said, weight: 1, good: "And nobody had to wait for you.", bad: "The lamps were on before you were done. First the people and what they touch, and then what stands behind them."),
        ]
    }

    private mutating func judge(_ world: inout FloorWorld) {
        phase = .notes
        let verdict = FloorVerdict(notes(), by: "anna")
        if verdict.score >= best?.score ?? 0 { best = verdict }
        world.title = "What Anna thinks"
        (world.hint, world.goal, world.gauges) = ("", nil, [])
        world.perform([.line("anna", verdict.remark.said, verdict.isPassed ? .warm : .determined)])
        world.happenings.append(.sheet(verdict))
        world.choices = [best?.isPassed == true ? FloorChoice("keep", "Now both takes fit together.") : FloorChoice("keep", "Enough for today.", "Tomorrow it goes better")]
        world.choices.append(FloorChoice("again.next", "One more round, please.", "Other things are wrong, and there is less time"))
    }

    private mutating func again(_ world: inout FloorWorld) {
        world.stopPerforming()
        world.choices = []
        round += 1
        lay(&world)
        world.happenings.append(.blink)
        brief(&world, [.line("anna", "They have had a second coffee.".said, .amused)])
    }

    // MARK: One moment

    public mutating func step(_ dt: Float, _ world: inout FloorWorld) {
        switch phase {
        case .brief: if !world.isPerforming { (phase, since, hasHinted) = (.search, world.time, false) }
        case .search:
            // Whoever holds the photograph before the eye sees it first, and not the set.
            if !world.isInFinder { world.isPhotoUp = true }
            world.isFeedWanted = true
            if simd_length(world.lead.go) > 0.1 { aimed = nil }
            search(dt, &world)
        case .place: move(dt, &world)
        case .check: compare(&world)
        case .notes: break
        case .over: if !world.isPerforming { verdict = final }
        }
    }

    public func prompts(_ world: FloorWorld) -> [FloorPrompt] {
        guard phase == .search || phase == .place else { return [] }
        if world.isInFinder { return [FloorPrompt("photo", world.isPhotoUp ? "See it as it is now" : "See the photograph", at: world.camera.position)] }
        if let carried {
            guard let right = pieces[carried].right, world.distance(to: right.position) < 1.35 else { return [] }
            return [FloorPrompt("match.down", "Put it down|a thing", pieces[carried].name, at: right.position)]
        }
        // Whoever has walked up to something wants that, and not what lies beside it.
        let isThere = aimed.map { i in !pieces[i].isDone && pieces[i].now.map { world.distance(to: $0.position) < pieces[i].reach } == true } ?? false
        return pieces.indices.compactMap { i in
            guard !pieces[i].isDone, !isThere || i == aimed, let thing = pieces[i].now, world.distance(to: thing.position) < pieces[i].reach else { return nil }
            return FloorPrompt("match.take.\(i)", "Take hold of|a thing", pieces[i].name, at: thing.position)
        }
    }

    public mutating func act(_ act: FloorAct, on prompt: FloorPrompt?, _ world: inout FloorWorld) -> Bool {
        switch act {
        case let .choose(i):
            guard world.choices.indices.contains(i) else { return true }
            switch SetDay.split(world.choices[i].id).kind {
            case "done": if phase == .place { putDown(&world) }
            case "keep":
                phase = .over
                final = best
                world.choices = []
                world.stopPerforming()
                world.perform([.line("anna", (final?.isPassed == true ? "You have the eye. Next time you get the notebook as well." : "It comes with the years. Look at your own kitchen when somebody has cooked there.").said, .warm)])
            case "again": again(&world)
            default: break
            }
            return true
        case .use:
            guard let prompt else { return false }
            if prompt.id == "photo" { world.isPhotoUp.toggle(); return true }
            guard prompt.id.hasPrefix("match.") else { return false }
            if prompt.id == "match.down" { if let carried { handle(carried, &world) } } else if let i = Int(prompt.id.dropFirst(11)), pieces.indices.contains(i) { take(i, &world) }
            return true
        case let .walk(place): return walk(to: place, &world)
        case .gesture: return carried != nil || phase == .place
        case .finder: return phase == .place || phase == .check
        default: return false
        }
    }

    /// A tap on a thing brings the feet in front of it, and the eyes on it.
    private mutating func walk(to place: SIMD2<Float>, _ world: inout FloorWorld) -> Bool {
        guard phase == .search, !world.isInFinder, world.player?.walker.isBusy == false else { return phase == .place || phase == .check || world.isInFinder }
        func way(_ i: Int) -> Float { pieces[i].isDone || i == carried ? .infinity : pieces[i].now.map { simd_distance(SIMD2($0.position.x, $0.position.z), place) } ?? .infinity }
        var target: SIMD3<Float>?
        if let carried { target = pieces[carried].right.flatMap { simd_distance(SIMD2($0.position.x, $0.position.z), place) < 0.5 ? $0.position : nil } } else if let near = pieces.indices.min(by: { way($0) < way($1) }), way(near) < 0.4 {
            // Two things can stand close together. A second tap means the other one.
            let i = near == aimed ? pieces.indices.filter { $0 != near && way($0) < way(near) + 0.2 }.min { way($0) < way($1) } ?? near : near
            target = pieces[i].now?.position
            aimed = i
            stand(&pieces[i], world)
        }
        guard let target else { return false }
        let feet = feet(at: target, world)
        world.floor.command(FloorWorld.player, [.go(feet, pace: 0.95), .face(Walker.angle(from: feet, to: SIMD2(target.x, target.z)))])
        return true
    }

    public mutating func end(_ world: inout FloorWorld) {
        drop(&world)
        leave(&world)
        world.unseen = []
        clear(&world)
        for i in world.lamps.indices { world.lamps[i].isOn = false }
    }
}

// MARK: Whoever has done it for years

public extension MatchGame {
    func expert(_ world: FloorWorld) -> FloorMove {
        switch phase {
        case .search:
            guard world.player?.isIdle == true else { return FloorMove() }
            if world.isInFinder { return FloorMove(.finder) }
            if let carried {
                if prompts(world).first?.id == "match.down" { return FloorMove(.use, on: "match.down") }
                return FloorMove(pieces[carried].right.map { .walk(SIMD2($0.position.x, $0.position.z)) })
            }
            // Whoever is on the way to something stays with it.
            let open = wrong.filter { !pieces[$0].isDone }
            guard let i = open.first(where: { $0 == aimed }) ?? open.min(by: { far($0, world) < far($1, world) }), let thing = pieces[i].now else { return FloorMove() }
            let name = "match.take.\(i)"
            let near = prompts(world)
            if near.contains(where: { $0.id == name }), near.count == 1 || aimed == i { return FloorMove(.use, on: name) }
            return FloorMove(.walk(SIMD2(thing.position.x, thing.position.z)))
        case .place:
            guard let placed, let right = pieces[placed].right, let thing = world.handled, let glass = world.finder else { return FloorMove() }
            if world.isPhotoUp { return FloorMove(.use) }
            let gap = gap(placed), turn = Self.kinds[right.model]?.turns == false ? 0 : Walker.difference(thing.turn, right.turn)
            if gap.far < 0.03, abs(turn) < 0.06 { return .press("done", world) }
            // The same sums as for a finger, the other way round.
            let view = CameraGeometry(glass), away = simd_distance(thing.position, glass.position), wide = view.tangent.x * 2 * away, high = view.tangent.y * 2 * away
            let slope = max(0.3, abs(glass.position.y - thing.position.y) / max(0.5, away)), way = SIMD2(right.position.x, right.position.z) - wanted
            let side = simd_dot(way, SIMD2(cos(glass.yaw), -sin(glass.yaw))), ahead = simd_dot(way, SIMD2(-sin(glass.yaw), -cos(glass.yaw)))
            let look = SIMD2(glass.yaw - side / wide / 0.84 * 1.2, Self.level + ahead * slope / high / 0.84 * 0.58)
            return FloorMove(look: look, wheel: Double(min(0.02, max(-0.02, turn / (2 * .pi)))))
        case .notes: return .press("keep", world)
        case .brief, .check, .over: return FloorMove()
        }
    }
}
