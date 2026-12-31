import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// The ring of the lens in the hand of the player: measure to every place where eyes will be, know how little is sharp, and
/// then a whole take in which nobody tells the hand where they are now.
public struct FocusGame: FloorGame {
    enum Phase: Equatable { case tape, ring, depth, ready, take, notes, over }

    /// Somewhere where eyes will be.
    struct Target: Equatable, Sendable {
        /// The part, and which of its places it is.
        var part: String
        var number: Int
        var eyes: SIMD3<Float>
        var metres: Double?
    }

    public let task = FloorTask.named("set.focus")!
    let cast: String
    public private(set) var run: SceneRun
    private(set) var phase = Phase.tape
    private(set) var targets: [Target] = []
    public private(set) var verdict: FloorVerdict?
    /// The best take so far, as sharp as the player made it.
    public private(set) var footage: FloorPrint?
    private var best: FloorVerdict?
    private var final: FloorVerdict?
    private var reel = Negative()
    private var print: FloorPrint?
    private var watch = FocusWatch()
    /// Where the ring stands, from 0 to 1.
    private var dial = FocusScale.share(of: 6)
    private var setup = 0
    private var still = 0.0
    /// Whether the player knew how much is sharp. Bruno asks once.
    private var knew: Bool?
    private var right = 0
    /// Where somebody with the ring stands: beside the camera, and not in the picture.
    private var spot: SIMD2<Float>?
    /// When the feet next look where they stand.
    private var aside = 0.0

    /// Wide open, as somebody films who wants nothing but a face.
    static let stop = 2.0
    /// Nearer than this, whoever walks is past the lens before a hand has turned the ring, in metres.
    static let passing = 1.5

    init(_ film: SceneWork, story: Story, cast: String) { (run, self.cast) = (SceneRun(film, story: story, player: nil), cast) }

    private var setups: [AutoCrew.Angle] {
        if run.script.marks.count < 2 { return [.closeA, .master] }
        return run.talker == "a" ? [.closeA, .overB, .closeB, .overA] : [.closeB, .overA, .closeA, .overB]
    }

    private var angle: AutoCrew.Angle { setups[setup % setups.count] }
    public var play: ScenePlay? { run.play }
    public var isBusy: Bool { phase != .notes }
    public var ownsFinder: Bool { phase == .take }

    private func name(_ part: String) -> String { run.story.character(part).said }
    private func name(_ target: Target) -> String { target.number == 0 ? name(target.part) : say("\(name(target.part)), mark \(target.number + 1)") }

    // MARK: The tape

    public mutating func begin(_ world: inout FloorWorld) {
        run.bringOnEverybody(but: cast, &world)
        run.lightScene(&world, after: 3)
        world.perform([.line("mina", "You pull focus today, and I do the slate. Here is the tape.".said, .warm), .line("bruno", "A long lens, and the iris is wide open. There is nothing to hide behind.".said, .amused)])
        measure(&world)
    }

    private mutating func measure(_ world: inout FloorWorld) {
        phase = .tape
        (still, spot, dial) = (0, nil, FocusScale.share(of: 6))
        run.setUp(angle, &world)
        targets = Self.targets(run, angle, world)
        world.wheel = nil
        world.isFeedWanted = true
        world.title = "Measure the distances"
        world.hint = targets.count > 1 ? "To the eyes, and back to the camera. Whoever walks gets a mark for the end as well." : "To the eyes, and back to the camera."
    }

    /// Everywhere where the face of this picture will be, from the first beat to the last.
    static func targets(_ run: SceneRun, _ angle: AutoCrew.Angle, _ world: FloorWorld) -> [Target] {
        var out: [Target] = []
        let stages = Tracking.stages(of: run.script, in: world.manifest)
        for part in angle.favours.map({ [$0] }) ?? run.script.marks.keys.sorted() {
            for people in stages {
                guard let eyes = people[part]?.eyes else { continue }
                let mine = out.filter { $0.part == part }
                // Nobody can turn a ring to four marks, so the first three of them have to do.
                guard mine.count < 3, mine.allSatisfy({ simd_distance($0.eyes, eyes) > 0.45 }) else { continue }
                out.append(Target(part: part, number: mine.count, eyes: eyes))
            }
        }
        return out
    }

    /// Where the eyes are now that somebody has come to their mark.
    private func eyes(_ target: Target, _ world: FloorWorld) -> SIMD3<Float> {
        guard target.number == 0, let id = run.parts[target.part], let face = world.people[id], simd_distance(face.eyes, target.eyes) < 0.5 else { return target.eyes }
        return face.eyes
    }

    private func isMeasurable(_ world: FloorWorld) -> Bool { run.isSet(world) && run.isFramed(world) }

    private mutating func hold(tape i: Int, _ world: inout FloorWorld) {
        let far = Operator.focusDistance(world.camera, to: eyes(targets[i], world))
        targets[i].metres = far
        world.noise(.tape)
        world.floor.now(FloorWorld.player, [.gesture("gestic_presentation_left_01", 1.4)])
        world.hint = say("\(name(targets[i])): \(DistanceFormat.metres(far)). It stands on the ring now.")
        world.goal = nil
        guard targets.allSatisfy({ $0.metres != nil }) else { return }
        phase = .ring
        world.title = "To the camera"
        world.perform([.line("mina", "All written down. Now to the camera, and turn the ring to the first one.".said, .warm)])
    }

    // MARK: The ring

    /// What the hand does to the lens. Bruno has the camera and turns it, and what is sharp in it is somebody else's work.
    private mutating func turn(_ world: inout FloorWorld) {
        world.camera.exposure = FocusScale.opened(run.film.state.camera.exposure, to: Self.stop)
        let marks = targets.compactMap { target in target.metres.map { FloorWheel.Chalk(name(target), at: FocusScale.share(of: $0)) } }
        guard !marks.isEmpty, phase != .over else { world.wheel = nil; return }
        dial = min(1, max(0, dial + world.turned))
        let metres = FocusScale.metres(at: dial)
        world.camera.focusDistance = metres
        world.wheel = FloorWheel("Focus ring", dial, text: DistanceFormat.metres(metres), chalk: marks)
    }

    /// Whose eyes have to be sharp now: the ones this picture is for, or whoever has the word.
    private func subject(_ world: FloorWorld) -> Landmarks? {
        if let part = angle.favours { return run.parts[part].flatMap { world.people[$0] } }
        return world.people[run.speaker(world)]
    }

    /// How soft these eyes are in the picture. Nil while nobody can see them, because they have gone out of it, and while they walk past
    /// the lens so close to it that no hand could follow.
    private func softness(_ world: FloorWorld) -> Double? {
        guard let face = subject(world), let seen = face.framed(by: world.camera), seen.isInFront, (-0.05 ... 1.05).contains(seen.eyes.x) else { return nil }
        let there = Operator.focusDistance(world.camera, to: face.eyes)
        return isWalking(world) && there < Self.passing ? nil : world.camera.softness(at: there)
    }

    private func isWalking(_ world: FloorWorld) -> Bool {
        (world.floor[angle.favours.flatMap { run.parts[$0] } ?? run.speaker(world)]?.walker.speed ?? 0) > 0.3
    }

    /// How far beside the eyes it is sharp. On a real set that is what the picture on the monitor tells.
    private func gauge(_ world: inout FloorWorld) {
        guard phase == .ring || phase == .ready || phase == .take, let face = subject(world) else { world.gauges = []; return }
        let there = Operator.focusDistance(world.camera, to: face.eyes), off = world.camera.focusDistance - there
        let room = max(0.02, (FocusScale.depth(world.camera, at: there) ?? 1) / 2), span = max(room * 5, 0.3)
        let words = abs(off) < room ? "Sharp".said : off > 0 ? say("\(off * 100, digits: 0) cm behind") : say("\(-off * 100, digits: 0) cm in front")
        world.gauges = [FloorGauge("focus", "Where it is sharp", 0.5 + off / span / 2, good: (0.5 - room / span / 2) ... (0.5 + room / span / 2), text: words)]
    }

    /// Beside the camera there is always somebody with a ring in the hand.
    private func beside(_ world: FloorWorld) -> SIMD2<Float>? {
        let post = CameraMount(world.camera).post(over: world.floor.ground.height(at: world.place)).place, yaw = world.camera.yaw
        let back = SIMD2(sin(yaw), cos(yaw)), side = SIMD2(cos(yaw), -sin(yaw)), frames = world.frames(isWholeShot: true)
        let steps: [SIMD2<Float>] = [SIMD2(-0.05, -0.75), SIMD2(-0.05, 0.75), SIMD2(0.35, -0.85), SIMD2(0.35, 0.85), SIMD2(0.8, -0.7), SIMD2(0.8, 0.7), SIMD2(0.2, -1.15), SIMD2(0.2, 1.15), SIMD2(1.2, 0), SIMD2(1.5, 0.8), SIMD2(1.5, -0.8)]
        let places = steps.map { post + back * $0.x + side * $0.y }
        let isFree = { (place: SIMD2<Float>) in world.isClear(place) && !frames.contains { world.sees(place, $0, margin: 0.04) } && world.reaches(place) }
        return places.first(where: isFree) ?? world.wayOut(from: post, frames)
    }

    private mutating func set(_ dt: Float, _ world: inout FloorWorld) {
        if spot == nil, isMeasurable(world) { spot = beside(world) ?? world.place }
        guard let spot, let first = targets.first else { return }
        let isThere = simd_distance(world.place, spot) < 0.5
        world.goal = isThere ? nil : FloorGoal(world.over(spot), radius: 0.4, "Beside the camera")
        if isThere, world.title != "Turn the ring" {
            // Where the lens looks, there the eyes look too.
            world.happenings.append(.look(yaw: world.camera.yaw, pitch: -0.04))
            world.title = "Turn the ring"
            world.hint = say("Until the eyes of \(name(first.part)) are sharp.")
        }
        still = isThere && softness(world).map { $0 < 1.3 } == true ? still + Double(dt) : 0
        guard still > 0.8, !world.isPerforming else { return }
        still = 0
        if knew == nil, let depth = FocusScale.depth(world.camera, at: first.metres ?? 2), depth < 0.3 { ask(depth, first, &world) } else { getReady(&world) }
    }

    // MARK: How little is sharp

    private mutating func ask(_ depth: Double, _ first: Target, _ world: inout FloorWorld) {
        phase = .depth
        world.title = say("\(world.camera.focalLength, digits: 0) mm, T\(Self.stop, digits: 0), \(DistanceFormat.metres(first.metres ?? 2))")
        world.hint = "From the first thing that is sharp to the last one."
        world.perform([.line("bruno", "Before we roll: how much of that is sharp?".said, .neutral)])
        right = min(2, Int(world.dice.share() * 3))
        // Three answers, each four times as large as the one before it, and the true one somewhere among them.
        world.choices = (0 ..< 3).map { i in FloorChoice(i == right ? "depth.right" : "depth.\(i)", Self.length(depth * pow(4, Double(i - right)))) }
    }

    static func length(_ metres: Double) -> String {
        metres < 0.01 ? say("\(metres * 1000, digits: 0) mm") : metres < 1 ? say("\(metres * 100, digits: metres < 0.1 ? 1 : 0) cm") : DistanceFormat.metres(metres)
    }

    private mutating func answer(_ isRight: Bool, _ world: inout FloorWorld) {
        knew = isRight
        let truth = world.choices.first { $0.id == "depth.right" }?.title ?? ""
        world.stopPerforming()
        world.choices = []
        let words = isRight ? "Yes. When they nod, they are out of it. Now you know why it is a job.".said : say("It is \(truth). When they nod, they are out of it. Now you know why it is a job.")
        world.perform([.line("bruno", words, isRight ? .warm : .amused)])
        getReady(&world)
    }

    private mutating func getReady(_ world: inout FloorWorld) {
        phase = .ready
        world.goal = nil
        world.title = "Your hand stays on the ring"
        world.hint = "Look at them and not at the numbers. Turn while they move, and never after them."
        world.choices = []
    }

    // MARK: A take

    private mutating func wait(_ world: inout FloorWorld) {
        let isPlaced = isMeasurable(world), isThere = spot.map { simd_distance(world.place, $0) < 0.9 } ?? true
        world.goal = isThere ? nil : spot.map { FloorGoal(world.over($0), radius: 0.4, "Beside the camera") }
        if isPlaced, isThere, world.choices.isEmpty, !world.isPerforming { world.choices = [FloorChoice("roll", "Focus is ready.", "When you say so, Nora calls the roll")] }
        if !isPlaced || !isThere { world.choices = [] }
    }

    private mutating func roll(_ world: inout FloorWorld) {
        phase = .take
        watch = FocusWatch()
        (reel, print) = (Negative(), nil)
        world.choices = []
        world.title = "Quiet on set"
        world.hint = "The marks on the ring are where they stand. Between them there is only your hand."
        world.isInFinder = true
        run.rollForAll(&world)
    }

    private mutating func go(_ dt: Float, _ world: inout FloorWorld) {
        let turn = run.pass(dt, &world)
        self.turn(&world)
        reel.expose(world.camera, at: world.time)
        keepBeside(&world)
        if turn == .action { (world.title, world.hint) = ("", "") }
        if turn == .over, let take = run.inTheCan(of: cast, world), let seen = reel.take(from: run.began - ActedTake.handle, to: world.time) {
            print = FloorPrint(take: take, eyes: .shoulder(seen, angle))
        }
        if run.moment == .playing, let softness = softness(world) {
            watch.look(softness, ring: dial, isWalking: isWalking(world), at: world.time)
        }
        guard turn == .quiet else { return }
        judge(&world)
    }

    /// Whoever pulls focus goes where the camera goes, and never into its picture. The eyes are on the actor, so the feet do it by themselves.
    private mutating func keepBeside(_ world: inout FloorWorld) {
        guard world.time >= aside else { return }
        aside = world.time + 0.6
        guard world.sees(world.place, FilmFrame(world.camera), margin: 0.06), let place = beside(world) else { return }
        world.floor.command(FloorWorld.player, [.go(place, pace: 0.95)])
    }

    private mutating func judge(_ world: inout FloorWorld) {
        phase = .notes
        world.comeBack()
        run.reset(&world)
        world.isInFinder = false
        let sheet = FloorVerdict(watch.notes(knew: knew), by: "bruno")
        if sheet.score >= best?.score ?? 0 { (best, footage) = (sheet, print ?? footage) }
        world.title = "What Bruno thinks"
        world.hint = ""
        world.perform([.line("bruno", sheet.remark.said, sheet.isPassed ? .warm : .determined)])
        world.happenings.append(.sheet(sheet))
        world.choices = footage == nil ? [] : [FloorChoice("watch", "Can I see it?")]
        world.choices += best?.isPassed == true ? [FloorChoice("keep", "That is the one.")] : run.goHome
        world.choices.append(FloorChoice("again.next", "The next picture.", ActingGame.name(setups[(setup + 1) % setups.count])))
        if !sheet.isPassed { world.choices.append(FloorChoice("again.same", "Once more, the same.")) }
    }

    private mutating func again(_ isSame: Bool, _ world: inout FloorWorld) {
        world.stopPerforming()
        world.choices = []
        world.perform([.line("nora", "Back to one, please!".said)])
        if isSame { getReady(&world); return }
        setup = (setup + 1) % setups.count
        measure(&world)
    }

    // MARK: One moment

    public mutating func step(_ dt: Float, _ world: inout FloorWorld) {
        run.step(dt, &world, isWaiting: run.moment == .ready)
        if phase != .take { turn(&world) }
        switch phase {
        case .tape:
            guard world.goal == nil, isMeasurable(world), let next = targets.first(where: { $0.metres == nil }) else { break }
            world.goal = FloorGoal(eyes(next, world), radius: 0.9, name(next))
        case .ring: set(dt, &world)
        case .ready: wait(&world)
        case .take: go(dt, &world)
        case .depth, .notes: break
        case .over: if !world.isPerforming { verdict = final }
        }
        gauge(&world)
    }

    // MARK: Hands

    public func prompts(_ world: FloorWorld) -> [FloorPrompt] {
        guard phase == .tape, isMeasurable(world) else { return [] }
        return targets.indices.filter { targets[$0].metres == nil }.compactMap { i in
            let at = eyes(targets[i], world)
            return simd_distance(SIMD2(at.x, at.z), world.place) < 1.25 ? FloorPrompt("tape.\(i)", "Measure the distance", name(targets[i]), at: at) : nil
        }
    }

    public mutating func act(_ act: FloorAct, on prompt: FloorPrompt?, _ world: inout FloorWorld) -> Bool {
        switch act {
        case let .choose(i):
            guard world.choices.indices.contains(i) else { return true }
            let choice = SetDay.split(world.choices[i].id)
            switch choice.kind {
            case "depth": answer(choice.rest == "right", &world)
            case "roll": roll(&world)
            case "keep":
                phase = .over
                final = best
                world.choices = []
                world.stopPerforming()
                world.perform([.line("mina", (final?.isPassed == true ? "That was sharp. Will you show me how you do it?" : "It is the hardest job on the set. Tomorrow we do it again.").said, .warm)])
            case "again": again(choice.rest == "same", &world)
            case "watch": world.happenings.append(.screening)
            default: break
            }
            return true
        case .use:
            guard let prompt, let i = SetDay.split(prompt.id).kind == "tape" ? Int(SetDay.split(prompt.id).rest) : nil, targets.indices.contains(i) else { return false }
            hold(tape: i, &world)
            return true
        case .gesture, .walk, .finder, .leave: return phase == .take
        default: return false
        }
    }

    public mutating func end(_ world: inout FloorWorld) {
        world.wheel = nil
        run.clear(&world)
    }
}

public extension FocusGame {
    func expert(_ world: FloorWorld) -> FloorMove {
        switch phase {
        case .tape:
            if let near = prompts(world).first { return FloorMove(.use, on: near.id) }
            guard let goal = world.goal, world.player?.isIdle == true, case let at = SIMD2(goal.place.x, goal.place.z) else { return FloorMove() }
            return FloorMove(.walk(world.feet(at: at, from: world.place, reach: 0.75)))
        case .ring:
            guard let spot, let face = subject(world) else { return FloorMove() }
            let isThere = simd_distance(world.place, spot) < 0.3
            return FloorMove(!isThere && world.player?.isIdle == true ? .walk(spot) : nil, wheel: wheel(world, to: face.eyes))
        case .depth: return .press("depth.right", world)
        case .ready:
            var out = FloorMove.press("roll", world)
            if world.goal != nil, let spot, world.player?.isIdle == true { out = FloorMove(.walk(spot)) }
            if let face = subject(world) { out.wheel = wheel(world, to: face.eyes) }
            return out
        case .take:
            guard let face = subject(world) else { return FloorMove() }
            // A little ahead of whoever walks.
            let id = angle.favours.flatMap { run.parts[$0] } ?? run.speaker(world), speed = world.floor[id]?.walker.velocity ?? .zero
            return FloorMove(wheel: wheel(world, to: face.eyes + SIMD3(speed.x, 0, speed.y) * 0.06))
        case .notes: return .press(world.choices.contains { $0.id == "keep" } ? "keep" : "again.same", world)
        case .over: return FloorMove()
        }
    }

    /// As fast as a hand turns a ring, and not faster.
    private func wheel(_ world: FloorWorld, to eyes: SIMD3<Float>) -> Double {
        let gap = FocusScale.share(of: Operator.focusDistance(world.camera, to: eyes)) - (world.wheel?.value ?? dial)
        return abs(gap) < 0.0015 ? 0 : max(-0.02, min(0.02, gap * 0.6))
    }
}
