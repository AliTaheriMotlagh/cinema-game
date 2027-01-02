import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// The first eyes that see the picture, and the last hands that hold it. While the camera rolls the player sits at the monitor and says at once when something is
/// wrong with it. Afterwards the card is copied, compared, and only then given back.
public struct CheckGame: FloorGame {
    enum Phase: Equatable { case cart, ready, take, notes, copy, rush, numbers, over }

    /// What can go wrong in a lens while everybody looks at the actors.
    enum Fault: String, CaseIterable, Sendable { case soft, bright, dark, crooked }

    public let task = FloorTask.named("set.check")!
    let cast: String
    public private(set) var run: SceneRun
    private(set) var phase = Phase.cart
    public private(set) var verdict: FloorVerdict?
    private var best: FloorVerdict?
    private var final: FloorVerdict?
    private(set) var watch = CheckWatch()
    /// What is wrong right now, and since when.
    private(set) var fault: (kind: Fault, since: Double)?
    /// How far the last one still is from being put right.
    private var fading: (kind: Fault, from: Double, since: Double)?
    private var kinds: [Fault] = []
    private var due = 0.0
    /// The camera as its operator holds it, without anything that is wrong.
    private var clean: CameraState?
    private var setup = 0
    private var spot: SIMD2<Float>?
    private var copied = 0.0
    private var wrong = 0
    /// Files and gigabytes: on the card, on the first drive and on the second one.
    private var files: [(count: Int, size: Double)] = []

    /// So long it takes to go wrong, and so long nobody else notices it, in seconds.
    static let creeping = 0.8
    static let patience = 5.0
    /// Seconds for a card. A real one takes half an hour.
    static let copying = 9.0

    init(_ film: SceneWork, story: Story, cast: String) { (run, self.cast) = (SceneRun(film, story: story, player: nil), cast) }

    private var setups: [AutoCrew.Angle] {
        if run.script.marks.count < 2 { return [.closeA, .master] }
        return run.talker == "a" ? [.closeA, .overB, .closeB, .overA] : [.closeB, .overA, .closeA, .overB]
    }

    private var angle: AutoCrew.Angle { setups[setup % setups.count] }
    public var play: ScenePlay? { run.play }
    public var isBusy: Bool { phase != .notes }
    public var ownsFinder: Bool { phase == .take }
    private var isWhole: Bool { files.allSatisfy { $0.count == files.first?.count } }

    // MARK: To the monitor

    public mutating func begin(_ world: inout FloorWorld) {
        run.bringOnEverybody(but: cast, &world)
        run.lightScene(&world, after: 3)
        run.setUp(angle, &world)
        world.isFeedWanted = true
        world.title = "To the copying station"
        world.hint = "Every picture of the day arrives there first."
        world.perform([
            .line("mina", "Today you sit at the monitor. Everybody else looks at the actors, and you look at the picture.".said, .warm),
            .line("bruno", "Out of focus, too bright, too dark, or crooked. Say it at once, and say which. After the take it is too late.".said, .neutral),
        ])
    }

    private func isThere(_ world: FloorWorld) -> Bool { spot.map { simd_distance($0, world.place) < 0.7 } ?? false }

    private mutating func getReady(_ world: inout FloorWorld) {
        phase = .ready
        turnToCart(&world)
        world.goal = nil
        world.choices = []
        world.title = "Your eyes stay on the picture"
        world.hint = "First the eyes of the actor, then the brightest place, then the darkest, then the edges. And again from the beginning."
    }

    /// The player and their eye turn to the table with the drives, so that they see what they are working on.
    private func turnToCart(_ world: inout FloorWorld) {
        guard let cart = world.plan.equipment.first(where: { $0.item == "drives" }) else { return }
        let gap = SIMD2(cart.position.x, cart.position.z) - world.place
        guard simd_length(gap) > 0.2 else { return }
        world.floor.command(FloorWorld.player, [.face(atan2(gap.x, gap.y))])
        world.happenings.append(.look(yaw: atan2(-gap.x, -gap.y) + 0.2, pitch: -0.2))
    }

    private mutating func wait(_ world: inout FloorWorld) {
        let isPlaced = run.isFramed(world) && run.isSet(world) && isThere(world)
        if !isPlaced { world.choices = [] } else if world.choices.isEmpty, !world.isPerforming { world.choices = [FloorChoice("roll", "The picture is good.", "When you say so, Nora calls the roll")] }
    }

    // MARK: A take

    private mutating func roll(_ world: inout FloorWorld) {
        phase = .take
        watch = CheckWatch()
        (fault, fading, due) = (nil, nil, .infinity)
        world.choices = [FloorChoice("tool.soft", "Out of focus"), FloorChoice("tool.bright", "Too bright"), FloorChoice("tool.dark", "Too dark"), FloorChoice("tool.crooked", "Crooked")]
        world.title = "Quiet on set"
        world.hint = ""
        world.isInFinder = true
        run.rollForAll(&world)
    }

    private mutating func go(_ dt: Float, _ world: inout FloorWorld) {
        let turn = run.pass(dt, &world)
        if turn == .action {
            (world.title, world.hint) = ("", "")
            due = world.time + 2 + world.dice.share() * 1.5
        }
        if run.moment == .playing { watchOver(&world) }
        if turn == .over {
            // What began with the last word nobody could see in time.
            if let fault, world.time - fault.since > Self.patience * 0.6 { watch.miss() }
            (fault, fading) = (nil, nil)
            world.choices = []
        }
        guard turn == .quiet else { return }
        judge(&world)
    }

    /// Something goes wrong, somebody says it or nobody does, and after a while the next thing goes wrong.
    private mutating func watchOver(_ world: inout FloorWorld) {
        if let now = fault {
            guard world.time - now.since > Self.patience else { return }
            watch.miss()
            world.hint = Self.missed(now.kind)
            putRight(&world)
        } else if world.time >= due {
            if kinds.isEmpty {
                // Each of them comes once before one comes again.
                var all = Fault.allCases
                while !all.isEmpty { kinds.append(all.remove(at: min(all.count - 1, Int(world.dice.share() * Double(all.count))))) }
            }
            fault = (kinds.removeFirst(), world.time)
            world.hint = ""
        }
    }

    private mutating func putRight(_ world: inout FloorWorld) {
        if let now = fault { fading = (now.kind, Self.strength(now.since, world.time), world.time) }
        fault = nil
        due = world.time + 2.2 + world.dice.share() * 2.6
    }

    private mutating func name(_ kind: Fault, _ world: inout FloorWorld) {
        guard run.moment == .playing else { return }
        guard let now = fault else {
            watch.cry()
            world.hint = "Nothing was wrong. Whoever calls for nothing is not heard the next time."
            return
        }
        guard now.kind == kind else {
            watch.err()
            world.hint = "Something is wrong, and it is something else."
            return
        }
        watch.find(after: max(0, world.time - now.since - Self.creeping / 2))
        world.noise(.put)
        world.hint = Self.found(kind)
        putRight(&world)
    }

    private static func found(_ kind: Fault) -> String {
        switch kind {
        case .soft: "Right. Mina turns the ring back to the eyes.".said
        case .bright: "Right. The light places were only white, and that never comes back. Bruno closes the iris.".said
        case .dark: "Right. In the dark there is nothing left but noise. Bruno opens the iris.".said
        case .crooked: "Right. Bruno looks at the bubble and has it level again.".said
        }
    }

    private static func missed(_ kind: Fault) -> String {
        switch kind {
        case .soft: "The eyes were out of focus, and nobody has said it.".said
        case .bright: "The light places were only white, and nobody has said it.".said
        case .dark: "It was too dark, and nobody has said it.".said
        case .crooked: "The picture was crooked, and nobody has said it.".said
        }
    }

    /// How far it has gone wrong by now, from 0 to 1.
    static func strength(_ since: Double, _ now: Double) -> Double {
        let x = min(1, max(0, (now - since) / creeping))
        return x * x * (3 - 2 * x)
    }

    /// The picture with what is wrong in it.
    private func spoilt(_ camera: CameraState, _ world: FloorWorld) -> CameraState {
        var out = camera
        out.exposure = FocusScale.opened(camera.exposure, to: FocusGame.stop)
        func apply(_ kind: Fault, _ much: Double) {
            guard much > 0.001 else { return }
            switch kind {
            case .soft: out.focusDistance += (Self.beside(out) - out.focusDistance) * much
            case .bright: out.exposure.neutralDensity -= 2.5 * much
            case .dark: out.exposure.neutralDensity += 2.8 * much
            case .crooked: out.roll += Float(7 * much) * .pi / 180
            }
        }
        if let fading { apply(fading.kind, fading.from * (1 - min(1, (world.time - fading.since) / 0.35))) }
        if let fault { apply(fault.kind, Self.strength(fault.since, world.time)) }
        return out
    }

    /// So near before the face that everybody could see it, if they looked.
    private static func beside(_ camera: CameraState) -> Double {
        var near = camera.focusDistance
        for _ in 0 ..< 24 {
            near *= 0.92
            var other = camera
            other.focusDistance = near
            if other.softness(at: camera.focusDistance) > 7 { break }
        }
        return near
    }

    private mutating func judge(_ world: inout FloorWorld) {
        phase = .notes
        world.comeBack()
        run.reset(&world)
        world.isInFinder = false
        let sheet = FloorVerdict(watch.notes(), by: "mina")
        if sheet.score >= best?.score ?? 0 { best = sheet }
        world.title = "What Mina thinks"
        world.hint = ""
        world.perform([.line("mina", sheet.remark.said, sheet.isPassed ? .warm : .determined)])
        world.happenings.append(.sheet(sheet))
        world.choices = best?.isPassed == true ? [FloorChoice("keep", "Then give me the card.", "It exists only once until you have copied it")] : run.goHome
        if !sheet.isPassed { world.choices.append(FloorChoice("again.same", "Once more, the same.")) }
        world.choices.append(FloorChoice("again.next", "The next picture.", ActingGame.name(setups[(setup + 1) % setups.count])))
    }

    private mutating func again(_ isSame: Bool, _ world: inout FloorWorld) {
        world.stopPerforming()
        world.choices = []
        world.perform([.line("nora", "Back to one, please!".said)])
        if !isSame {
            setup = (setup + 1) % setups.count
            run.setUp(angle, &world)
            spot = nil
        }
        getReady(&world)
    }

    // MARK: The card

    /// The true answer is somewhere among the others.
    private func mixed(_ answers: [FloorChoice], _ world: inout FloorWorld) -> [FloorChoice] {
        let first = min(answers.count - 1, Int(world.dice.share() * Double(answers.count)))
        return Array(answers[first...] + answers[..<first])
    }

    private mutating func takeCard(_ world: inout FloorWorld) {
        phase = .copy
        world.stopPerforming()
        turnToCart(&world)
        world.title = "How do you copy it?"
        world.hint = "Red tape on the card means: this is the only one."
        world.perform([.line("mina", "Here is the card. Everything that we have shot is on it, and nowhere else.".said, .determined)])
        world.choices = mixed([
            FloorChoice("copy.right", "Copy it onto two drives, with a checksum", "The program reads everything once more and compares"),
            FloorChoice("copy.one", "Copy it onto one drive", "The second copy can wait until tonight"),
            FloorChoice("copy.move", "Move the files to a drive", "Then the card is empty at once"),
        ], &world)
    }

    private mutating func copy(_ way: String, _ world: inout FloorWorld) {
        world.stopPerforming()
        world.choices = []
        if way != "right" { wrong += 1 }
        let words = switch way {
        case "right": "Yes. A checksum is like a fingerprint: if a single bit is different, it is another one."
        case "one": "And if somebody trips over that drive? Two copies, and the program compares both of them with the card."
        default: "Never move anything. If the cable comes loose in the middle, half of it is nowhere. Two copies, and the program compares them."
        }
        world.perform([.line("mina", words.said, way == "right" ? .warm : .determined)])
        phase = .rush
        copied = 0
        world.title = "Both copies are running"
        world.hint = ""
        // Once it comes out right, and once it does not.
        let count = 28 + Int(world.dice.share() * 30), size = Double(count) * (7.4 + world.dice.share() * 3)
        files = [(count, size), (count, size), (count, size)]
        if world.dice.share() < 0.55 {
            let which = world.dice.share() < 0.5 ? 1 : 2, lost = world.dice.share() < 0.6 ? 1 : 2
            files[which] = (count - lost, size * Double(count - lost) / Double(count))
        }
    }

    private mutating func copyOn(_ dt: Float, _ world: inout FloorWorld) {
        let asks = 0.35
        // Nora comes in the middle of it, and it waits for the answer before it is over.
        let isAsking = world.choices.first?.id.hasPrefix("rush.") == true, before = copied
        if !isAsking || copied < 0.9 { copied = min(1, copied + Double(dt) / Self.copying) }
        world.gauges = [FloorGauge("copy", "Two copies", copied, good: 0.99 ... 1, text: say("\(copied * 100, digits: 0)%"))]
        if before < asks, copied >= asks {
            world.title = "Nora wants the card"
            world.perform([.line("nora", "I need that card in the camera, now! The next picture is ready.".said, .determined)])
            world.choices = mixed([
                FloorChoice("rush.right", "Not before both copies have been checked.", "Mina has a fresh card in her bag"),
                FloorChoice("rush.give", "Take it. The first copy is nearly there."),
                FloorChoice("rush.format", "I format it for you.", "Then it goes even faster"),
            ], &world)
        }
        guard copied >= 1, world.choices.isEmpty, !world.isPerforming else { return }
        compare(&world)
    }

    private mutating func answer(_ way: String, _ world: inout FloorWorld) {
        world.stopPerforming()
        world.choices = []
        if way == "right" {
            world.perform([.line("nora", "You are right. Mina, a fresh card, please!".said, .warm)])
        } else {
            wrong += 1
            world.perform([.line("mina", "Stop! As long as it exists only once, nobody takes it away. Nora, here is a fresh one.".said, .determined)])
        }
        world.title = "Both copies are running"
    }

    private mutating func compare(_ world: inout FloorWorld) {
        phase = .numbers
        world.title = "Compare the numbers"
        world.hint = "As many files, and as many gigabytes. Only then is it the same."
        let most = files.map(\.size).max() ?? 1, names = ["The card", "Drive 1", "Drive 2"]
        world.gauges = files.enumerated().map { i, one in
            FloorGauge("drive.\(i)", names[i], one.size / most * 0.96, good: 0.955 ... 0.965, text: say("\(one.count) files, \(one.size, digits: 1) GB"))
        }
        world.choices = mixed([FloorChoice("check.whole", "All three are the same.", "The card may be formatted"), FloorChoice("check.again", "One of the drives is not complete.", "Copy that one again")], &world)
    }

    private mutating func check(_ saysWhole: Bool, _ world: inout FloorWorld) {
        let isRight = saysWhole == isWhole
        if !isRight { wrong += 1 }
        world.choices = []
        world.hint = ""
        world.gauges = []
        let words = switch (isRight, isWhole) {
        case (true, true): "All the same. Green tape on it: now it may be formatted."
        case (true, false): "Good that somebody has counted. Once more, and now it is complete. Green tape on it!"
        case (false, true): "Count again: they are all the same. Green tape on it, it may be formatted."
        case (false, false): "Count again: one of them has less than the card. If we had formatted it now, that picture would be gone for ever."
        }
        world.perform([.line("mina", words.said, isRight ? .warm : .determined)])
        let share = max(0, 1 - Double(wrong) * 0.4)
        var last = best ?? FloorVerdict(parts: [], by: "mina", remark: "")
        last.parts.append(.init("The card", share, wrong == 0 ? "Copied twice, and compared".said : wrong == 1 ? "One wrong answer".said : say("\(wrong) wrong answers")))
        last.score = Int((Double(last.score) * 0.82 + share * 18).rounded())
        final = last
        world.title = ""
        phase = .over
    }

    // MARK: One moment

    public mutating func step(_ dt: Float, _ world: inout FloorWorld) {
        // Whoever holds the camera goes on from where it really was.
        if let clean { world.camera = clean }
        run.step(dt, &world, isWaiting: run.moment == .ready)
        if spot == nil, run.isFramed(world) { spot = world.standing(behind: "drives", run.opening) }
        let isAway = spot != nil && !isThere(world)
        switch phase {
        case .cart:
            world.goal = isAway ? spot.map { FloorGoal(world.over($0), radius: 0.5, "The copying station") } : nil
            if spot != nil, !isAway { getReady(&world) }
        case .ready:
            world.goal = isAway ? spot.map { FloorGoal(world.over($0), radius: 0.5, "The copying station") } : nil
            wait(&world)
        case .take: go(dt, &world)
        case .rush: copyOn(dt, &world)
        case .notes, .copy, .numbers: break
        case .over: if !world.isPerforming { verdict = final }
        }
        if phase == .take {
            clean = world.camera
            world.camera = spoilt(world.camera, world)
        } else { clean = nil }
    }

    // MARK: Hands

    public mutating func act(_ act: FloorAct, on prompt: FloorPrompt?, _ world: inout FloorWorld) -> Bool {
        switch act {
        case let .choose(i):
            guard world.choices.indices.contains(i) else { return true }
            let choice = SetDay.split(world.choices[i].id)
            switch choice.kind {
            case "roll": roll(&world)
            case "tool": if let kind = Fault(rawValue: choice.rest) { name(kind, &world) }
            case "keep": takeCard(&world)
            case "again": again(choice.rest == "same", &world)
            case "copy": copy(choice.rest, &world)
            case "rush": answer(choice.rest, &world)
            case "check": check(choice.rest == "whole", &world)
            default: break
            }
            return true
        case .gesture, .walk, .finder, .leave: return phase == .take
        default: return false
        }
    }

    public mutating func end(_ world: inout FloorWorld) {
        if let clean { world.camera = clean }
        clean = nil
        world.gauges = []
        run.clear(&world)
    }
}

public extension CheckGame {
    func expert(_ world: FloorWorld) -> FloorMove {
        switch phase {
        case .cart: return world.player?.isIdle == true ? spot.map { FloorMove(.walk($0)) } ?? FloorMove() : FloorMove()
        case .ready:
            guard isThere(world) else { return world.player?.isIdle == true ? spot.map { FloorMove(.walk($0)) } ?? FloorMove() : FloorMove() }
            return .press("roll", world)
        case .take:
            guard let fault, Self.strength(fault.since, world.time) > 0.6 else { return FloorMove() }
            return .press("tool.\(fault.kind.rawValue)", world)
        case .notes: return .press(world.choices.contains { $0.id == "keep" } ? "keep" : "again.same", world)
        case .copy: return .press("copy.right", world)
        case .rush: return .press("rush.right", world)
        case .numbers: return .press(isWhole ? "check.whole" : "check.again", world)
        case .over: return FloorMove()
        }
    }
}

/// What somebody at the monitor has seen in a take, and how soon.
struct CheckWatch: Sendable {
    /// Seconds from when something could be seen until it was said.
    private(set) var found: [Double] = []
    private(set) var missed = 0
    private(set) var wrong = 0
    private(set) var cries = 0

    mutating func find(after seconds: Double) { found.append(seconds) }
    mutating func miss() { missed += 1 }
    /// Something was wrong, and they said something else.
    mutating func err() { wrong += 1 }
    /// Nothing was wrong.
    mutating func cry() { cries += 1 }

    func notes() -> [SheetNote] {
        let all = found.count + missed, mean = found.isEmpty ? CheckGame.patience : found.reduce(0, +) / Double(found.count), errors = wrong + cries
        return [
            SheetNote(
                "What you have seen", all == 0 ? 1 : TakeSheet.near(1 - Double(found.count) / Double(all), 0, within: 0.05, gone: 0.75), say("\(found.count) of \(all) faults found"), weight: 3,
                good: "You have seen everything. So nobody has to shoot this again tomorrow.", bad: "You looked at the actors, like everybody else. Go round the picture with your eyes: the eyes, the light, the dark, the edges."
            ),
            SheetNote(
                "How soon", TakeSheet.near(mean, 0, within: 1.6, gone: 4.6), say("After \(mean, digits: 1) seconds"), weight: 1.5,
                good: "You said it while there was still something to save.", bad: "You were sure too late. Say it first, and explain it afterwards."
            ),
            SheetNote(
                "The right word", TakeSheet.near(Double(errors), 0, within: 0.2, gone: 4), errors == 0 ? "No false alarm".said : errors == 1 ? "One wrong word".said : say("\(errors) wrong words"), weight: 1.25,
                good: "Never one word too many. That is why they listen to you.", bad: "Look first, and then say what it is. Whoever calls for nothing is not heard the next time."
            ),
        ]
    }
}

extension FloorWorld {
    /// Behind a thing of the crew, with the set before one's eyes, and never in the picture.
    func standing(behind item: String, _ opening: People) -> SIMD2<Float> {
        let cart = plan.equipment.first { $0.item == item }.map { SIMD2($0.position.x, $0.position.z) } ?? plan.village.place
        let middle = opening.values.reduce(SIMD2<Float>.zero) { $0 + SIMD2($1.hips.x, $1.hips.z) } / Float(max(1, opening.count)), away = simd_normalize(cart - middle + SIMD2(0, 1e-4))
        let frames = frames(isWholeShot: true), base = atan2(away.x, away.y)
        /// Where there is room to stand, so far from it.
        func around(_ distances: [Float]) -> [SIMD2<Float>] {
            distances.flatMap { far in [Float(0), 0.5, -0.5, 1, -1, 1.6, -1.6, 2.3, -2.3, .pi].map { cart + SIMD2(sin(base + $0), cos(base + $0)) * far } }.filter { isClear($0) && reaches($0) }
        }
        func isUnseen(_ place: SIMD2<Float>, by margin: Double) -> Bool { !frames.contains { sees(place, $0, margin: margin) } }
        // In the open one picture can take in the cart and whoever stands at it. Cables are long. And a camera on a shoulder turns with whoever walks, so a little
        // room beside the picture is worth some steps.
        let near = around([0.62, 0.85, 1.15]), far = around([1.7, 2.3, 3, 3.8, 5, 6.5, 8])
        for margin in [0.16, 0.04] { if let place = near.first(where: { isUnseen($0, by: margin) }) ?? far.first(where: { isUnseen($0, by: margin) }) { return place } }
        return near.first ?? floor.ground.nearest(cart)
    }
}
