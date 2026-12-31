import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// A picture of the film in one corner and an empty finder before the eye. The scene stands still, and the player looks for the place where the camera of the
/// film stood, for its height and for its lens. Whoever finds it once knows for ever that the feet make a picture, and that a lens only cuts it out.
public struct FinderGame: FloorGame {
    enum Phase: Equatable { case look, seen, over }
    /// What the wheel turns.
    enum Tool: String { case lens, high }

    /// One picture of the film, and from where one gets it.
    public struct Shot: Sendable {
        /// The piece of the play that the film shows from there.
        var from: Double
        var to: Double
        /// Why the film looks from there, where there is something to learn from it.
        var why: String?
        /// The moment of the play at which everybody stands still.
        var moment: Double
        public internal(set) var camera: CameraState
        /// Where somebody stands who holds a finder there.
        var feet: SIMD2<Float>
        /// How far before the body the finder is held for it, in metres. Over a table one has to stretch one's arms.
        var reach: Float
        var people: People
        /// The one that it is about.
        public internal(set) var face: Landmarks
        /// Whom the focus puller of the film has in focus there.
        var sharp: SIMD3<Float>
        /// Things by which one sees whether two pictures are the same: the people, and the room behind them.
        var points: [SIMD3<Float>]
    }

    /// How far a picture is from the one of the film, and in what.
    public struct Gap: Equatable, Sendable {
        /// Between the two places, over the floor, in shares of the way to the face.
        var place: Float
        /// The same in metres.
        var metres: Float
        /// How much higher the lens is, in metres.
        var height: Float
        /// How much longer the lens is, in doublings.
        var lens: Double
        /// How far the face is from where it belongs, in heights of the picture. Nil when it is not in the picture at all.
        var aim: Double?
        /// How many times as far away from the face one stands.
        var distance: Float
        /// How far one has gone round the face, in radians. To the right of the film is more than nothing.
        var round: Float
        /// How large the face is, in shares of what it is in the film.
        var size: Double
        /// How much of it is the same, from 0 to 1.
        public internal(set) var alike: Double
    }

    public let task = FloorTask.named("set.finder")!
    let scene: InsideScene
    private let film: SceneWork
    private let cast: String
    public private(set) var verdict: FloorVerdict?
    private(set) var phase = Phase.look
    public private(set) var shots: [Shot] = []
    private(set) var shot = 0
    private var results: [(gap: Gap, tries: Int)] = []
    private var tries = 0
    private var tool = Tool.lens
    private var dials: [Tool: Double] = [:]
    /// The picture of the film is before the eye, and not one's own.
    private var isFilmUp = false
    private var before: (camera: CameraState, lamps: [FilmLight])?
    /// When the picture was found.
    private var since = 0.0

    /// How far before the body a finder can be held, in metres.
    static let reach: ClosedRange<Float> = 0.22 ... 0.82
    static let lenses = 18.0 ... 100.0
    static let heights = 0.3 ... 2.3
    /// From here on it is the same picture for everybody who does not lay them on top of each other.
    static let found = 0.62

    static func lens(at dial: Double) -> Double { lenses.lowerBound * pow(lenses.upperBound / lenses.lowerBound, dial) }
    static func dial(lens: Double) -> Double { log(lens / lenses.lowerBound) / log(lenses.upperBound / lenses.lowerBound) }
    static func height(at dial: Double) -> Double { heights.lowerBound + (heights.upperBound - heights.lowerBound) * dial }
    static func dial(height: Double) -> Double { (height - heights.lowerBound) / (heights.upperBound - heights.lowerBound) }

    init(_ film: SceneWork, story _: Story, cast: String, scene: InsideScene) { (self.film, self.cast, self.scene) = (film, cast, scene) }

    private var current: Shot? { shots.indices.contains(shot) ? shots[shot] : nil }
    public var isBusy: Bool { true }

    // MARK: The pictures of the film

    /// Three pictures at most, first one in which everybody is to be seen, and only those whose place somebody on two feet can reach.
    static func shots(of scene: InsideScene, _ world: FloorWorld) -> [Shot] {
        let troupe = world.floor.troupe, ground = world.floor.ground
        let cuts = scene.work.cuts, reasons = Dictionary(scene.places.map { ($0.id, $0.visits.first) }) { a, _ in a }
        var seen: Set<String> = []
        let all = cuts.indices.compactMap { i -> Shot? in
            guard let view = cuts[i].shot.hasPrefix(Original.mark) ? Int(cuts[i].shot.dropFirst(Original.mark.count)) : nil, seen.insert(cuts[i].shot).inserted else { return nil }
            let reason = reasons[view] ?? nil, from = reason?.from ?? cuts[i].time, to = reason?.to ?? min(from + 14, i + 1 < cuts.count ? cuts[i + 1].time : scene.work.range.upperBound)
            let moment = from + min(0.6, (to - from) / 2), people = scene.people(troupe, at: moment)
            let camera = scene.setup(Version(), at: moment, people: people, marks: people).camera
            // The one whom the scene is about just then, if they are in this picture, and otherwise whoever is largest in it.
            let about = scene.subject(Version(), at: moment), seen = people.sorted { $0.key < $1.key }.compactMap { part, face -> (face: Landmarks, size: Double)? in
                guard let there = face.framed(by: camera), there.isInFront, (0.02 ... 0.98).contains(there.eyes.x), (0.02 ... 0.98).contains(there.eyes.y) else { return nil }
                return (face, part == about ? 9 : there.headHeight)
            }
            guard let face = seen.max(by: { $0.size < $1.size })?.face, let sharp = seen.map(\.face.eyes).min(by: { blur($0, camera) < blur($1, camera) }) else { return nil }
            let lens = SIMD2(camera.position.x, camera.position.z), back = SIMD2(sin(camera.yaw), cos(camera.yaw))
            /// How far from there the nearest place is where somebody can stand.
            func miss(_ reach: Float) -> Float { simd_distance(lens + back * reach, ground.nearest(lens + back * reach)) }
            let tries = stride(from: reach.lowerBound, through: reach.upperBound, by: 0.06), reach = tries.first { miss($0) < 0.04 } ?? tries.min { miss($0) < miss($1) } ?? reach.lowerBound
            let feet = ground.nearest(lens + back * reach)
            guard miss(reach) < 0.2, heights.contains(Double(camera.position.y - ground.height(at: feet))) else { return nil }
            return Shot(from: from, to: to, why: reason?.why, moment: moment, camera: camera, feet: feet, reach: reach, people: people, face: face, sharp: sharp, points: points(camera, people, world.manifest))
        }
        guard let wide = all.indices.max(by: { count(all[$0]) < count(all[$1]) || count(all[$0]) == count(all[$1]) && $0 > $1 }) else { return [] }
        return [all[wide]] + all.enumerated().filter { $0.offset != wide }.map(\.element).prefix(2)
    }

    /// How far somebody is out of the focus of a camera, in metres.
    private static func blur(_ eyes: SIMD3<Float>, _ camera: CameraState) -> Double { abs(Operator.focusDistance(camera, to: eyes) - camera.focusDistance) }

    /// How many of them one sees in it.
    private static func count(_ shot: Shot) -> Int {
        shot.people.values.count { face in face.framed(by: shot.camera).map { $0.isInFront && (0.02 ... 0.98).contains($0.eyes.x) && (0.02 ... 0.98).contains($0.eyes.y) } ?? false }
    }

    private static func points(_ camera: CameraState, _ people: People, _ manifest: SetManifest) -> [SIMD3<Float>] {
        let view = CameraGeometry(camera)
        func isSeen(_ p: SIMD3<Float>) -> Bool { view.project(p).map { (0 ... 1).contains($0.frame.x) && (0 ... 1).contains($0.frame.y) } ?? false }
        let bodies = people.sorted { $0.key < $1.key }.flatMap { [$0.value.headTop, $0.value.eyes, $0.value.chin, $0.value.chest, $0.value.hips, $0.value.feet] }.filter(isSeen)
        // The room is a box, and where the edges of the picture meet it there is a piece of wall.
        let low = manifest.hall?.roomLow ?? manifest.low, high = manifest.hall?.roomHigh ?? manifest.high, eye = camera.position, tangent = view.tangent
        let walls = [Float(-0.8), -0.3, 0.3, 0.8].flatMap { x in [Float(-0.7), 0.1, 0.7].map { SIMD2(x, $0) } }.compactMap { at -> SIMD3<Float>? in
            let way = simd_normalize(camera.orientation.act(SIMD3(at.x * tangent.x, at.y * tangent.y, -1)))
            var far = Float(14)
            for axis in 0 ..< 3 where abs(way[axis]) > 1e-4 {
                let edge = ((way[axis] > 0 ? high[axis] : low[axis]) - eye[axis]) / way[axis]
                if edge > 0.8 { far = min(far, edge) }
            }
            return eye + way * far
        }
        return bodies + walls
    }

    public static func gap(_ mine: CameraState, _ shot: Shot) -> Gap {
        func flat(_ p: SIMD3<Float>) -> SIMD2<Float> { SIMD2(p.x, p.z) }
        let theirs = shot.camera, face = flat(shot.face.eyes), a = flat(theirs.position) - face, b = flat(mine.position) - face, far = max(0.6, simd_length(a)), off = simd_distance(a, b)
        let view = CameraGeometry(mine), film = CameraGeometry(theirs), seen = shot.face.framed(by: mine), wanted = shot.face.framed(by: theirs), wide = theirs.aspect.rawValue
        let isIn = seen.map { $0.isInFront && (-0.1 ... 1.1).contains($0.eyes.x) && (-0.1 ... 1.1).contains($0.eyes.y) } ?? false
        var same = 0.0, all = 0.0
        for point in shot.points {
            guard let there = film.project(point) else { continue }
            all += 1
            guard let here = view.project(point) else { continue }
            let gap = simd_length((here.frame - there.frame) * SIMD2(wide, 1)) / 0.13
            same += 1 / (1 + gap * gap)
        }
        return Gap(
            place: off / far, metres: off, height: mine.position.y - theirs.position.y, lens: log2(mine.focalLength / theirs.focalLength),
            aim: isIn ? seen.flatMap { s in wanted.map { simd_length((s.eyes - $0.eyes) * SIMD2(wide, 1)) } } : nil, distance: max(0.05, simd_length(b)) / far,
            round: simd_length(b) > 0.05 ? Walker.difference(atan2(a.x, a.y), atan2(b.x, b.y)) : 0, size: (seen?.headHeight ?? 0) / max(1e-4, wanted?.headHeight ?? 1), alike: all > 0 ? same / all : 0
        )
    }

    /// What somebody would say who sees both pictures: the one thing to do next.
    public static func advice(_ gap: Gap) -> String {
        guard gap.aim != nil else { return "They are not even in your picture. Turn round to them." }
        if abs(gap.round) > 0.16 {
            return gap.round > 0 ? "Look at what stands behind them. In the film it is something else. Go round them, to your left." : "Look at what stands behind them. In the film it is something else. Go round them, to your right."
        }
        if abs(gap.distance - 1) > 0.13 {
            let isAsLarge = (0.85 ... 1.18).contains(gap.size)
            if gap.distance > 1 {
                return isAsLarge ? "The faces are as large as in the film, but the room behind them is too large. You stand far away with a long lens. Go nearer, and take a wider one." : "The camera of the film stood nearer. Go there with your feet, and not with the lens."
            }
            return isAsLarge ? "The faces are as large as in the film, but the room behind them is too small. You stand near with a wide lens. Go back, and take a longer one." : "The camera of the film stood further away. A step back."
        }
        if abs(gap.height) > 0.12 { return gap.height > 0 ? "The film looks from lower down. See what is behind their heads, and go down until it is the same." : "The film looks from higher up. See what is behind their heads, and go up until it is the same." }
        if abs(gap.lens) > 0.12 { return gap.lens > 0 ? "The place is right. Now the lens: the film has a wider one." : "The place is right. Now the lens: the film has a longer one." }
        return "Place, height, lens: all of it is right. Turn a little, until the edges are the same."
    }

    // MARK: Walking in

    public mutating func begin(_ world: inout FloorWorld) {
        guard let play = scene.work.performance else { return }
        before = (world.camera, world.lamps)
        world.living = LivingScene(actors: film.state.actors, play: play, range: scene.work.range)
        shots = Self.shots(of: scene, world)
        guard let first = shots.first else {
            // Nobody on two feet gets to where the camera of this film stood.
            world.perform([.line("frank", "In this one the camera stood where nobody can stand. Take another scene.".said, .warm)])
            phase = .over
            return
        }
        let here = entry(world, first), facing = Walker.angle(from: here, to: SIMD2(first.face.eyes.x, first.face.eyes.z))
        // Nobody meets themselves in there.
        if let double = SetDay.double(for: cast, in: film.script) { world.floor.add(FloorWorld.player, cast: double, isFemale: CastMember.named(double).isFemale, at: here, facing: facing) } else { world.floor.put(FloorWorld.player, at: here, facing: facing) }
        (world.inScene, world.isFeedWanted, world.isFeedBeside, world.isWorkLit, world.isCameraHidden) = (scene.parts, true, true, false, true)
        let title = scene.story.source?.film.title ?? scene.story.title
        world.perform([.line("frank", say("The small picture is from “\(title)”. Its camera stood somewhere in here."), .warm), .line("frank", "Here is my finder. Time stands still for you, so take yours.".said, .warm)])
        open(&world)
    }

    /// Where somebody begins: a few steps from the scene, and not already on the spot.
    private func entry(_ world: FloorWorld, _ shot: Shot) -> SIMD2<Float> {
        let faces = shot.people.values.map { SIMD2($0.eyes.x, $0.eyes.z) }, middle = faces.reduce(.zero, +) / Float(max(1, faces.count)), way = shot.feet - middle, front = atan2(way.x, way.y)
        var best: (place: SIMD2<Float>, cost: Float)?
        for far in [Float(2.4), 2, 2.9, 1.6, 3.4] {
            for turn in stride(from: Float(-2.4), through: 2.4, by: 0.2) {
                let at = middle + SIMD2(sin(front + turn), cos(front + turn)) * far, gap = simd_distance(at, shot.feet)
                guard world.isClear(at, radius: 0.3), world.floor.ground.path(from: at, to: shot.feet) != nil else { continue }
                let cost = abs(gap - 1.7) + abs(far - 2.4) * 0.3 + (world.floor.ground.sight(from: at, to: middle, margin: 0.05) < 0.9 ? 1 : 0)
                if cost < best?.cost ?? .infinity { best = (at, cost) }
            }
        }
        return best?.place ?? shot.feet
    }

    private func share(of time: Double) -> Double { (time - scene.work.range.lowerBound) / max(0.1, scene.work.range.upperBound - scene.work.range.lowerBound) }

    private mutating func open(_ world: inout FloorWorld) {
        guard let current else { return }
        (phase, tries, isFilmUp, tool) = (.look, 0, false, .lens)
        dials = [.lens: Self.dial(lens: 35), .high: Self.dial(height: 1.55)]
        world.living?.go(to: share(of: current.moment))
        world.goal = nil
        world.title = shots.count > 1 ? say("Picture \(shot + 1) of \(shots.count)") : "Find the shot".said
        world.hint = "The small picture is the film. Make yours the same."
        world.isInFinder = true
        light(at: current.moment, &world)
        world.happenings.append(.blink)
        let way = SIMD2(current.face.eyes.x, current.face.eyes.z) - world.place
        world.happenings.append(.look(yaw: atan2(-way.x, -way.y), pitch: 0))
        hold(&world)
    }

    /// Lamps, sky and print of the film, and its camera, at this moment.
    private func light(at time: Double, _ world: inout FloorWorld) {
        let people = scene.people(world.floor.troupe, at: time), setup = scene.setup(Version(), at: time, people: people, marks: people)
        world.camera = setup.camera
        world.camera.support = .sticks
        world.lamps = setup.state.lights
        world.look = .init(atmosphere: setup.state.atmosphere, practicals: setup.state.practicals, grade: setup.grade, isEverywhere: false)
        world.unseen = Set(world.floor.people.map(\.id)).union(scene.hidden(Version(), at: time))
    }

    // MARK: The finder

    /// The picture that the player has.
    private func picture(_ world: FloorWorld) -> CameraState {
        var glass = current?.camera ?? film.state.camera
        (glass.yaw, glass.pitch, glass.roll, glass.support) = (world.yaw, world.pitch, 0, .handheld)
        glass.focalLength = Self.lens(at: dials[.lens] ?? 0.4)
        let eye = world.place + SIMD2(-sin(world.yaw), -cos(world.yaw)) * (current?.reach ?? Self.reach.lowerBound)
        glass.position = SIMD3(eye.x, world.floor.ground.height(at: world.place) + Float(Self.height(at: dials[.high] ?? 0.6)), eye.y)
        if let sharp = current?.sharp { glass.focusDistance = Operator.focusDistance(glass, to: sharp) }
        return glass
    }

    private mutating func hold(_ world: inout FloorWorld) {
        dials[tool] = min(1, max(0, dials[tool, default: 0.5] + world.turned))
        if simd_length(world.lead.go) > 0.2 || world.turned != 0 { isFilmUp = false }
        let mine = picture(world)
        world.finder = isFilmUp ? world.camera : mine
        let gap = current.map { Self.gap(mine, $0) }
        world.gauges = gap.map { [FloorGauge("alike", "The same as in the film", $0.alike, good: Self.found ... 1, text: say("\($0.alike * 100, digits: 0) %"))] } ?? []
        guard world.isInFinder else {
            (world.wheel, world.bound, world.burden, world.choices) = (nil, nil, 1, [])
            return
        }
        (world.bound, world.burden) = (world.yaw + .pi, 0.75)
        world.wheel = tool == .lens ? FloorWheel("Lens", dials[.lens]!, text: say("\(mine.focalLength, digits: 0) mm")) : FloorWheel("Height", dials[.high]!, text: say("\(Self.height(at: dials[.high]!) * 100, digits: 0) cm"))
        world.choices = [
            FloorChoice("tool.lens", "Lens", isOn: tool == .lens), FloorChoice("tool.high", "Height", isOn: tool == .high), FloorChoice("tool.film", "The film", isOn: isFilmUp), FloorChoice("tool.tip", "A hint"), FloorChoice("done", "That is it."),
        ]
    }

    private mutating func tip(_ world: inout FloorWorld) {
        guard let current else { return }
        world.stopPerforming()
        world.perform([.line("frank", Self.advice(Self.gap(picture(world), current)).said, .neutral)])
    }

    private mutating func show(_ world: inout FloorWorld) {
        guard let current else { return }
        isFilmUp = false
        tries += 1
        let gap = Self.gap(picture(world), current)
        world.stopPerforming()
        // The day is short: the third time every picture is good enough.
        guard gap.alike >= Self.found || tries >= 3 else {
            world.perform([.line("frank", Self.advice(gap).said, .suspicious)])
            if tries == 2 {
                world.goal = FloorGoal(world.over(current.feet), radius: 0.3, "Here stood the film camera")
                world.perform([.line("frank", "I show you where. Now the height and the lens.".said, .warm)])
            }
            return
        }
        results.append((gap, tries))
        (phase, since) = (.seen, world.time)
        world.goal = nil
        world.wheel = nil
        world.title = gap.alike >= 0.8 ? "That is their picture" : gap.alike >= Self.found ? "Nearly their picture" : "Another picture"
        world.hint = ""
        let words = gap.alike >= 0.8 ? "That is it. You stand where they stood." : gap.alike >= Self.found ? "Nearly. One sees the difference only side by side." : "That is another picture. It may be a good one, but it is not theirs."
        // Frank tells why the film stood there, and then it plays.
        world.perform([.line("frank", words.said, gap.alike >= Self.found ? .warm : .neutral)] + (current.why.map { [.line("frank", $0.said, .determined)] } ?? []))
        world.living?.go(to: share(of: current.from))
    }

    /// The scene goes on, seen from the place of the player or from that of the film.
    private mutating func watch(_ world: inout FloorWorld) {
        world.finder = isFilmUp ? world.camera : picture(world)
        world.bound = world.yaw + .pi
        world.choices = [FloorChoice("tool.film", "The film", isOn: isFilmUp), FloorChoice("tool.again", "Once more"), FloorChoice("tool.next", shot + 1 < shots.count ? "The next one" : "That is all")]
    }

    private mutating func next(_ world: inout FloorWorld) {
        world.stopPerforming()
        for part in scene.parts { world.happenings.append(.hush(part: part)) }
        shot += 1
        guard shot >= shots.count else { open(&world); return }
        phase = .over
        (world.choices, world.gauges, world.isInFinder) = ([], [], false)
        verdict = judged()
    }

    private func judged() -> FloorVerdict {
        guard !results.isEmpty else { return FloorVerdict(parts: [], by: "frank", remark: "Take another scene. In this one there is nothing to find.") }
        func mean(_ value: ((gap: Gap, tries: Int)) -> Double) -> Double { results.map(value).reduce(0, +) / Double(results.count) }
        func fall(_ x: Double, from good: Double, to bad: Double) -> Double { min(1, max(0, (bad - x) / (bad - good))) }
        // Whoever has been shown the place has not found it.
        let place = mean { fall(Double($0.gap.place), from: 0.08, to: 0.6) * ($0.tries > 2 ? 0.5 : 1) }, height = mean { fall(abs(Double($0.gap.height)), from: 0.08, to: 0.6) }
        let lens = mean { fall(abs($0.gap.lens), from: 0.09, to: 0.9) }, aim = mean { $0.gap.aim.map { fall($0, from: 0.05, to: 0.4) } ?? 0 }, same = results.count { $0.gap.alike >= Self.found }
        return FloorVerdict([
            SheetNote("The place of the camera", place, say("\(mean { Double($0.gap.metres) } * 100, digits: 0) cm beside it"), weight: 5, good: "You found the place by what stands behind the faces. That is the whole secret.",
                      bad: "Look at what stands behind the faces, and not at the faces. That tells you where a camera stood."),
            SheetNote("The height of the lens", height, say("\(mean { abs(Double($0.gap.height)) } * 100, digits: 0) cm beside it"), weight: 2, good: "Your lens was as high as theirs, and so everybody is as strong as in the film.",
                      bad: "The height says who is strong. Look where the heads meet the wall behind them."),
            SheetNote("The lens itself", lens, say("\(mean { abs(pow(2, $0.gap.lens) - 1) } * 100, digits: 0) % beside it"), weight: 2, good: "First your feet, and then the lens. That is the right order.",
                      bad: "First the feet, and then the lens. A lens only cuts something out. Your feet change the picture."),
            SheetNote("The edges of the picture", aim, say("\(same) of \(results.count) are the same"), weight: 1, good: "Even the edges are the same.", bad: "In the end look only at the four edges. What do they cut, and what do they not?"),
        ], by: "frank")
    }

    // MARK: One moment

    public mutating func step(_ dt: Float, _ world: inout FloorWorld) {
        guard var living = world.living else { verdict = verdict ?? judged(); return }
        living.isRunning = phase == .seen
        for sound in living.step(dt, isHeld: phase != .seen || world.isPerforming) {
            switch sound {
            case let .voice(part, beat, from): world.happenings.append(.line(part: part, beat: beat, from: from))
            case let .hush(part): world.happenings.append(.hush(part: part))
            case .again: break
            }
        }
        if phase == .seen, let current, living.time >= current.to - 0.02 || living.time < current.from - 0.05 { living.go(to: share(of: current.from)) }
        world.living = living
        switch phase {
        case .look: hold(&world)
        case .seen:
            light(at: living.time, &world)
            watch(&world)
        case .over: if shots.isEmpty, !world.isPerforming { verdict = judged() }
        }
    }

    // MARK: Hands

    public func prompts(_ world: FloorWorld) -> [FloorPrompt] { phase == .look && !world.isInFinder ? [FloorPrompt("finder.up", "Look through the finder", at: world.over(world.place, 1.5))] : [] }

    public mutating func act(_ act: FloorAct, on prompt: FloorPrompt?, _ world: inout FloorWorld) -> Bool {
        switch act {
        case let .choose(i):
            guard world.choices.indices.contains(i) else { return true }
            switch world.choices[i].id {
            case "tool.lens": tool = .lens
            case "tool.high": tool = .high
            case "tool.film": isFilmUp.toggle()
            case "tool.tip": tip(&world)
            case "tool.again": if !results.isEmpty { results.removeLast() }; world.stopPerforming(); for part in scene.parts { world.happenings.append(.hush(part: part)) }; open(&world)
            case "tool.next": next(&world)
            case "done": show(&world)
            default: break
            }
            return true
        case .use:
            guard prompt?.id == "finder.up" else { return true }
            world.isInFinder = true
            return true
        case .finder: if phase == .look { world.isInFinder.toggle() }; return true
        case .leave:
            guard phase == .look, world.isInFinder else { return false }
            world.isInFinder = false
            return true
        case .gesture, .walk: return world.isInFinder
        default: return false
        }
    }

    public mutating func end(_ world: inout FloorWorld) {
        for part in scene.parts { world.happenings.append(.hush(part: part)) }
        (world.living, world.look, world.unseen, world.isCameraHidden) = (nil, nil, [], false)
        if let before { (world.camera, world.lamps) = (before.camera, before.lamps) }
        if SetDay.double(for: cast, in: film.script) != nil, let me = world.player { world.floor.add(FloorWorld.player, cast: cast, isFemale: CastMember.named(cast).isFemale, at: me.place, facing: me.walker.facing) }
    }
}

public extension FinderGame {
    /// Goes to the place first, then to the height, and takes the lens last.
    func expert(_ world: FloorWorld) -> FloorMove {
        switch phase {
        case .look:
            guard let current else { return FloorMove() }
            guard world.isInFinder else { return FloorMove(.use, on: "finder") }
            let look = SIMD2(current.camera.yaw, current.camera.pitch), go = world.stepping(to: current.feet, within: 0.05)
            guard go == nil else { return FloorMove(go: go, look: look) }
            let level = Double(current.camera.position.y - world.floor.ground.height(at: world.place)), wanted: [(Tool, Double)] = [(.high, Self.dial(height: level)), (.lens, Self.dial(lens: current.camera.focalLength))]
            for (one, value) in wanted where abs(value - (dials[one] ?? 0)) > 0.008 {
                guard tool == one else { return .press("tool.\(one.rawValue)", world) }
                return FloorMove(look: look, wheel: max(-0.02, min(0.02, value - (dials[one] ?? 0))))
            }
            let isAimed = abs(Walker.difference(world.yaw, look.x)) < 0.012 && abs(world.pitch - look.y) < 0.012
            var out = isAimed && !world.isPerforming ? FloorMove.press("done", world) : FloorMove()
            out.look = look
            return out
        case .seen: return world.time - since > 3 && !world.isPerforming ? .press("tool.next", world) : FloorMove()
        case .over: return FloorMove()
        }
    }
}
