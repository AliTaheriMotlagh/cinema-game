import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// Leo's pole in the hands of the player: the right microphone, a place that reaches everybody, the edge of the picture,
/// and then a whole take with the arms over the head. The view leads the microphone: to the sides, up and down.
public struct BoomGame: FloorGame {
    enum Phase: Equatable { case microphone, place, edge, back, ready, take, report, notes, tone, over }

    public let task = FloorTask.named("set.boom")!
    let cast: String
    public private(set) var run: SceneRun
    private(set) var phase = Phase.microphone
    private(set) var pole = PoleHands()
    public private(set) var verdict: FloorVerdict?
    private var best: FloorVerdict?
    private var final: FloorVerdict?
    private var wrong = 0
    private var watch = BoomWatch()
    private var still = 0.0
    private var remarked = 0.0
    /// When a plane goes over, and until when it can be heard.
    private var plane: (from: Double, to: Double)?
    private var setup = 0
    private var tone = 0.0
    private var unrest = 0.0

    /// Seconds of nothing that every room is recorded with.
    static let silence = 12.0

    init(_ film: SceneWork, story: Story, cast: String) { (run, self.cast) = (SceneRun(film, story: story, player: .sound), cast) }

    /// Somebody who begins far from where they speak is out of reach of any pole, and so is a picture of them alone.
    private var setups: [AutoCrew.Angle] { SceneRun.setups(run.talker, isAlone: run.script.marks.count < 2).filter { $0.favours.map(isHere) ?? true } }
    private func isHere(_ part: String) -> Bool {
        guard let begins = run.opening[part], let speaks = run.speaking[part] else { return true }
        return simd_distance(begins.chest, speaks.chest) < 1
    }
    public var play: ScenePlay? { run.play }
    public var isBusy: Bool { phase != .microphone && phase != .notes }

    static func isInside(_ manifest: SetManifest) -> Bool { !["alley", "desert", "yard", "roof", "florist", "premiere"].contains(manifest.id) }

    // MARK: Getting ready

    public mutating func begin(_ world: inout FloorWorld) {
        world.title = "Which microphone?"
        run.bringOnEverybody(but: cast, &world)
        run.read(world)
        run.lightScene(&world, after: 3)
        run.setUp(setups[0], &world)
        _ = turnRound(&world, from: 0)
        world.perform([.line("leo", "First the microphone. Look at the set. Where are we?".said, .warm)])
        world.choices = [
            FloorChoice("mic.long", "The long one in its fur", "Reaches far and does not mind the wind"),
            FloorChoice("mic.short", "The short one", "Hears what is near and leaves the walls alone"),
            FloorChoice("mic.wire", "The small one with the clip", "Lives under a shirt"),
        ]
    }

    private mutating func take(_ microphone: String, _ world: inout FloorWorld) {
        let isInside = Self.isInside(world.manifest), right = isInside ? "short" : "long"
        world.stopPerforming()
        guard microphone == right else {
            wrong += 1
            let why = switch microphone {
            case "wire": "That one goes under a shirt and hears every button. You asked for the pole."
            case "long": "In a room the long one hears the walls as well. It sounds as if they sat in a bathtub."
            default: "Out here the short one hears the wind and the road. It needs its fur, and more reach."
            }
            world.perform([.line("leo", why.said, .neutral)])
            world.choices.removeAll { $0.id == "mic.\(microphone)" }
            return
        }
        world.choices = []
        world.noise(.lift)
        phase = .place
        world.title = "Find your place"
        world.hint = "Where do you reach everybody, and nobody sees you?"
        world.isFeedWanted = true
        world.perform([.line("leo", "That one. Now find a place where you reach both of them and Bruno does not see you. And mind where the key comes from.".said, .warm)])
        remarked = world.time
    }

    // MARK: The pole

    /// The body goes where the stick says and looks where the microphone is. Over the shoulder it is only a long stick.
    private mutating func hold(_ dt: Float, _ world: inout FloorWorld) {
        guard phase != .microphone, phase != .over, let me = world.player else { return }
        let feet = me.walker.position
        guard pole.isUp else {
            pole.rest(dt)
            (world.bound, world.burden, world.ears) = (nil, 0.9, nil)
            let ahead = SIMD3(sin(me.walker.facing), 0, cos(me.walker.facing)), left = SIMD3(ahead.z, 0, -ahead.x)
            let tip = SIMD3<Float>(0.2, 2.75, 0.55), end = SIMD3<Float>(0.24, 0.35, 0.1), along = tip - end
            func out(_ p: SIMD3<Float>) -> SIMD3<Float> { feet + ahead * p.z + left * p.x + SIMD3(0, p.y, 0) }
            world.boom = Boom(holder: FloorWorld.player, tip: out(tip), target: out(tip) + SIMD3(0, -0.3, 0) + ahead * 0.2)
            world.boom?.end = out(end)
            // The upper hand at the height of the chest, and the other one at the hip.
            func on(_ high: Float) -> SIMD3<Float> { end + along * ((high - end.y) / along.y) }
            world.floor.now(FloorWorld.player, [.grasp(.left, on(1.3), along: along), .grasp(.right, on(0.98), along: along)])
            return
        }
        (world.bound, world.burden) = (world.yaw + .pi, 0.55)
        let aim = aim(world)
        pole.hold(dt, at: aim.tip, reach: aim.reach)
        world.boom = Boom(holder: FloorWorld.player, tip: pole.tip, target: aim.target)
        world.ears = pole.tip
        world.raise()
    }

    /// Where the eyes want the microphone: over whoever is nearest to the middle of the view, as high as the view is tilted.
    /// Between two people it glides from the one's distance to the other's: only a fast hand makes a pole knock.
    private func aim(_ world: FloorWorld) -> (tip: SIMD3<Float>, target: SIMD3<Float>, reach: Float) {
        let here = world.place, ahead = SIMD2<Float>(-sin(world.yaw), -cos(world.yaw)), look = atan2(ahead.x, ahead.y)
        var far: Float = 0, tall: Float = 0, all: Float = 0, off = Float.infinity, mouth: SIMD3<Float>?
        for id in run.parts.values.sorted() {
            guard let face = world.people[id] else { continue }
            let at = face.mouth + face.facing * 0.22, gap = SIMD2(at.x, at.z) - here
            let angle = abs(Walker.difference(look, atan2(gap.x, gap.y))), share: Float = 1 / ((angle + 0.02) * (angle + 0.02))
            far += simd_length(gap) * share
            tall += face.mouth.y * share
            all += share
            if angle < off { (off, mouth) = (angle, face.mouth) }
        }
        let high: Float = all > 0 ? tall / all : world.over(here).y + 1.5
        let reach: Float = min(PoleHands.longest, max(0.9, all > 0 ? far / all : pole.reach))
        let up: Float = min(1.6, max(0.1, 0.55 + (world.pitch + 0.14) * 1.3))
        let tip = SIMD3(here.x + ahead.x * reach, high + up, here.y + ahead.y * reach)
        return (tip, off < 0.45 ? mouth ?? tip - SIMD3(0, 0.5, 0) : SIMD3(tip.x, high, tip.z), reach)
    }

    private mutating func lift(_ world: inout FloorWorld) {
        guard !pole.isUp else { return }
        pole.lift(from: world.boom?.tip ?? world.over(world.place, 2.4))
        world.noise(.rustle)
        // The eyes go to whoever speaks first.
        guard let id = run.nextSpeaker, let face = world.people[id] else { return }
        let isNear = world.distance(to: face.mouth) < PoleHands.longest + 1
        look(at: isNear ? face : world.people[seen] ?? face, &world)
    }

    private func look(at face: Landmarks, _ world: inout FloorWorld) {
        let at = face.mouth + face.facing * 0.22, gap = SIMD2(at.x, at.z) - world.place
        world.happenings.append(.look(yaw: atan2(-gap.x, -gap.y), pitch: -0.05))
    }

    // MARK: One moment

    public mutating func step(_ dt: Float, _ world: inout FloorWorld) {
        run.step(dt, &world, isWaiting: run.moment == .ready)
        hold(dt, &world)
        gauge(&world)
        switch phase {
        case .microphone, .notes, .report: break
        // The last word is said before anybody shakes hands.
        case .over: if !world.isPerforming { verdict = final }
        case .place: search(dt, &world)
        case .edge: come(dt, &world)
        case .back: goBack(dt, &world)
        case .ready: wait(&world)
        case .take: go(dt, &world)
        case .tone: listen(dt, &world)
        }
    }

    /// The needle on Leo's recorder.
    private func gauge(_ world: inout FloorWorld) {
        guard pole.isUp, let boom = world.boom else { world.gauges = []; return }
        let id = run.speaker(world)
        guard let face = world.people[id] else { return }
        let gain = BoomScience.level(of: face.mouth, facing: face.facing, tip: boom.tip, target: boom.target)
        let level = min(0, max(-40, gain - 12)), isTired = pole.strength < 0.3
        world.gauges = [
            FloorGauge("level", "Level|of a sound", (level + 40) / 40, good: 0.52 ... 0.8, text: say("\(level, digits: 0) dBFS")),
            FloorGauge("arms", isTired ? "Your arms are tired" : "Arms", Double(pole.strength), good: 0.3 ... 1),
        ]
    }

    /// Where the pole stands is a question with one or two good answers in every room.
    enum Fault: Hashable { case seen, far, near, shaded }

    /// `isAhead` asks about the picture that is planned, before the camera stands there.
    static func fault(at place: SIMD2<Float>, _ world: FloorWorld, _ run: SceneRun, isAhead: Bool = false, margin: Double = 0) -> Fault? {
        let frames = isAhead ? world.shot : world.frames(isWholeShot: true), camera = isAhead ? world.shot.first?.camera ?? world.camera : world.camera
        for person in Array(run.opening.values) + Array(run.speaking.values) where simd_distance(SIMD2(person.chest.x, person.chest.z), place) < 0.8 { return .near }
        if frames.contains(where: { world.sees(place, $0, margin: margin) }) { return .seen }
        let over = world.over(place, 1.94)
        for (_, person) in run.speaking.sorted(by: { $0.key < $1.key }) {
            let at = person.mouth + person.facing * 0.22, gap = SIMD2(at.x, at.z) - place
            if simd_length(gap) > PoleHands.longest - 0.1 { return .far }
        }
        for (_, person) in run.speaking.sorted(by: { $0.key < $1.key }) {
            let at = person.mouth + person.facing * 0.22, tip = at + SIMD3(0, Booming.height(over: at, camera), 0)
            if BoomScience.shadow(on: person, tip: tip, end: over, lamps: run.film.state.lights) > 0.3 { return .shaded }
        }
        return nil
    }

    /// The best place there is, for whoever asks for it and for a machine that plays.
    func goodPlace(_ world: FloorWorld, isAhead: Bool = false) -> SIMD2<Float>? {
        let mouths = run.speaking.values.map(\.mouth)
        guard !mouths.isEmpty else { return nil }
        let middle = mouths.reduce(.zero, +) / Float(mouths.count), centre = SIMD2(middle.x, middle.z), ground = world.floor.ground
        var found: [(place: SIMD2<Float>, cost: Float)] = []
        for reach in [Float(1.7), 2, 2.4, 2.8, 3.2, 3.6] {
            for turn in 0 ..< 24 {
                let angle = Float(turn) / 24 * 2 * .pi, place = centre + SIMD2(sin(angle), cos(angle)) * reach
                guard ground.isFree(place, radius: 0.3), Self.fault(at: place, world, run, isAhead: isAhead, margin: 0.07) == nil else { continue }
                let others = world.floor.people.filter { $0.id != FloorWorld.player }.map { simd_distance($0.place, place) }.min() ?? 9
                found.append((place, reach * 0.5 + simd_distance(place, world.place) * 0.15 + max(0, 0.7 - others) * 4))
            }
        }
        return found.sorted { $0.cost < $1.cost }.prefix(10).first { world.reaches($0.place) }?.place
    }

    private mutating func search(_ dt: Float, _ world: inout FloorWorld) {
        // What was a good place may be none any more, when the picture has changed.
        if let goal = world.goal, Self.fault(at: SIMD2(goal.place.x, goal.place.z), world, run) != nil { world.goal = nil }
        // Somebody who has looked for it long enough is shown.
        if world.goal == nil, world.time - remarked > 24, !world.isPerforming, let place = goodPlace(world) {
            world.goal = FloorGoal(world.over(place), radius: 0.35, "A good place for the pole")
            world.perform([.line("leo", "Try over there.".said, .warm)])
        }
        let speed = world.player?.walker.speed ?? 1, isPlaced = run.isFramed(world) && run.isSet(world)
        still = speed < 0.1 ? still + Double(dt) : 0
        // While Bruno still looks for his frame nobody can say where its edge is.
        guard still > 0.9, isPlaced, !world.isPerforming, world.boom != nil, let centre = run.speaking.values.first?.chest, world.distance(to: centre) < 6.5 else { return }
        still = -2.5
        guard let fault = Self.fault(at: world.place, world, run) else {
            world.goal = nil
            phase = .edge
            world.title = say("Lift it, and come down slowly over \(run.story.character(favoured).said)")
            world.hint = "Look to lead the microphone. Up and down is its height."
            lift(&world)
            world.perform([.line("leo", "Yes. From here. Arms up, and come down slowly until Bruno sees you.".said, .warm)])
            return
        }
        let words = switch fault {
        case .seen: "Bruno has you in the picture there."
        case .far: "From there you do not reach both. The pole is long, but not that long."
        case .near: "You are nearly in the scene. They need air."
        case .shaded: "There the pole hangs in front of the key. Its shadow will be on a face."
        }
        world.perform([.line("leo", words.said, .neutral)])
    }

    /// Down until the lens sees it: after that the hands know where the edge is.
    private mutating func come(_ dt: Float, _ world: inout FloorWorld) {
        guard let boom = world.boom, !world.isPerforming, BoomWatch.isSeen(boom, FilmFrame(world.camera)) else { return }
        phase = .back
        still = 0
        world.title = "Up again, a hand over the edge"
        world.perform([.line("bruno", "Stop. I see you!".said, .warm), .line("leo", "That is the edge. Remember it. Up a hand, and stay there.".said, .warm)])
    }

    /// The face that this picture is for. Over anybody else the edge is somewhere else.
    private var seen: String { run.parts[favoured] ?? run.parts.values.min() ?? FloorWorld.player }
    private var favoured: String {
        let wanted = run.angle.favours ?? run.talker
        return isHere(wanted) ? wanted : run.script.marks.keys.sorted().first(where: isHere) ?? wanted
    }

    private mutating func goBack(_ dt: Float, _ world: inout FloorWorld) {
        guard let boom = world.boom, let face = world.people[seen] else { return }
        let isClean = !BoomWatch.isSeen(boom, FilmFrame(world.camera)), isNear = BoomWatch.share(boom, face, world.camera) > 0.6
        still = isClean && isNear ? still + Double(dt) : 0
        guard still > 0.7, !world.isPerforming else { return }
        stayReady(&world)
    }

    private mutating func stayReady(_ world: inout FloorWorld) {
        phase = .ready
        still = 0
        world.title = "Arms down until they call you"
        world.hint = "Everybody is tired in the end. Lift it late, and lower it early."
        world.choices = [FloorChoice("roll", "Sound is ready.", "When you say so, Nora calls the roll")]
        pole.lower()
    }

    private func wait(_ world: inout FloorWorld) {
        let isPlaced = run.isFramed(world) && run.isSet(world)
        if isPlaced, world.choices.isEmpty, !world.isPerforming { world.choices = [FloorChoice("roll", "Sound is ready.", "When you say so, Nora calls the roll")] }
        if !isPlaced, !world.choices.isEmpty, run.number > 0 { world.choices = [] }
    }

    // MARK: A take

    private mutating func roll(_ world: inout FloorWorld) {
        phase = .take
        watch = BoomWatch()
        plane = nil
        world.choices = []
        world.title = "Quiet on set"
        world.hint = "Be over the next one before they speak."
        lift(&world)
        run.rollForAll(&world)
    }

    /// Something is always in the air: in the first take for certain, and later now and then.
    private mutating func startPlane(_ world: inout FloorWorld) {
        guard run.number == 1 || world.dice.share() < 0.35 else { return }
        let from = world.time + 5 + world.dice.share() * 9
        plane = (from, from + 7)
    }

    private mutating func go(_ dt: Float, _ world: inout FloorWorld) {
        let turn = run.pass(dt, &world)
        if turn == .action {
            world.title = ""
            startPlane(&world)
        }
        if run.moment == .playing {
            let isOver = plane.map { world.time >= $0.from && world.time < $0.to } ?? false
            if let from = plane?.from, world.time >= from, world.time - Double(dt) < from { world.noise(.plane, at: world.over(world.place, 9)) }
            let seen = watch.look(world, run, pull: pole.pull, plane: isOver)
            if seen.knock { world.noise(.rustle, at: pole.tip) }
        }
        guard turn == .quiet else { return }
        phase = .report
        pole.lower()
        world.title = "What do you report?"
        world.hint = ""
        world.perform([.line("nora", "How was it for sound?".said)])
        world.choices = [
            FloorChoice("report.good", "Good for sound."), FloorChoice("report.plane", "A plane, in the middle of a line."), FloorChoice("report.mine", "My fault. I was in the picture."),
        ]
    }

    /// What was wrong with the take, as it really was.
    private var truth: String { watch.isSpoilt ? "plane" : watch.dips > 0 || watch.strayed > 0.3 ? "mine" : "good" }

    private mutating func judge(_ report: String, _ world: inout FloorWorld) {
        phase = .notes
        world.stopPerforming()
        world.comeBack()
        run.reset(&world)
        let isHonest = report == truth || report == "plane" && watch.isSpoilt || report == "mine" && watch.dips > 0
        let sheet = FloorVerdict(watch.notes(microphone: wrong, report: isHonest ? 1 : 0), by: "leo")
        if sheet.score >= best?.score ?? 0 { best = sheet }
        world.title = "What Leo thinks"
        let answer = switch (report, isHonest) {
        case ("good", true): ("frank", "Thank you, sound.")
        case ("good", false): watch.isSpoilt ? ("leo", "There was a plane over the middle of it. I heard it from here. Say it, even if nobody likes it.") : ("bruno", "Good? I had your microphone in the frame.")
        case ("plane", true): ("frank", "A plane. Of course. Then once more, quickly.")
        case ("mine", true): ("bruno", "I saw it. Thank you for saying it.")
        default: ("frank", "Was there? Nobody else heard anything.")
        }
        world.perform([.line(answer.0, answer.1.said, isHonest ? .warm : .neutral), .line("leo", sheet.remark.said, sheet.isPassed ? .warm : .determined)])
        world.happenings.append(.sheet(sheet))
        world.choices = []
        // A spoilt take is a spoilt take, however well the pole was held.
        world.choices += best?.isPassed == true ? [FloorChoice("keep", "Then we have it.", "Only the silence of the room is missing")] : run.goHome
        world.choices.append(FloorChoice("again.next", "One more, from another side.", ActingGame.name(setups[(setup + 1) % setups.count])))
        if !sheet.isPassed || watch.isSpoilt { world.choices.append(FloorChoice("again.same", "Once more, the same.")) }
    }

    private mutating func again(_ isSame: Bool, _ world: inout FloorWorld) {
        world.stopPerforming()
        world.choices = []
        if isSame {
            stayReady(&world)
            world.choices = []
            world.perform([.line("nora", "Back to one, please!".said)])
            return
        }
        // Another picture has another edge.
        let isSkipped = turnRound(&world, from: setup + 1)
        phase = .place
        still = 0
        remarked = world.time
        world.title = "Find your place"
        world.hint = "Another picture, another edge. Where do you stand now?"
        world.perform([.line("nora", "We turn round. Back to one, please!".said)])
        if isSkipped { world.perform([.line("leo", "In the wide one there is no place for a pole. They wear the small ones under their shirts. We take the one after it.".said, .warm)]) }
    }

    /// The next picture that has a place for a pole. Says whether one had to be left out.
    private mutating func turnRound(_ world: inout FloorWorld, from first: Int) -> Bool {
        for i in 0 ..< setups.count {
            setup = (first + i) % setups.count
            run.setUp(setups[setup], &world)
            if goodPlace(world, isAhead: true) != nil { return i > 0 }
        }
        setup = first % setups.count
        run.setUp(setups[setup], &world)
        return false
    }

    // MARK: The silence of the room

    private mutating func record(_ world: inout FloorWorld) {
        phase = .tone
        (tone, unrest) = (0, 0)
        world.stopPerforming()
        world.choices = []
        world.title = "Nobody moves"
        world.hint = "Stand still and hold it in the middle of the room."
        lift(&world)
        world.perform([.line("leo", "Room tone, please! Nobody moves.".said, .determined), .red(true), .work(false), .signal("tone")])
    }

    private mutating func listen(_ dt: Float, _ world: inout FloorWorld) {
        if world.signals.contains("tone") { tone = 0.001; world.isRolling = true }
        guard tone > 0 else { return }
        tone += Double(dt)
        if (world.player?.walker.speed ?? 0) > 0.1 || pole.pull > 9 { unrest += Double(dt) }
        world.gauges.append(FloorGauge("tone", "Silence", tone / Self.silence, good: 0.98 ... 1, text: say("\(tone, digits: 0) s")))
        guard tone >= Self.silence else { return }
        world.isRolling = false
        let share = max(0, 1 - unrest / 3)
        var last = best ?? FloorVerdict(parts: [], by: "leo", remark: "")
        last.parts.append(.init("Room tone", share, share > 0.95 ? "Nothing but the room".said : say("\(unrest, digits: 1) seconds of steps and cloth")))
        last.score = Int((Double(last.score) * 0.92 + share * 8).rounded())
        world.perform([.line("leo", "Thank you. That was the best silence of the day.".said, .warm), .bell(isLong: false), .red(false), .work(true)])
        final = last
        phase = .over
    }

    // MARK: Hands

    public func prompts(_ world: FloorWorld) -> [FloorPrompt] {
        let at = world.over(world.place, 1.7)
        switch phase {
        case .place where run.isFramed(world): return []
        case .ready: return [FloorPrompt("pole", pole.isUp ? "Arms down" : "Lift the pole", at: at)]
        default: return []
        }
    }

    public mutating func act(_ act: FloorAct, on prompt: FloorPrompt?, _ world: inout FloorWorld) -> Bool {
        switch act {
        case let .choose(i):
            guard world.choices.indices.contains(i) else { return true }
            let choice = SetDay.split(world.choices[i].id)
            switch choice.kind {
            case "mic": take(choice.rest, &world)
            case "roll": roll(&world)
            case "report": judge(choice.rest, &world)
            case "keep": record(&world)
            case "again": again(choice.rest == "same", &world)
            default: break
            }
            return true
        case .use where prompt?.id == "pole":
            if pole.isUp { pole.lower() } else { lift(&world) }
            return true
        // Nobody waves with a pole in their hands.
        case .gesture, .walk: return pole.isUp
        default: return false
        }
    }

    public mutating func end(_ world: inout FloorWorld) {
        (world.bound, world.burden) = (nil, 1)
        run.clear(&world)
    }
}

public extension BoomGame {
    func expert(_ world: FloorWorld) -> FloorMove {
        switch phase {
        case .microphone: return .press(Self.isInside(world.manifest) ? "mic.short" : "mic.long", world)
        case .place:
            guard run.isFramed(world), let place = world.goal.map({ SIMD2($0.place.x, $0.place.z) }) ?? goodPlace(world) else { return FloorMove() }
            return simd_distance(place, world.place) > 0.2 && world.player?.isIdle == true ? FloorMove(.walk(place)) : FloorMove()
        case .edge: return FloorMove(look: eyes(world, over: -0.4, of: seen))
        case .back: return FloorMove(look: eyes(world, over: 0.05, of: seen))
        case .ready: return .press("roll", world)
        case .take:
            let isAsked = world.asked?.id == "speed"
            return FloorMove(isAsked ? .use : nil, go: near(world), look: eyes(world, over: 0.05))
        case .report: return .press("report.\(truth)", world)
        case .notes: return .press(world.choices.contains { $0.id == "keep" } ? "keep" : world.choices.contains { $0.id == "again.same" } ? "again.same" : "again.next", world)
        case .tone, .over: return FloorMove()
        }
    }

    /// Where the eyes have to be so that the microphone is over whoever speaks next, this much over the edge of the picture.
    private func eyes(_ world: FloorWorld, over edge: Float, of person: String? = nil) -> SIMD2<Float>? {
        guard let face = world.people[person ?? run.speaker(world)] else { return nil }
        let at = face.mouth + face.facing * 0.22, gap = SIMD2(at.x, at.z) - world.place
        let up: Float = Booming.height(over: at, world.camera) + edge
        return SIMD2(atan2(-gap.x, -gap.y), (up - 0.55) / 1.3 - 0.14)
    }

    /// Goes along when somebody walks away from under the pole, and out of the picture when it comes nearer. It was at the
    /// rehearsal, so it knows every picture that this shot will be.
    private func near(_ world: FloorWorld) -> SIMD2<Float>? {
        let frame = FilmFrame(world.camera), all = world.frames(isWholeShot: true)
        if world.sees(world.place, frame, margin: 0.06), let place = world.wayOut(from: world.place, all) ?? world.wayOut(from: world.place, [frame]) { return world.stepping(to: place) }
        guard let face = world.people[run.speaker(world)] else { return nil }
        let at = face.mouth + face.facing * 0.22, gap = SIMD2(at.x, at.z) - world.place, far = simd_length(gap)
        guard far > PoleHands.longest - 0.15 else { return outOfTheLight(world, face, all) }
        let step = gap / far, next = world.place + step * 0.4
        return all.contains { world.sees(next, $0, margin: 0.06) } ? nil : step * 0.7
    }

    /// A step round when the pole hangs in front of the key: the nearest place from which its shadow falls beside the face.
    private func outOfTheLight(_ world: FloorWorld, _ face: Landmarks, _ frames: [FilmFrame]) -> SIMD2<Float>? {
        guard let boom = world.boom, BoomScience.shadow(on: face, tip: boom.tip, end: boom.end ?? boom.tip, lamps: world.lamps) > 0.3 else { return nil }
        let mouth = SIMD2(face.mouth.x, face.mouth.z)
        var best: (place: SIMD2<Float>, far: Float)?
        for far in [Float(0.5), 0.9, 1.3, 1.8] where best == nil {
            for turn in 0 ..< 12 {
                let angle = Float(turn) / 12 * 2 * .pi, place = world.place + SIMD2(sin(angle), cos(angle)) * far, reach = simd_distance(place, mouth)
                guard reach < PoleHands.longest - 0.3, reach > 1.2, world.isClear(place, radius: 0.3), !frames.contains(where: { world.sees(place, $0, margin: 0.06) }), BoomScience.shadow(on: face, tip: boom.tip, end: world.over(place, 1.94), lamps: world.lamps) < 0.05, world.walk(to: place, from: world.place)?.count == 1 else { continue }
                if reach < best?.far ?? .infinity { best = (place, reach) }
            }
        }
        return best.flatMap { FloorMove.step(to: $0.place, world) }
    }
}
