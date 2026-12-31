import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// The camera on rails, and the player behind it at the bar: two marks on the floor, a word with which it begins, one long even
/// push while the scene is played, and a stop that nobody notices.
public struct DollyGame: FloorGame {
    enum Phase: Equatable { case marks, rails, ready, take, notes, over }

    public let task = FloorTask.named("set.dolly")!
    let cast: String
    public private(set) var run: SceneRun
    private(set) var phase = Phase.marks
    public private(set) var verdict: FloorVerdict?
    /// The best take so far, as it was seen from the dolly.
    public private(set) var footage: FloorPrint?
    private var best: FloorVerdict?
    private var final: FloorVerdict?
    private var reel = Negative()
    private var print: FloorPrint?

    let move: DollyMove
    private(set) var way: DollyWay?
    private var isTaped = [false, false]
    private(set) var dolly = DollyMass()
    /// Where the hands want it, in metres from the first mark.
    private var hands = 0.0
    private var watch = DollyWatch(length: 1)
    /// Whether the player knew what comes under the rails. Viktor asks once.
    private var knew: Bool?
    private var right = 0
    /// When the feet next look where the bar is.
    private var stepped = 0.0

    init(_ film: SceneWork, story: Story, cast: String) {
        (run, self.cast) = (SceneRun(film, story: story, player: nil), cast)
        move = DollyMove.of(film.script)
    }

    private var angle: AutoCrew.Angle { move.part == "a" ? .closeA : .closeB }
    public var play: ScenePlay? { run.play }
    public var isBusy: Bool { phase != .notes }
    public var ownsFinder: Bool { phase == .take }
    private var length: Double { Double(way?.rails.length ?? 1) }
    private var reach: ClosedRange<Double> { -Double(Rails.before) ... length + Double(Rails.spare) }
    private func share(_ along: Double) -> Double { (along - reach.lowerBound) / (reach.upperBound - reach.lowerBound) }

    // MARK: Two marks

    public mutating func begin(_ world: inout FloorWorld) {
        run.bringOnEverybody(but: cast, &world)
        run.lightScene(&world, after: 3)
        world.perform([.line("bruno", "In this one the camera comes nearer, and nobody may notice it. You push.".said, .warm), .line("bruno", move.why.said, .determined)])
        let script = run.script, stages = Tracking.stages(of: script, in: world.manifest), there = Tracking.stages(of: script, in: world.manifest, until: move.from).last ?? [:], stock = run.film.state.camera
        way = DollyWay.find(to: move.part, there, stages: stages, world: world, stock: stock)
        guard let way, let face = there[move.part] else {
            // Nowhere on this floor is there room for rails.
            world.perform([.line("viktor", "There is no room for rails here. Not even I can change that.".said, .neutral)])
            phase = .over
            final = FloorVerdict(parts: [], by: "bruno", remark: "Not today. The room is too small.")
            return
        }
        watch = DollyWatch(length: length)
        var tracking = Tracking(from: way.camera(at: 0, on: face, stock: stock), angle, people: there)
        // Until the rails lie there the camera waits on its legs.
        tracking.isOnRails = false
        run.setUp(tracking, &world)
        phase = .marks
        world.isFeedWanted = true
        world.title = "Two marks on the floor"
        world.hint = "One where the dolly begins, and one where it stops."
    }

    private func mark(_ i: Int) -> SIMD3<Float>? { way.map { $0.rails.place(at: i == 0 ? 0 : $0.rails.length) } }

    private mutating func tape(_ i: Int, _ world: inout FloorWorld) {
        guard let at = mark(i), let rails = way?.rails, !isTaped[i] else { return }
        isTaped[i] = true
        world.tape.append(TapeMark("dolly.\(i)", at: SIMD2(at.x, at.z), facing: rails.facing, colour: i == 0 ? "green" : "orange"))
        world.noise(.tape)
        world.floor.now(FloorWorld.player, [.gesture("gestic_presentation_left_01", 1.4)])
        world.goal = nil
        guard isTaped.allSatisfy({ $0 }) else { return }
        phase = .rails
        world.title = "The rails"
        world.hint = ""
        world.perform([.line("viktor", "Good. Now make room, here come the rails.".said, .warm), .noise(.trolley), .wait(0.8), .blink, .signal("rails")])
    }

    /// Viktor and his people have put them down, and the camera stands on the dolly.
    private mutating func lay(_ world: inout FloorWorld) {
        guard let way else { return }
        world.rails = way.rails
        run.ride()
        (dolly, hands) = (DollyMass(), 0)
        world.noise(.put, at: way.rails.place())
        world.camera.support = .dolly
        frame(&world)
        let bar = way.rails.place(-Rails.feet), deck = way.rails.place()
        // Nobody is in the middle of a step when the lights come on again.
        world.floor.put(run.who(.camera), at: SIMD2(deck.x, deck.z), facing: way.rails.facing)
        world.floor.put(FloorWorld.player, at: SIMD2(bar.x, bar.z), facing: way.rails.facing)
        world.happenings.append(.look(yaw: way.rails.facing + .pi, pitch: -0.06))
        roll(0, &world)
        if knew == nil { ask(&world) } else { getReady(&world) }
    }

    /// What the camera will see from both marks, so that nobody stands in it.
    private func frame(_ world: inout FloorWorld) {
        guard let way else { return }
        let stock = run.film.state.camera, stages = Tracking.stages(of: run.script, in: world.manifest)
        world.shot = stages.compactMap { $0[move.part] }.flatMap { face in [Float(0), way.rails.length].map { FilmFrame(way.camera(at: $0, on: face, stock: stock)) } }
    }

    private mutating func ask(_ world: inout FloorWorld) {
        world.hint = "Two centimetres on five metres."
        world.perform([.line("viktor", "The floor drops a little on this side. What comes under the rails?".said, .neutral)])
        right = min(2, Int(world.dice.share() * 3))
        let wrong = ["Sandbags", "Nothing. Nobody sees two centimetres."]
        world.choices = (0 ..< 3).map { i in i == right ? FloorChoice("rail.right", "Wedges, until the level says so") : FloorChoice("rail.\(i)", wrong[i > right ? i - 1 : i]) }
    }

    private mutating func answer(_ isRight: Bool, _ world: inout FloorWorld) {
        knew = isRight
        world.stopPerforming()
        world.choices = []
        let words = isRight ? "Right. First level, then straight. Then a finger is enough to move it." : "Wedges. On a slope it rolls by itself, and Bruno is on it."
        world.perform([.line("viktor", words.said, isRight ? .warm : .amused)])
        getReady(&world)
    }

    // MARK: At the bar

    private mutating func getReady(_ world: inout FloorWorld) {
        phase = .ready
        world.title = "Your hands on the bar"
        world.hint = move.cue(run.script)
        world.choices = []
    }

    /// The dolly goes after the hands, and everybody on it and behind it goes along.
    private mutating func roll(_ dt: Float, _ world: inout FloorWorld) {
        guard var rails = world.rails, let way else { return }
        let isHeld = phase == .ready || phase == .take
        if isHeld { hands = min(reach.upperBound + 0.2, max(reach.lowerBound, hands + world.turned * (reach.upperBound - reach.lowerBound))) }
        let bumped = dolly.hasBumped
        dolly.step(Double(dt), hands: hands, way: reach)
        if dolly.hasBumped, !bumped { world.noise(.creak, at: rails.place()) }
        rails.along = Float(dolly.along)
        world.rails = rails
        world.roll(dt, camera: run.who(.camera), height: way.height)
        guard isHeld else { world.wheel = nil; world.gauges = []; return }
        let left = length - dolly.along, words = abs(left) < 0.05 ? "On the mark|the dolly".said : left > 0 ? say("\(left, digits: 1) m to go") : say("\(-left, digits: 1) m too far")
        world.wheel = FloorWheel("Push the dolly", share(hands), text: words, chalk: [.init("1", at: share(0)), .init("2", at: share(length))], follower: share(dolly.along))
        // A push has one speed, and everybody can work it out beforehand: the way, and the words.
        let pace = length / move.seconds(run.script), most = pace * 2.5
        // Before the word is said, and on the second mark, it has to stand.
        let isStill = watch.cue == nil || abs(left) < 0.12
        world.gauges = [FloorGauge("push", "How fast it rolls", dolly.speed / most, good: isStill ? 0 ... (pace * 0.35 / most) : (pace * 0.6 / most) ... (pace * 1.5 / most), text: say("\(max(0, dolly.speed) * 100, digits: 0) cm a second"))]
        push(rails, &world)
    }

    /// Whoever pushes walks behind the bar.
    private mutating func push(_ rails: Rails, _ world: inout FloorWorld) {
        let bar = rails.place(-Rails.feet), at = SIMD2(bar.x, bar.z), far = simd_distance(world.place, at)
        // They can let go of it and walk about until the red lamp burns.
        guard phase == .take || far < 0.7 && simd_length(world.lead.go) < 0.2, let me = world.player else { return }
        if world.time >= stepped, far > 0.03 || abs(Walker.difference(me.walker.facing, rails.facing)) > 0.2 {
            stepped = world.time + 0.12
            world.floor.command(FloorWorld.player, [.shift(at, facing: rails.facing)])
        }
        let back = simd_quatf(angle: -me.walker.facing, axis: SIMD3(0, 1, 0)), side = SIMD3(-cos(rails.facing), 0, sin(rails.facing)), grip = rails.place(-Rails.bar) + SIMD3(0, 0.98, 0)
        let left = back.act(grip - side * 0.2 - me.walker.position), right = back.act(grip + side * 0.2 - me.walker.position), along = back.act(side)
        world.floor.now(FloorWorld.player, [.grasp(.left, left, along: along), .grasp(.right, right, along: along)])
    }

    private func isAtTheBar(_ world: FloorWorld) -> Bool {
        guard let bar = world.rails?.place(-Rails.feet) else { return false }
        return simd_distance(world.place, SIMD2(bar.x, bar.z)) < 0.5
    }

    private mutating func wait(_ world: inout FloorWorld) {
        let isThere = isAtTheBar(world), isBack = abs(dolly.along) < 0.06 && abs(dolly.speed) < 0.05
        world.goal = isThere ? nil : world.rails.map { FloorGoal($0.place(-Rails.feet), radius: 0.4, "At the bar") }
        if !isThere { world.floor.now(FloorWorld.player, [.grasp(.left, nil), .grasp(.right, nil)]) }
        let isReady = isThere && isBack && run.isSet(world) && !world.isPerforming
        if isReady, world.choices.isEmpty { world.choices = [FloorChoice("roll", "The dolly is ready.", "When you say so, Nora calls the roll")] }
        if !isReady { world.choices = [] }
    }

    // MARK: A take

    private mutating func rollCamera(_ world: inout FloorWorld) {
        phase = .take
        watch = DollyWatch(length: length)
        dolly = DollyMass(along: dolly.along)
        hands = dolly.along
        (reel, print) = (Negative(), nil)
        world.choices = []
        world.title = "Quiet on set"
        world.hint = move.cue(run.script)
        world.isInFinder = true
        run.rollForAll(&world)
    }

    private mutating func go(_ dt: Float, _ world: inout FloorWorld) {
        let turn = run.pass(dt, &world)
        reel.expose(world.camera, at: world.time)
        if turn == .action { world.title = "" }
        if turn == .over, let take = run.inTheCan(of: cast, world), let seen = reel.take(from: run.began - ActedTake.handle, to: world.time) {
            print = FloorPrint(take: take, eyes: .shoulder(seen, angle))
        }
        if run.moment == .playing, let play = run.play {
            watch.hear(from: hasBegun(move.from, play), to: hasBegun(move.to, play), at: world.time)
            watch.look(dolly, at: world.time)
            if watch.cue != nil { world.hint = "" }
        }
        guard turn == .quiet else { return }
        judge(&world)
    }

    /// A beat has begun: a line with its first word, and everything else when the one before it is over.
    private func hasBegun(_ beat: Int, _ play: ScenePlay) -> Bool {
        guard play.beat == beat, case .line = run.script.beats[beat].kind else { return play.beat >= beat }
        return play.isBeingSaid
    }

    private mutating func judge(_ world: inout FloorWorld) {
        phase = .notes
        world.comeBack()
        run.reset(&world)
        world.isInFinder = false
        let sheet = FloorVerdict(watch.notes(knew: knew), by: "bruno")
        if sheet.score >= best?.score ?? 0 { (best, footage) = (sheet, print ?? footage) }
        // Back to one, without a hurry.
        hands = 0
        world.title = "What Bruno thinks"
        world.hint = ""
        world.perform([.line("bruno", sheet.remark.said, sheet.isPassed ? .warm : .determined)])
        world.happenings.append(.sheet(sheet))
        world.choices = footage == nil ? [] : [FloorChoice("watch", "Can I see it?")]
        world.choices += best?.isPassed == true ? [FloorChoice("keep", "That is the one.")] : run.goHome
        world.choices.append(FloorChoice("again.same", "Once more, the same."))
    }

    // MARK: One moment

    public mutating func step(_ dt: Float, _ world: inout FloorWorld) {
        run.step(dt, &world, isWaiting: run.moment == .ready)
        if world.signals.contains("rails"), phase == .rails, world.rails == nil { lay(&world) }
        roll(dt, &world)
        switch phase {
        case .marks:
            guard world.goal == nil, let next = isTaped.firstIndex(of: false), let at = mark(next) else { break }
            world.goal = FloorGoal(at, radius: 0.8, next == 0 ? "The first mark" : "The second mark")
        case .rails, .notes: break
        case .ready: wait(&world)
        case .take: go(dt, &world)
        case .over: if !world.isPerforming { verdict = final }
        }
    }

    // MARK: Hands

    public func prompts(_ world: FloorWorld) -> [FloorPrompt] {
        guard phase == .marks else { return [] }
        return [0, 1].compactMap { i in
            guard !isTaped[i], let at = mark(i), simd_distance(SIMD2(at.x, at.z), world.place) < 1.1 else { return nil }
            return FloorPrompt("dolly.\(i)", "Put down a mark", (i == 0 ? "The first mark" : "The second mark").said, at: at)
        }
    }

    public mutating func act(_ act: FloorAct, on prompt: FloorPrompt?, _ world: inout FloorWorld) -> Bool {
        switch act {
        case let .choose(i):
            guard world.choices.indices.contains(i) else { return true }
            let choice = SetDay.split(world.choices[i].id)
            switch choice.kind {
            case "rail": answer(choice.rest == "right", &world)
            case "roll": rollCamera(&world)
            case "keep":
                phase = .over
                final = best
                world.choices = []
                world.stopPerforming()
                world.perform([.line("bruno", (final?.isPassed == true ? "I did not feel you at all. That is the nicest thing one can say to a grip." : "Tomorrow we push again. She will still be as heavy.").said, .warm)])
            case "again":
                world.stopPerforming()
                world.perform([.line("nora", "Back to one, please!".said)])
                getReady(&world)
            case "watch": world.happenings.append(.screening)
            default: break
            }
            return true
        case .use:
            guard let prompt, let i = SetDay.split(prompt.id).kind == "dolly" ? Int(SetDay.split(prompt.id).rest) : nil, isTaped.indices.contains(i) else { return false }
            tape(i, &world)
            return true
        case .gesture, .walk, .finder, .leave: return phase == .take
        default: return false
        }
    }

    public mutating func end(_ world: inout FloorWorld) {
        (world.wheel, world.gauges) = (nil, [])
        if world.rails != nil {
            world.floor.ride(run.who(.camera), to: nil, facing: 0, dt: 0)
            world.floor.now(FloorWorld.player, [.grasp(.left, nil), .grasp(.right, nil)])
            world.rails = nil
            world.camera.support = .sticks
        }
        run.clear(&world)
    }
}

public extension DollyGame {
    func expert(_ world: FloorWorld) -> FloorMove {
        switch phase {
        case .marks:
            if let near = prompts(world).first { return FloorMove(.use, on: near.id) }
            guard let goal = world.goal, world.player?.isIdle == true, case let at = SIMD2(goal.place.x, goal.place.z) else { return FloorMove() }
            return FloorMove(.walk(world.feet(at: at, from: world.place, reach: 0.75)))
        case .rails: return .press("rail.right", world)
        case .ready:
            if world.choices.contains(where: { $0.id == "rail.right" }) { return .press("rail.right", world) }
            if world.goal != nil, world.player?.isIdle == true, let bar = world.rails?.place(-Rails.feet) { return FloorMove(.walk(SIMD2(bar.x, bar.z))) }
            var out = FloorMove.press("roll", world)
            out.wheel = share(0) - share(hands)
            return out
        case .take:
            guard let cue = watch.cue else { return FloorMove() }
            // One long breath: slowly into it, evenly on, and slowly out of it.
            let whole = move.seconds(run.script), t = min(1, max(0, (world.time - cue) / whole)), soft = 0.22
            let (place, speed, change) = Self.breath(t, soft)
            let wanted = DollyMass.hands(for: place * length, speed * length / whole, change * length / whole / whole)
            return FloorMove(wheel: share(wanted) - share(hands))
        case .notes: return .press(world.choices.contains { $0.id == "keep" } ? "keep" : "again.same", world)
        case .over: return FloorMove()
        }
    }

    /// From 0 to 1 in one unit of time, with `soft` of it to get going and as much to stop: how far, how fast, and how that changes.
    internal static func breath(_ t: Double, _ soft: Double) -> (Double, Double, Double) {
        let most = 1 / (1 - soft)
        if t <= 0 { return (0, 0, 0) }
        if t < soft { return (most * t * t / soft / 2, most * t / soft, most / soft) }
        if t > 1 - soft { let left = max(0, 1 - t); return (1 - most * left * left / soft / 2, most * left / soft, t < 1 ? -most / soft : 0) }
        return (most * (t - soft / 2), most, 0)
    }
}
