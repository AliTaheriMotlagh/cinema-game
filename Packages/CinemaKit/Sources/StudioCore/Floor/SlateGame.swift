import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// Mina's slate in the hands of the player: the right numbers, a place in front of the lens, one clap in time, and out by
/// the shortest way. Now and then nobody waits for it, and then it is clapped at the end, upside down.
public struct SlateGame: FloorGame {
    enum Phase: Equatable { case write, place, ready, roll, out, take, end, notes, over }

    public let task = FloorTask.named("set.slate")!
    let cast: String
    public private(set) var run: SceneRun
    private(set) var phase = Phase.write
    public private(set) var verdict: FloorVerdict?
    private var best: FloorVerdict?
    private var final: FloorVerdict?
    private var setup = 0
    private var isNewSetup = true
    /// What has been written so far: scene, shot, take.
    private var written: [Int] = []
    private var slips = 0
    private var height: Float = 1.3
    private var isUp = false
    private var still = 0.0
    /// How often Bruno has asked for the board somewhere else.
    private var faults = 0
    private var hinted = 0.0
    private var sheet = Sheet()
    /// The camera has rolled without waiting for the slate.
    private var isLate = false

    /// What came of one take.
    struct Sheet: Sendable {
        var slips = 0
        var isRead = 0.0
        var early = 0
        var isSoft: Bool?
        var out: Double?
        var steps = 0.0
        var end: Double?
    }

    init(_ film: SceneWork, story: Story, cast: String) { (run, self.cast) = (SceneRun(film, story: story, player: .slate), cast) }

    private var setups: [AutoCrew.Angle] { SceneRun.setups(run.talker, isAlone: run.script.marks.count < 2) }
    private var angle: AutoCrew.Angle { setups[setup % setups.count] }
    private var isClose: Bool { [.closeA, .closeB].contains(angle) }
    public var play: ScenePlay? { run.play }
    public var isBusy: Bool { phase != .write && phase != .notes }

    // MARK: The numbers

    /// What has to stand on it before the camera rolls the next time.
    private var numbers: [Int] { [run.scene, run.shot, run.takes + 1] }
    private static let labels = ["Scene", "Shot|on a slate", "Take|on a slate"]

    public mutating func begin(_ world: inout FloorWorld) {
        run.bringOnEverybody(but: cast, &world)
        run.lightScene(&world, after: 3)
        run.setUp(angle, &world)
        world.perform([.line("mina", "Here, take it. First the numbers. If they are wrong, somebody searches for them for three days.".said, .warm)])
        write(&world)
    }

    private mutating func write(_ world: inout FloorWorld) {
        phase = .write
        written = []
        slips = 0
        question(&world)
    }

    /// One number after the other, and two that are wrong beside it.
    private mutating func question(_ world: inout FloorWorld) {
        let i = written.count, right = numbers[i]
        world.title = ["Which scene is it?", "Which shot is it?", "Which take is it?"][i]
        world.hint = i == 0 ? say("\(run.story.title.said). The page says: \(run.script.heading.said)") : i == 1 ? say("\(ActingGame.name(angle).said). Every new place of the camera gets a new number.") : isNewSetup ? "Nobody has shot this one yet.".said : say("The camera has rolled \(run.takes) times on this one.")
        var all = [right, right + 1, right > 1 ? right - 1 : right + 2]
        for k in all.indices.reversed() where k > 0 { all.swapAt(k, Int(world.dice.next() % UInt64(k + 1))) }
        let label = Self.labels[i].said
        world.choices = all.map { FloorChoice("number.\($0)", say("\(label) \($0)")) }
    }

    private mutating func put(_ number: Int, _ world: inout FloorWorld) {
        let i = written.count
        guard number == numbers[i] else {
            slips += 1
            let why = switch i {
            case 0: "Look at the page. The scene has its number there."
            case 1: isNewSetup && run.shot > 1 ? "The camera stands somewhere else now. That is a new shot." : "Count the places the camera has had in this scene."
            default: isNewSetup ? "A new shot begins with take one again." : "One more than the last time. I count on my fingers."
            }
            world.stopPerforming()
            world.perform([.line("mina", why.said, .neutral)])
            return
        }
        written.append(number)
        world.noise(.tape)
        guard written.count == 3 else { question(&world); return }
        world.choices = []
        phase = .place
        (sheet, still, isUp, faults) = (Sheet(), 0, false, 0)
        sheet.slips = slips
        world.title = "In front of the lens"
        world.hint = "Hold it up where the camera can read all of it."
        world.isFeedWanted = true
        world.stopPerforming()
        world.perform([.line("mina", "Good. Now in front of the lens, and hold it still. Bruno tells you where.".said, .warm)])
        hinted = world.time + 3
    }

    // MARK: The slate

    private mutating func hold(_ world: inout FloorWorld) {
        guard phase != .write, phase != .over else { return }
        let writing = run.writing(shot: written.count > 1 ? written[1] : run.shot, take: written.count > 2 ? written[2] : 1)
        guard isUp else {
            // Under the arm, with the writing to the body.
            (world.bound, world.burden) = (nil, 1)
            if world.held[FloorWorld.player]?.place.y != 0.92 { world.hold(FloorWorld.player, FloorWorld.slate(at: 0.92, shift: 0.12, writing: writing)) }
            return
        }
        // Eyes to the lens, whatever the feet do, and the arms go where the eyes go.
        let lens = SIMD2(world.camera.position.x, world.camera.position.z)
        (world.bound, world.burden) = (Walker.angle(from: world.place, to: lens), 0.6)
        height = min(1.78, max(0.7, 1.3 + (world.pitch + 0.14) * 1.4))
        guard abs((world.held[FloorWorld.player]?.place.y ?? 0) - height) > 0.015 || world.held[FloorWorld.player]?.place.x != 0 else { return }
        let clapped = world.held[FloorWorld.player]?.clapped
        world.hold(FloorWorld.player, FloorWorld.slate(at: height, writing: writing))
        world.held[FloorWorld.player]?.clapped = clapped
    }

    /// How well a camera can read a board: all of it inside, big enough, and square to the lens.
    static func reading(_ world: FloorWorld) -> (share: Double, fault: String?) {
        guard let board = world.carried.first(where: { $0.id == "slate" }) else { return (0, "Hold it up!") }
        let view = CameraGeometry(world.camera), turn = simd_quatf(angle: board.turn, axis: SIMD3(0, 1, 0))
        var low = SIMD2(repeating: Double.infinity), high = SIMD2(repeating: -Double.infinity)
        for corner in [SIMD3<Float>(-0.14, 0, 0), SIMD3(0.14, 0, 0), SIMD3(-0.14, 0.24, 0), SIMD3(0.14, 0.24, 0)] {
            guard let seen = view.project(board.position + turn.act(corner))?.frame else { return (0, "In front of the lens, not behind it.") }
            low = simd_min(low, seen)
            high = simd_max(high, seen)
        }
        let size = high.y - low.y, middle = (low + high) / 2
        let front = turn.act(SIMD3<Float>(0, 0, 1)), square = Double(simd_dot(front, simd_normalize(world.camera.position - board.position)))
        if size < 0.17 { return (0.2, "Nearer. I cannot read that.") }
        // Whoever holds it looks at the camera, so their left is the right of the picture.
        if low.x < 0 { return (0.3, "To your left.") }
        if high.x > 1 { return (0.3, "To your right.") }
        if low.y < 0 { return (0.3, size > 0.9 ? "Too near. Back a step." : "Lower.") }
        if high.y > 1 { return (0.3, size > 0.9 ? "Too near. Back a step." : "Higher.") }
        if square < 0.8 { return (0.5, "Turn it to the lens.") }
        let off = simd_length(middle - SIMD2(0.5, 0.5)), share = TakeSheet.near(off, 0, within: 0.22, gone: 0.6) * min(1, 0.55 + size)
        return (share, nil)
    }

    // MARK: One moment

    public mutating func step(_ dt: Float, _ world: inout FloorWorld) {
        run.step(dt, &world, isWaiting: run.moment == .ready)
        hold(&world)
        switch phase {
        case .write, .notes: break
        case .place: line(dt, &world)
        case .ready:
            if run.isSet(world), run.isFramed(world), world.choices.isEmpty, !world.isPerforming { world.choices = [FloorChoice("roll", "The slate is in.", "When you say so, Nora calls the roll")] }
        case .roll, .out, .take, .end: go(dt, &world)
        case .over: if !world.isPerforming { verdict = final }
        }
    }

    /// Bruno looks through the finder and says where he wants it.
    private mutating func line(_ dt: Float, _ world: inout FloorWorld) {
        let isPlaced = run.isFramed(world) && run.isSet(world)
        if !isPlaced { world.goal = nil; return }
        let post = world.slatePost()
        world.goal = isUp ? nil : FloorGoal(world.over(post.place), radius: 0.5, "In front of the lens")
        guard isUp else { return }
        let now = Self.reading(world)
        world.gauges = [FloorGauge("slate", "The board in the picture", now.share, good: 0.7 ... 1)]
        still = now.fault == nil && now.share > 0.6 ? still + Double(dt) : 0
        if still > 0.8, !world.isPerforming { accept("There. I can read it.", &world); return }
        guard let fault = now.fault, world.time > hinted, !world.isPerforming else { return }
        // Nobody keeps a whole company waiting for a piece of wood.
        guard faults < 8 else { accept("That will have to do. We are losing the light.", &world); return }
        faults += 1
        hinted = world.time + 3.2
        if ["Lower.", "Higher."].contains(fault) { world.hint = "The board goes up and down with your eyes. Look down, and it comes down." }
        world.perform([.line("bruno", fault.said, .neutral)])
    }

    /// Bruno has the board where he wants it, or as well as he will get it.
    private mutating func accept(_ words: String, _ world: inout FloorWorld) {
        phase = .ready
        world.goal = nil
        world.title = "Hold it there"
        world.hint = "First they call sound, then camera. Clap only when it is your turn."
        world.perform([.line("bruno", words.said, .warm)])
    }

    // MARK: A take

    private mutating func roll(_ world: inout FloorWorld) {
        phase = .roll
        world.choices = []
        world.title = "Quiet on set"
        world.hint = "Sound. Speed. Camera. Rolling. And then you."
        // Now and then somebody is ready to cry, and nobody waits for a piece of wood.
        isLate = run.number > 0 && world.dice.share() < 0.4 && sheet.end == nil
        run.rollForAll(&world)
    }

    private mutating func go(_ dt: Float, _ world: inout FloorWorld) {
        if phase == .roll, isLate, world.asked?.id == "announce" {
            // Frank does not wait.
            world.stopPerforming()
            world.perform([.wait(1.2), .line("frank", "Action!".said, .warm), .signal("action")])
            world.floor.now("frank", [.say("No time, she is there! End board!".said, .determined)])
            isUp = false
            phase = .out
            world.title = "End board: you come after the scene"
            sheet.out = 0
        }
        if phase == .roll, world.asked?.id == "slate", world.choices.isEmpty { world.choices = [FloorChoice("clap.loud", "Clap"), FloorChoice("clap.soft", "Clap softly", "For a face near by")] }
        let turn = run.pass(dt, &world)
        if turn == .action {
            phase = .take
            world.title = ""
            world.hint = ""
        }
        if phase == .out || phase == .take { leave(&world) }
        if phase == .end { board(&world) }
        if phase == .take, (world.player?.walker.speed ?? 0) > 0.3, !world.floor.isSpeaking(FloorWorld.player) { sheet.steps += Double(dt) }
        if turn == .over, isLate {
            // The camera still runs, and somebody has to be quick.
            phase = .end
            world.stopPerforming()
            world.isRolling = true
            isUp = true
            world.title = "End board!"
            world.hint = "In front of the lens again, and clap before they stop."
            still = world.time
            world.perform([.line("frank", "Keep rolling! End board!".said, .determined), .await("tail", "")])
            run.callCut("Cut!", &world)
        }
        guard turn == .quiet else { return }
        world.isRolling = false
        judge(&world)
    }

    /// In front of the lens once more, and somebody has to know which way up.
    private func board(_ world: inout FloorWorld) {
        world.burden = 1
        guard world.asked?.id == "tail" else { return }
        let post = world.slatePost(), isThere = simd_distance(post.place, world.place) < 0.55
        world.goal = isThere ? nil : FloorGoal(world.over(post.place), radius: 0.5, "In front of the lens")
        world.choices = isThere ? [FloorChoice("clap.up", "Clap it as it is"), FloorChoice("clap.down", "Turn it upside down and clap")] : []
    }

    /// Out of the picture by the shortest way.
    private mutating func leave(_ world: inout FloorWorld) {
        guard sheet.out == nil else { return }
        if !world.sees(world.place, FilmFrame(world.camera)) { sheet.out = world.time - still }
    }

    /// The board comes down: too early, in time, softly or like a shot.
    private mutating func clap(isSoft: Bool, _ world: inout FloorWorld) {
        let now = world.time
        world.held[FloorWorld.player]?.clapped = now
        world.noise(isSoft ? .tape : .clap, at: world.over(world.place, 1.4))
        if phase == .end {
            sheet.end = sheet.end ?? 0
            sheet.isRead = max(sheet.isRead, Self.reading(world).share)
            world.give("tail")
            world.goal = nil
            isUp = false
            return
        }
        guard world.asked?.id == "slate" else {
            sheet.early += 1
            world.floor.now("leo", [.say("Not yet. Nothing is running.".said, .neutral)])
            return
        }
        sheet.isSoft = isSoft
        sheet.isRead = Self.reading(world).share
        isUp = false
        still = world.time
        phase = .out
        world.title = "Out of the picture!"
        world.hint = "By the shortest way, and then stand like a lamp post."
        world.give("slate")
    }

    private mutating func judge(_ world: inout FloorWorld) {
        phase = .notes
        world.comeBack()
        run.reset(&world)
        world.gauges = []
        let verdict = FloorVerdict(notes(), by: "mina")
        if verdict.score >= best?.score ?? 0 { best = verdict }
        world.title = "What Mina thinks"
        world.hint = ""
        world.perform([.line("mina", verdict.remark.said, verdict.isPassed ? .warm : .neutral)])
        world.happenings.append(.sheet(verdict))
        world.choices = best?.isPassed == true ? [FloorChoice("keep", "Here you have it back.")] : run.goHome
        world.choices.append(FloorChoice("again.same", "The next take."))
        world.choices.append(FloorChoice("again.next", "The next shot.", ActingGame.name(setups[(setup + 1) % setups.count])))
        isLate = false
    }

    private func notes() -> [SheetNote] {
        var out = [
            SheetNote("The numbers", 1 - Double(sheet.slips) * 0.35, sheet.slips == 0 ? "Right at once".said : say("\(sheet.slips) wrong first"), weight: 2, good: "The numbers were right. Three people in the cutting room will never know your name, and that is the best praise.", bad: "Look at the board before they roll, not after it."),
            SheetNote("To read", sheet.isRead, say("\(sheet.isRead * 100, digits: 0)% as Bruno wants it"), weight: 2, good: "All of it in the picture, and sharp.", bad: "Half a slate is no slate. Look where the lens looks."),
        ]
        if let end = sheet.end {
            out.append(SheetNote("The end board", end, end > 0.9 ? "Upside down, as it should be".said : "The right way up".said, weight: 2, good: "Upside down, and quick. So everybody knows that it belongs to the end.", bad: "An end board is held upside down. Otherwise somebody looks for the take in front of it."))
        } else {
            out.append(SheetNote("In time", 1 - Double(sheet.early) * 0.5, sheet.early == 0 ? "When it was your turn".said : say("\(sheet.early) times too early"), weight: 2, good: "You waited for \"Rolling\". Many do not.", bad: "Wait until the camera says that it is rolling. Before that nobody sees your clap."))
            if let soft = sheet.isSoft {
                out.append(SheetNote("The clap", soft == isClose ? 1 : 0.4, soft ? "Soft".said : "Loud".said, weight: 1, good: isClose ? "Softly, next to a face. She did not even blink." : "One clean clap. Leo smiled.", bad: isClose ? "On a close-up clap softly. The ear is right there." : "In a wide shot clap properly, or nobody hears it on the pole."))
            }
            let out1 = sheet.out ?? 6
            out.append(SheetNote("Out again", TakeSheet.near(out1, 0, within: 2.2, gone: 6), say("\(out1, digits: 1) seconds"), weight: 1.5, good: "Gone like a ghost.", bad: "Everybody waits until you are out. The shortest way, never past the eyes of the actors."))
        }
        out.append(SheetNote("Still as a lamp post", max(0, 1 - sheet.steps * 0.5), sheet.steps < 0.2 ? "Not a step".said : say("\(sheet.steps, digits: 1) seconds of steps in the scene"), weight: 1, good: "Not a step while they played.", bad: "I heard your shoes in the scene. Stand still until the bell."))
        return out
    }

    private mutating func again(_ isSame: Bool, _ world: inout FloorWorld) {
        world.stopPerforming()
        isNewSetup = !isSame
        if !isSame {
            setup = (setup + 1) % setups.count
            run.setUp(angle, &world)
        }
        isUp = false
        world.perform([.line("nora", isSame ? "Back to one, please!".said : "We turn round. Back to one, please!".said)])
        write(&world)
    }

    // MARK: Hands

    public func prompts(_ world: FloorWorld) -> [FloorPrompt] {
        let at = world.over(world.place, 1.6)
        switch phase {
        case .place where !isUp:
            let post = world.slatePost()
            return simd_distance(post.place, world.place) < 1.3 && run.isFramed(world) ? [FloorPrompt("up", "Hold up the slate", at: at)] : []
        case .roll where isUp && world.asked == nil: return [FloorPrompt("clap", "Clap", at: at)]
        default: return []
        }
    }

    public mutating func act(_ act: FloorAct, on prompt: FloorPrompt?, _ world: inout FloorWorld) -> Bool {
        switch act {
        case let .choose(i):
            guard world.choices.indices.contains(i) else { return true }
            let choice = SetDay.split(world.choices[i].id)
            switch choice.kind {
            case "number": put(Int(choice.rest) ?? 0, &world)
            case "roll": roll(&world)
            case "clap":
                world.choices = []
                if phase == .end { sheet.end = choice.rest == "down" ? 1 : 0.3 }
                clap(isSoft: choice.rest == "soft", &world)
            case "keep":
                phase = .over
                final = best
                world.choices = []
                world.hold(FloorWorld.player, nil)
                world.stopPerforming()
                world.perform([.line("mina", (final?.isPassed == true ? "Clean hands. You may come back." : "My first week was worse. Come back tomorrow.").said, .warm)])
            case "again": again(choice.rest == "same", &world)
            default: break
            }
            return true
        case .use where prompt?.id == "up":
            isUp = true
            still = 0
            let lens = world.camera.position
            world.happenings.append(.look(yaw: atan2(world.place.x - lens.x, world.place.y - lens.z), pitch: -0.14))
            return true
        case .use where prompt?.id == "clap": clap(isSoft: false, &world); return true
        case .gesture: return isUp
        default: return false
        }
    }

    public mutating func end(_ world: inout FloorWorld) {
        (world.bound, world.burden) = (nil, 1)
        world.hold(FloorWorld.player, nil)
        run.clear(&world)
    }
}

public extension SlateGame {
    func expert(_ world: FloorWorld) -> FloorMove {
        switch phase {
        case .write: return written.count < 3 ? .press("number.\(numbers[written.count])", world) : FloorMove()
        case .place:
            guard run.isFramed(world), run.isSet(world) else { return FloorMove() }
            let post = world.slatePost()
            guard isUp else {
                let far = simd_distance(post.place, world.place), isIdle = world.player?.isIdle == true
                // Somebody stands there already: then from the next free place, with long arms.
                if far < 0.3 || far < 1 && isIdle && world.time > hinted { return FloorMove(.use) }
                return isIdle ? FloorMove(.walk(post.place)) : FloorMove()
            }
            return FloorMove(go: aside(world), look: level(world, post.height))
        case .ready: return FloorMove(world.choices.firstIndex { $0.id == "roll" }.map { .choose($0) }, look: level(world, world.slatePost().height))
        case .roll:
            let look = level(world, world.slatePost().height)
            if world.asked?.id == "announce" { return FloorMove(.use, look: look) }
            return FloorMove(world.choices.firstIndex { $0.id == (isClose ? "clap.soft" : "clap.loud") }.map { .choose($0) }, look: look)
        case .out:
            let frames = world.frames(isWholeShot: true)
            guard world.player?.isIdle == true, frames.contains(where: { world.sees(world.place, $0, margin: 0.03) }), let way = world.wayOut(from: world.place, frames) else { return FloorMove() }
            return FloorMove(.walk(way))
        case .end:
            if world.choices.contains(where: { $0.id == "clap.down" }) { return .press("clap.down", world) }
            guard let goal = world.goal, world.player?.isIdle == true else { return FloorMove() }
            return FloorMove(.walk(SIMD2(goal.place.x, goal.place.z)))
        case .notes: return .press(world.choices.contains { $0.id == "keep" } ? "keep" : "again.same", world)
        case .take, .over: return FloorMove()
        }
    }

    /// The board at the height that Bruno wants.
    private func level(_ world: FloorWorld, _ height: Float) -> SIMD2<Float> {
        let lens = world.camera.position
        return SIMD2(atan2(world.place.x - lens.x, world.place.y - lens.z), (height - 1.3) / 1.4 - 0.14)
    }

    /// A little to the side, or nearer, until all of the board is in the picture.
    private func aside(_ world: FloorWorld) -> SIMD2<Float>? {
        guard let board = world.carried.first(where: { $0.id == "slate" }), let seen = CameraGeometry(world.camera).project(board.position + SIMD3(0, 0.12, 0)) else { return nil }
        let right = SIMD2(cos(world.camera.yaw), -sin(world.camera.yaw)), off = Float(0.5 - seen.frame.x)
        guard abs(off) > 0.08 else { return nil }
        return right * (off > 0 ? 1 : -1) * 0.35
    }
}
