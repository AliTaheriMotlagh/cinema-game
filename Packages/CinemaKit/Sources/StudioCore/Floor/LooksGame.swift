import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// The minute before "First positions!". Helen's place: near a face, with a puff, a tissue, a comb and a roller, and with the eye of the lens. Most of what
/// she sees has to go. One thing is part of whoever stands there, and it stays, or it is missing in the next picture.
public struct LooksGame: FloorGame {
    enum Phase: Equatable { case brief, look, check, notes, over }

    /// Where the cross can point.
    enum Place: String, CaseIterable, Hashable, Sendable {
        case forehead, eye, mouth, cheek, shoulder

        var name: String {
            switch self {
            case .forehead: "The forehead".said
            case .eye: "The eye".said
            case .mouth: "The corner of the mouth".said
            case .cheek: "The cheek".said
            case .shoulder: "The shoulder".said
            }
        }
    }

    /// What does not belong there, and what does.
    enum Trouble: String, CaseIterable, Hashable, Sendable {
        case shine, strand, crumb, lint
        /// This one is their own.
        case mole

        var place: Place {
            switch self {
            case .shine: .forehead
            case .strand: .eye
            case .crumb: .mouth
            case .lint: .shoulder
            case .mole: .cheek
            }
        }

        var help: Tool? {
            switch self {
            case .shine: .puff
            case .strand: .comb
            case .crumb: .tissue
            case .lint: .roller
            case .mole: nil
            }
        }
    }

    enum Tool: String, CaseIterable, Hashable, Sendable {
        case puff, tissue, comb, roller

        var title: String {
            switch self {
            case .puff: "The powder puff"
            case .tissue: "The tissue"
            case .comb: "The comb"
            case .roller: "The lint roller"
            }
        }

        var detail: String {
            switch self {
            case .puff: "Takes the shine off skin"
            case .tissue: "Takes away what does not belong on skin"
            case .comb: "For hair, and only for hair"
            case .roller: "For whatever sticks to cloth"
            }
        }
    }

    struct Spot: Hashable, Sendable {
        var trouble: Trouble
        /// 1 is the left side of whoever stands there, −1 the right one.
        var side: Float
        var isDone = false
    }

    public let task = FloorTask.named("set.looks")!
    let cast: String
    private(set) var run: SceneRun
    private(set) var phase = Phase.brief
    public private(set) var verdict: FloorVerdict?
    private var best: FloorVerdict?
    private var final: FloorVerdict?
    private(set) var spots: [Spot] = []
    /// Whose face it is today, as a part of the scene.
    private var part = "a"
    private var round = 0
    private var limit = 60.0
    private var left = 60.0
    /// Where the cross is on somebody, seen from the eyes: to the side and up, in metres.
    private(set) var aim = SIMD2<Float>.zero
    private var powder = 0.3
    /// How often something was done that nobody needed.
    private(set) var slips = 0
    /// Somebody has laid hands on what is their own.
    private var isMoleTouched = false
    /// How they feel about it all, from 0 to 1, as soon as somebody has answered them.
    private(set) var calm: Double?
    private var asksAt = 0.0
    private var isAsking = false
    /// The tool in the air, where it goes, and since when.
    private var hand: (tool: Tool, at: SIMD3<Float>, since: Double)?
    /// When the last looks were called, and when they were over.
    private var called = 0.0, checked = 0.0

    /// Skin that is right for a lens, and where it begins to look like chalk.
    static let good = 0.5 ... 0.9
    private static let dab = 0.45, shine = -0.35
    /// So near to something the cross has to be.
    private static let near: Float = 0.052
    /// Where the eyes point while a finger moves the picture: straight on.
    private static let level: Float = -0.14

    init(_ film: SceneWork, story: Story, cast: String) { (run, self.cast) = (SceneRun(film, story: story, player: .camera), cast) }

    /// The ones in the cast who have no hair that could come loose.
    private static let shorn: Set<String> = ["otis", "yusef", "julian", "kian", "anton", "bare", "magnus"]

    public var isBusy: Bool { phase != .notes }
    public var ownsFinder: Bool { phase == .look || phase == .check }
    public func interest(_: FloorWorld) -> String? { phase == .brief ? ScenePlay.actor(part) : nil }
    var isLooking: Bool { phase == .look }
    var mended: Int { spots.count { $0.isDone } }
    private var troubles: [Int] { spots.indices.filter { spots[$0].trouble != .mole } }
    private var actor: String { ScenePlay.actor(part) }
    private var name: String { run.story.character(part).said }

    // MARK: Getting ready

    public mutating func begin(_ world: inout FloorWorld) {
        part = world.pick(run.script.marks.keys.sorted())
        run.bringOnEverybody(but: cast, &world)
        run.lightScene(&world, after: 1)
        run.setUp(part == "b" ? .closeB : .closeA, &world)
        lay(&world)
        world.title = task.title
        world.hint = "You look through the lens, because the lens is all that counts."
        world.perform([
            .line("helen", "Good that you are here. We look at them the way the lens does: from very near.".said, .warm),
            .line("helen", say("Take away what does not belong there. But the little mole on the cheek of \(name) stays. It is in every take.")),
            .line("nora", "Last looks, please!".said, .determined),
        ])
    }

    /// What is wrong this time.
    private mutating func lay(_ world: inout FloorWorld) {
        // Nothing falls into a forehead from a bald head, from under a cap or out of a very short cut.
        let isShort = run.film.state.actors.first { $0.id == part }.map { Self.shorn.contains($0.cast) } ?? false
        let kinds = ([.shine, .strand, .crumb, .lint] as [Trouble]).shuffled(using: &world.dice).filter { $0 != .strand || !isShort }.prefix(round == 0 ? 3 : 4)
        spots = kinds.map { Spot(trouble: $0, side: world.pick([Float(1), -1])) } + [Spot(trouble: .mole, side: world.pick([Float(1), -1]))]
        // A crumb and a mole on one side of a small face would be taken for one thing.
        if let i = spots.firstIndex(where: { $0.trouble == .crumb }), let mole = spots.last { spots[i].side = -mole.side }
        powder = kinds.contains(.shine) ? Self.shine : 0.62
        (slips, isMoleTouched, calm, isAsking, hand, aim) = (0, false, nil, false, nil, .zero)
        (called, limit) = (world.time, round == 0 ? 60 : 45)
        left = limit
    }

    /// Where something is on somebody, and which way the skin looks there.
    private func point(_ spot: Spot, _ body: Landmarks) -> (at: SIMD3<Float>, turn: Float) {
        let out: SIMD3<Float> = body.facing, flat: SIMD3<Float> = simd_normalize(SIMD3(out.x, 0, out.z)), side: SIMD3<Float> = SIMD3(flat.z, 0, -flat.x) * spot.side
        let yaw: Float = atan2(out.x, out.z), up = SIMD3<Float>(0, 1, 0), face = body.face, half = face.map { spot.side > 0 ? $0.left : $0.right }
        // Whoever has no body yet, as in a test, is guessed.
        switch spot.trouble {
        case .shine:
            let brow: SIMD3<Float> = face?.brow ?? body.eyes + out * 0.03
            return (brow + up * 0.032 - out * 0.004, yaw)
        case .strand:
            let brow: SIMD3<Float> = half?.brow ?? body.eyes + side * 0.026 + out * 0.03, off: SIMD3<Float> = out * 0.004 + side * 0.006
            return (brow + up * 0.03 + off, yaw)
        case .crumb:
            let mouth: SIMD3<Float> = half?.mouth ?? body.mouth + side * 0.026, off: SIMD3<Float> = out * 0.001 + side * 0.007
            return (mouth - up * 0.007 + off, yaw + spot.side * 0.4)
        case .lint:
            return (half?.shoulder ?? body.chest + side * 0.15 + up * 0.19, yaw)
        case .mole:
            let cheek: SIMD3<Float> = half?.cheek ?? body.eyes + side * 0.04 - up * 0.03
            return (cheek + side * 0.006 - up * 0.006, yaw + spot.side * 0.5)
        }
    }

    // MARK: Through the lens

    private func body(_ world: FloorWorld) -> Landmarks? { world.people[actor] }

    /// The place of the crew for a close-up, with a lens that shows a face and two shoulders.
    private func camera(_ world: FloorWorld, _ body: Landmarks) -> CameraState {
        var out = run.film.state.camera
        if var tracking = run.tracking {
            var people = run.opening
            for (part, id) in run.parts { people[part] = world.people[id] ?? people[part] }
            out = tracking.picture(of: people, world: world, stock: out)
        }
        out.support = .sticks
        // Not so far away that the lens would have to be a telescope, and never from behind.
        let flat = simd_normalize(SIMD3(body.facing.x, 0, body.facing.z))
        var way = out.position - body.eyes
        way.y = max(-0.12, min(0.12, way.y))
        if simd_dot(simd_normalize(way), flat) < 0.55 { way = simd_normalize(flat + SIMD3(flat.z, 0, -flat.x) * 0.35) * max(1.2, simd_length(way)) }
        out.position = body.eyes + simd_normalize(way) * min(1.9, max(1.1, simd_length(way)))
        let away = simd_distance(out.position, body.eyes)
        out.focalLength = 35
        while out.focalLength < 180, CameraGeometry(out).tangent.x * 2 * away > 0.66 { out.focalLength *= 1.03 }
        return out
    }

    private mutating func open(_ world: inout FloorWorld) {
        guard let body = body(world) else { return }
        phase = .look
        world.stopPerforming()
        world.camera = camera(world, body)
        world.unseen = Set(world.floor.people.map(\.id)).subtracting([actor])
        world.isInFinder = true
        world.burden = 0
        world.floor.command(actor, [.look(.point(world.camera.position))])
        aim = SIMD2(0, -0.06)
        asksAt = world.time + 14
        world.hint = "Drag until the cross is on what is wrong. Then choose what helps."
        offer(&world)
        point(&world)
        straighten(&world)
    }

    /// The four things in Helen's apron, and the word that ends it.
    private func offer(_ world: inout FloorWorld) {
        world.choices = Tool.allCases.map { FloorChoice("tool.\($0.rawValue)", $0.title, $0.detail) } + [FloorChoice("done", "Checked. Ready.")]
    }

    private func straighten(_ world: inout FloorWorld) { world.happenings.append(.look(yaw: world.camera.yaw, pitch: Self.level)) }

    /// The cross goes where the finger goes, and the lens stays with whoever breathes and moves a little.
    private mutating func follow(_ dt: Float, _ world: inout FloorWorld) {
        guard let body = body(world) else { return }
        let view = CameraGeometry(world.camera), away = simd_distance(world.camera.position, body.eyes), wide = view.tangent.x * 2 * away, high = view.tangent.y * 2 * away
        let by = SIMD2(Walker.difference(world.camera.yaw, world.yaw), world.pitch - Self.level)
        let go = world.lead.go, c = cos(world.camera.yaw), n = sin(world.camera.yaw)
        aim += SIMD2(-by.x / 1.2 * 0.84 * wide, by.y / 0.58 * 0.84 * high)
        aim += SIMD2(go.x * c - go.y * n, -(go.x * n + go.y * c)) * 0.2 * dt
        aim = simd_clamp(aim, SIMD2(-0.26, -0.32), SIMD2(0.26, 0.14))
        point(&world)
        straighten(&world)
        for i in spots.indices where !spots[i].isDone { put(spots[i], i, body, &world) }
        world.floor.change(actor) { [powder] in $0.powder = powder }
        reachIn(&world)
    }

    private func right(_ camera: CameraState) -> SIMD3<Float> { SIMD3(cos(camera.yaw), 0, -sin(camera.yaw)) }

    /// Turns the lens to where the cross is wanted.
    private func point(_ world: inout FloorWorld) {
        guard let body = body(world) else { return }
        let lens = world.camera.position, flat = simd_normalize(SIMD3(body.eyes.x - lens.x, 0, body.eyes.z - lens.z)), to = body.eyes + SIMD3(-flat.z, 0, flat.x) * aim.x + SIMD3(0, aim.y, 0)
        world.camera.aim(at: to)
        world.camera.focusDistance = Double(simd_distance(lens, body.eyes))
    }

    private func put(_ spot: Spot, _ i: Int, _ body: Landmarks, _ world: inout FloorWorld) {
        world.things.removeAll { $0.id == "looks.\(i)" }
        guard spot.trouble != .shine else { return }
        let (at, turn) = point(spot, body)
        world.things.append(Exhibit(id: "looks.\(i)", item: "prop", model: spot.trouble.rawValue, position: at, turn: turn))
    }

    /// How far something is from the cross, in metres across the picture.
    private func gap(_ at: SIMD3<Float>, _ camera: CameraState) -> Float {
        let way = at - camera.position, ahead = camera.forward
        return simd_length(way - ahead * simd_dot(way, ahead))
    }

    /// What the cross is on.
    private func aimed(_ world: FloorWorld) -> Int? {
        guard let body = body(world) else { return nil }
        let all = spots.indices.map { (i: $0, far: gap(point(spots[$0], body).at, world.camera)) }.filter { $0.far < Self.near && (!spots[$0.i].isDone || spots[$0.i].trouble == .shine) }
        return all.min { $0.far < $1.far }?.i
    }

    /// The name of the place under the cross, whether anything is wrong there or not.
    private func place(_ world: FloorWorld) -> Place? {
        guard let body = body(world) else { return nil }
        let all = Trouble.allCases.flatMap { trouble in [Float(1), -1].map { (trouble.place, gap(point(Spot(trouble: trouble, side: $0), body).at, world.camera)) } }
        return all.filter { $0.1 < 0.075 }.min { $0.1 < $1.1 }?.0
    }

    // MARK: Hands

    private mutating func use(_ tool: Tool, _ world: inout FloorWorld) {
        guard let body = body(world) else { return }
        let i = aimed(world), at = i.map { point(spots[$0], body).at } ?? world.camera.position + world.camera.forward * simd_distance(world.camera.position, body.eyes)
        hand = (tool, at, world.time)
        world.noise(tool == .puff ? .powder : .rustle, at: at)
        world.stopPerforming()
        if tool == .puff, place(world) != .shoulder { powder += Self.dab }
        guard let i else {
            if tool != .puff || powder > Self.good.upperBound || !spots.contains(where: { $0.trouble == .shine }) { slip(tool == .puff ? "There is nothing that shines. Look for the light spot on the skin." : "There is nothing there. First the cross, and then the hand.", &world) }
            return
        }
        switch (spots[i].trouble, tool) {
        case (.mole, .puff), (.mole, .tissue):
            if !isMoleTouched {
                isMoleTouched = true
                world.perform([.line(actor, "Ouch. That one is mine.".said, .amused), .line("helen", "The mole stays. In the next picture somebody would miss it.".said, .determined)])
            }
        case (.shine, .puff):
            if powder > Self.good.upperBound { slip("That is chalk now. Less is more.", &world) } else if powder >= Self.good.lowerBound { mend(i, "Good. Skin again, and no mirror.", &world) } else { tell("Better. Once more, very lightly.", &world) }
        case let (trouble, tool) where trouble.help == tool:
            world.things.removeAll { $0.id == "looks.\(i)" }
            mend(i, trouble == .strand ? "Now one sees both eyes." : trouble == .crumb ? "That was the cake from the break." : "Good. On a large screen that would be as big as a cat.", &world)
        default:
            slip(tool == .comb ? "That is not hair." : tool == .roller ? "The roller is for cloth, not for people." : tool == .puff ? "Powder does not help against that. It only makes it white." : "A tissue does not help against that.", &world)
        }
    }

    private func tell(_ words: String, _ world: inout FloorWorld) { world.perform([.line("helen", words.said, .warm)]) }

    private mutating func mend(_ i: Int, _ words: String, _ world: inout FloorWorld) {
        spots[i].isDone = true
        tell(words, &world)
        // Whoever has had somebody's hands in their face for a while wants to know what is the matter.
        if calm == nil { asksAt = min(asksAt, world.time + 3) }
    }

    private mutating func slip(_ words: String, _ world: inout FloorWorld) {
        slips += 1
        world.perform([.line("helen", words.said, .determined)])
    }

    /// One sees what the hand does: it comes from the side, does its work, and is gone.
    private mutating func reachIn(_ world: inout FloorWorld) {
        world.things.removeAll { $0.id == "looks.hand" }
        guard let now = hand else { return }
        let t = Float(world.time - now.since), way = simd_normalize(world.camera.position - now.at), side = right(world.camera)
        guard t < 0.9 else { hand = nil; return }
        let off: Float = t < 0.25 ? 1 - t / 0.25 : t > 0.65 ? (t - 0.65) / 0.25 : 0, rub = t < 0.25 || t > 0.65 ? 0 : sin(t * 24) * 0.006
        world.things.append(Exhibit(id: "looks.hand", item: "prop", model: now.tool.rawValue, position: now.at + way * (0.016 + off * 0.05) + side * (off * off * 0.4 + rub), turn: atan2(way.x, way.z)))
    }

    // MARK: Whoever stands there

    private mutating func ask(_ world: inout FloorWorld) {
        isAsking = true
        world.stopPerforming()
        world.perform([.line(actor, "Is something wrong with my face?".said, .suspicious)])
        world.choices = [
            FloorChoice("calm.scene", "Think of how sad this scene is."), FloorChoice("calm.good", "Nothing. Breathe out, I am nearly done."), FloorChoice("calm.haste", "Hold still. Everybody is waiting for us."),
        ]
    }

    private mutating func answer(_ kind: String, _ world: inout FloorWorld) {
        isAsking = false
        calm = kind == "good" ? 1 : kind == "scene" ? 0.4 : 0
        world.stopPerforming()
        world.perform(kind == "good" ? [.line(actor, "Thank you. I am breathing.".said, .warm)] : [
            .line(actor, (kind == "scene" ? "Now I am thinking, instead of being there." : "Now I am nervous.").said, .suspicious), .line("helen", "The scene belongs to the director. From us they get their calm.".said, .determined),
        ])
        offer(&world)
    }

    // MARK: What came of it

    private mutating func check(_ world: inout FloorWorld, isLate: Bool) {
        phase = .check
        world.choices = []
        world.gauges = []
        world.hint = ""
        world.title = "What the lens sees"
        world.stopPerforming()
        world.perform([.line("nora", (isLate ? "Time is over. First positions!" : "Thank you, Helen’s department. First positions!").said, .determined)])
        aim = SIMD2(0, -0.09)
        checked = world.time
    }

    private func notes() -> [SheetNote] {
        let all = troubles, done = all.count { spots[$0].isDone }, skin = Self.good.contains(powder) || powder < Self.good.lowerBound && !spots.contains { $0.trouble == .shine }
        let share = Double(done) / Double(max(1, all.count)), lightly = max(0, (skin || powder < Self.good.lowerBound ? 1 : 0.35) - Double(slips) * 0.2)
        return [
            SheetNote("Gone|from the picture", share, say("\(done) of \(all.count)"), weight: 3, good: "Nothing is left that somebody would look at instead of the eyes.",
                      bad: "Something was left. Go over a face always in the same order: hair, skin, mouth, shoulders."),
            SheetNote("A light hand", lightly, (powder > Self.good.upperBound ? "Too much powder" : slips == 0 ? "Nothing too much" : "More than it needed").said, weight: 2, good: "And you did nothing that nobody needed.",
                      bad: "First look, then choose, and only then touch. Every hand in a face costs somebody a little of their calm."),
            SheetNote("What stays", isMoleTouched ? 0 : 1, (isMoleTouched ? "The mole was touched" : "The mole is there").said, weight: 1.5, good: "You left what is their own.",
                      bad: "What belongs to somebody stays. It was in the last picture, and it has to be in the next one."),
            SheetNote("Somebody at ease", calm ?? 0.7, (calm == 1 ? "Breathes" : calm == nil ? "Has not asked" : "Is nervous").said, weight: 1, good: "They go to the camera calmly, and that comes from you.",
                      bad: "Whoever has you in front of their face wants to hear that all is well. Nothing about the scene, and nothing about the time."),
            SheetNote("In time|for the take", left > 0 ? min(1, 0.7 + left / limit) : 0.3, left > 0 ? say("\(Int(left)) seconds left") : "Time ran out".said, weight: 1, good: "And nobody had to wait.", bad: "The camera is ready before you are. First what one sees from afar, and then the small things."),
        ]
    }

    private mutating func judge(_ world: inout FloorWorld) {
        phase = .notes
        clear(&world)
        let sheet = FloorVerdict(notes(), by: "helen")
        if sheet.score >= best?.score ?? 0 { best = sheet }
        world.title = "What Helen thinks"
        world.perform([.line("helen", sheet.remark.said, sheet.isPassed ? .warm : .determined)])
        world.happenings.append(.sheet(sheet))
        world.choices = [best?.isPassed == true ? FloorChoice("keep", "Then they can roll.") : FloorChoice("keep", "Enough for today.", "Tomorrow it goes better")]
        world.choices.append(FloorChoice("again.next", "Another face, please.", "More is wrong, and there is less time"))
    }

    private mutating func again(_ world: inout FloorWorld) {
        world.stopPerforming()
        world.choices = []
        round += 1
        let parts = run.script.marks.keys.sorted()
        if let i = parts.firstIndex(of: part) { part = parts[(i + 1) % parts.count] }
        run.setUp(part == "b" ? .closeB : .closeA, &world)
        lay(&world)
        phase = .brief
        world.title = task.title
        world.hint = "You look through the lens, because the lens is all that counts."
        world.perform([.line("helen", say("Now \(name). The mole on the cheek stays here as well."), .warm), .line("nora", "Last looks, please!".said, .determined)])
    }

    /// Everything back into the apron, and the player has their own eyes again.
    private func clear(_ world: inout FloorWorld) {
        world.things.removeAll { $0.id.hasPrefix("looks.") }
        world.unseen = []
        world.gauges = []
        world.hint = ""
        (world.isInFinder, world.burden) = (false, 1)
        for id in run.parts.values where id != FloorWorld.player { world.floor.change(id) { $0.powder = 0.3 } }
    }

    // MARK: One moment

    public mutating func step(_ dt: Float, _ world: inout FloorWorld) {
        run.step(dt, &world, isWaiting: true)
        switch phase {
        case .brief: if !world.isPerforming, run.isSet(world) || world.time > called + 40 { open(&world) }
        case .look:
            left -= Double(dt)
            follow(dt, &world)
            world.title = place(world)?.name ?? task.title
            world.gauges = [FloorGauge("time", "Until the first positions".said, max(0, left) / limit, good: 0.25 ... 1, text: say("\(max(0, Int(left.rounded(.up)))) seconds"))]
            if calm == nil, !isAsking, world.time >= asksAt, !world.isPerforming { ask(&world) }
            if left <= 0 { check(&world, isLate: true) }
        case .check:
            follow(dt, &world)
            if world.time > checked + 3.2, !world.isPerforming { judge(&world) }
        case .notes: break
        case .over: if !world.isPerforming { verdict = final }
        }
    }

    public func prompts(_: FloorWorld) -> [FloorPrompt] { [] }

    public mutating func act(_ act: FloorAct, on _: FloorPrompt?, _ world: inout FloorWorld) -> Bool {
        switch act {
        case let .choose(i):
            guard world.choices.indices.contains(i) else { return true }
            let (kind, rest) = SetDay.split(world.choices[i].id)
            switch kind {
            case "tool": if phase == .look, hand == nil, let tool = Tool(rawValue: rest) { use(tool, &world) }
            case "calm": answer(rest, &world)
            case "done": check(&world, isLate: false)
            case "keep":
                phase = .over
                final = best
                world.choices = []
                world.stopPerforming()
                world.perform([.line("helen", (final?.isPassed == true ? "You see what the lens sees. That is the whole job." : "Practise on somebody who sits in the bus opposite you. Only with your eyes.").said, .warm)])
            case "again": again(&world)
            default: break
            }
            return true
        case .walk, .gesture, .finder: return ownsFinder
        default: return false
        }
    }

    public mutating func end(_ world: inout FloorWorld) {
        clear(&world)
        run.clear(&world)
    }
}

// MARK: Whoever has done it for years

public extension LooksGame {
    func expert(_ world: FloorWorld) -> FloorMove {
        switch phase {
        case .look:
            if isAsking { return .press("calm.good", world) }
            guard hand == nil, let body = body(world) else { return FloorMove() }
            guard let i = troubles.first(where: { !spots[$0].isDone }), let tool = spots[i].trouble.help else { return calm == nil ? FloorMove() : .press("done", world) }
            let at = point(spots[i], body).at
            if gap(at, world.camera) < 0.012, aimed(world) == i { return .press("tool.\(tool.rawValue)", world) }
            // The same sums as for a finger, the other way round.
            let view = CameraGeometry(world.camera), away = simd_distance(world.camera.position, body.eyes), wide = view.tangent.x * 2 * away, high = view.tangent.y * 2 * away
            let way = at - (world.camera.position + world.camera.forward * simd_dot(at - world.camera.position, world.camera.forward)), side = simd_dot(way, right(world.camera))
            return FloorMove(look: SIMD2(world.camera.yaw - side / wide / 0.84 * 1.2, Self.level + way.y / high / 0.84 * 0.58))
        case .notes: return .press("keep", world)
        case .brief, .check, .over: return FloorMove()
        }
    }
}
