import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// Bruno's camera on the shoulder of the player: the lens that Frank's wish needs, the place for it, and a whole take in
/// which two people speak and walk. The view leads the lens, and the feet carry it.
public struct FrameGame: FloorGame {
    enum Phase: Equatable { case lens, pick, frame, ready, take, notes, over }

    public let task = FloorTask.named("set.frame")!
    let cast: String
    public private(set) var run: SceneRun
    private(set) var phase = Phase.lens
    public private(set) var verdict: FloorVerdict?
    /// The best take so far, as it was seen from the shoulder of the player.
    public private(set) var footage: FloorPrint?
    private var best: FloorVerdict?
    private var final: FloorVerdict?
    private var reel = Negative()
    private var print: FloorPrint?
    private var wish: FrameWish?
    private var lens = 50.0
    /// When Bruno next looks where he stands.
    private var helped = 0.0
    private var spin = SIMD2<Float>.zero
    private var watch = FrameWatch()
    private var setup = 0
    private var asked = 0
    /// When Frank last looked at it.
    private var shown = 0.0
    /// From where this lens gives Frank his picture.
    private var tip: CameraState?
    private var breath: Float = 0
    /// Where Frank liked the picture. A piece of tape shows it.
    private var spot: SIMD2<Float>?

    static let lenses: [(length: Double, note: String)] = [
        (24, "The whole room, and faces that bend when you come near"), (35, "As we see when we look round"), (50, "As we see when we look at somebody"), (85, "One face, and the rest dissolves"),
    ]

    init(_ film: SceneWork, story: Story, cast: String) { (run, self.cast) = (SceneRun(film, story: story, player: .camera), cast) }

    private var setups: [AutoCrew.Angle] { SceneRun.setups(run.talker, isAlone: run.script.marks.count < 2) }
    private var angle: AutoCrew.Angle { setups[setup % setups.count] }
    public var play: ScenePlay? { run.play }
    public var isBusy: Bool { phase != .lens && phase != .notes }
    public var ownsFinder: Bool { isCarrying }
    private var isCarrying: Bool { [.frame, .ready, .take].contains(phase) }

    // MARK: What Frank wants

    private func name(_ part: String) -> String { run.story.character(part).said }

    /// The picture that Frank has in his head, in his words.
    private var wanted: String {
        let part = angle.favours ?? "a", other = part == "a" ? "b" : "a"
        if angle == .overA || angle == .overB, wish?.hasShoulder == false { return say("On \(name(part)), as \(name(other)) sees it. I want to stand in those shoes.") }
        return switch angle {
        case .overA, .overB: say("Over the shoulder of \(name(other)), on \(name(part)). I want to feel who stands in the way.")
        case .closeA, .closeB: say("Close on \(name(part)). Only the face. The room is not important now.")
        default: run.script.marks.count > 1 ? "Both of them, and the room. I want to see how far apart they are.".said : "All of the room, with one person in it. I want to see how alone that is.".said
        }
    }

    /// How well a lens suits a picture. More than one is right now and then.
    static func glass(_ length: Double, for angle: AutoCrew.Angle) -> Double {
        switch angle {
        case .master, .insert: length < 40 ? 1 : length < 60 ? 0.5 : 0
        case .overA, .overB: length == 50 ? 1 : length == 24 ? 0.2 : 0.75
        case .closeA, .closeB: length > 80 ? 1 : length > 45 ? 0.7 : 0.1
        }
    }

    public mutating func begin(_ world: inout FloorWorld) {
        run.bringOnEverybody(but: cast, &world)
        run.lightScene(&world, after: 3)
        world.perform([.line("bruno", "She is yours. Eighteen kilos with the batteries. First listen to what Frank wants.".said, .warm)])
        ask(&world)
    }

    private mutating func ask(_ world: inout FloorWorld) {
        phase = .lens
        run.setUp(angle, &world)
        wish = ideal(world, lens: nil).map { FrameWish(angle, $0, run.opening, side: run.tracking?.side) }
        world.title = "What Frank wants"
        world.hint = wanted
        world.floor.command("frank", [.look(.actor(FloorWorld.player))])
        world.perform([.line("frank", wanted, .determined), .line("bruno", "Which lens?".said)])
        world.choices = Self.lenses.map { FloorChoice("lens.\(Int($0.length))", say("\($0.length, digits: 0) mm"), $0.note) }
    }

    private mutating func put(_ length: Double, _ world: inout FloorWorld) {
        lens = length
        world.stopPerforming()
        world.choices = []
        world.noise(.lift, at: world.camera.position)
        let good = Self.glass(length, for: angle)
        let why = if good > 0.9 { "Yes. That is the one I would take." } else if length < 40 { "With that one you have to stand in their face. Well. Try it." } else { "For that you have to go through the wall. Well. Try it." }
        world.perform([.line("bruno", why.said, good > 0.9 ? .warm : .amused)])
        world.camera.focalLength = length
        tip = place(world)
        if isCarrying { return }
        phase = .pick
        world.title = "Take the camera"
        world.hint = ""
    }

    /// The picture that Bruno would make of it with this lens, or with his own.
    private func ideal(_ world: FloorWorld, lens: Double?) -> CameraState? {
        guard var probe = run.tracking, !run.opening.isEmpty else { return nil }
        probe.glass = lens
        return probe.picture(of: run.opening, world: world, stock: run.film.state.camera)
    }

    /// A place where this lens has nothing wrong in its picture. Whoever has done it for years sees it at once, and whoever
    /// looks for it in vain is shown. Nobody stands on their mark to the centimetre, neither the actors nor the camera, so it
    /// is best to have a hand's breadth to spare on every side.
    private func place(_ world: FloorWorld) -> CameraState? { place(world, spare: 0.1) ?? place(world, spare: 0) }

    private func place(_ world: FloorWorld, spare: Float) -> CameraState? {
        guard let wish, let first = ideal(world, lens: nil) else { return nil }
        // Once everybody is there, it counts where they really stand.
        let isSet = run.isSet(world), people = isSet ? self.people(world) : run.opening, faces = wish.faces(people)
        guard !faces.isEmpty else { return nil }
        let middle: SIMD3<Float> = faces.map(\.eyes).reduce(.zero, +) / Float(faces.count), eyes = faces.count > 1 ? SIMD2(0.5, wish.eyes.y) : wish.eyes
        func works(_ camera: CameraState) -> Bool {
            guard wish.fault(people, camera) == nil else { return false }
            guard spare > 0 else { return true }
            let steps: [SIMD3<Float>] = [SIMD3(spare, 0, 0), SIMD3(-spare, 0, 0), SIMD3(0, 0, spare), SIMD3(0, 0, -spare)]
            return steps.allSatisfy { step in
                var beside = camera
                beside.position += step
                Operator.compose(&beside, on: middle, at: eyes)
                return wish.fault(people, beside) == nil
            }
        }
        if var same = ideal(world, lens: lens) {
            same.support = .handheld
            if works(same) { return same }
        }
        // The same size of a face with another lens is another distance.
        let share = Float(lens / first.focalLength), off = SIMD2(first.position.x - middle.x, first.position.z - middle.z) * share
        var best: (camera: CameraState, cost: Float)?
        for scale in [Float(1), 0.88, 1.14, 0.76, 1.3, 0.66, 1.5] {
            for turn in [Float(0), 0.16, -0.16, 0.34, -0.34, 0.55, -0.55, 0.8, -0.8] {
                let c = cos(turn), n = sin(turn), way = SIMD2(off.x * c - off.y * n, off.x * n + off.y * c) * scale, cost: Float = abs(turn) + abs(log(scale)) * 1.2
                guard simd_length(way) > 0.6, cost < best?.cost ?? .infinity else { continue }
                var camera = first
                let ground = world.floor.ground.height(at: SIMD2(middle.x + way.x, middle.z + way.y))
                (camera.support, camera.focalLength, camera.position) = (.handheld, lens, SIMD3(middle.x + way.x, ground + 1.54, middle.z + way.y))
                Operator.compose(&camera, on: middle, at: eyes)
                let feet = CameraMount(camera).post(over: ground).place
                guard world.isOpen(feet), works(camera), world.reaches(feet) else { continue }
                best = (camera, cost)
            }
        }
        return best?.camera
    }

    // MARK: The camera on the shoulder

    private mutating func shoulder(_ world: inout FloorWorld) {
        phase = .frame
        asked = 0
        world.goal = nil
        world.noise(.lift, at: world.camera.position)
        world.camera.support = .handheld
        world.isInFinder = true
        spin = .zero
        world.happenings.append(.look(yaw: world.camera.yaw, pitch: 0))
        world.title = "Find the picture"
        world.hint = wanted
    }

    /// The camera follows the eyes as heavy things do: a little later, and a little too far.
    private mutating func carry(_ dt: Float, _ world: inout FloorWorld) {
        breath += dt
        let gap = SIMD2(Walker.difference(world.camera.yaw, world.yaw), world.pitch - world.camera.pitch)
        let force: SIMD2<Float> = gap * 46 - spin * 12.2
        spin += force * dt
        let calm: Float = 0.0011, sway = SIMD2(sin(breath * 1.7) + sin(breath * 3.9) * 0.4, sin(breath * 2.3 + 1)) * calm
        world.camera.yaw += (spin.x + sway.x) * dt
        world.camera.pitch = min(0.6, max(-0.8, world.camera.pitch + (spin.y + sway.y) * dt))
        world.camera.support = .handheld
        (world.camera.exposure, world.camera.whiteBalance, world.camera.aspect, world.camera.tint) = (run.film.state.camera.exposure, run.film.state.camera.whiteBalance, run.film.state.camera.aspect, run.film.state.camera.tint)
        world.bound = CameraMount(world.camera).post(over: 0).facing
        world.burden = 0.55
        if phase == .frame { world.giveWay(at: world.place) }
        let ground = world.floor.ground.height(at: world.place)
        world.rest(camera: FloorWorld.player, dt, height: ground + 1.54)
        world.grip(FloorWorld.player)
        // Mina keeps it sharp today.
        let people = people(world), part = FrameWish.part(angle, people)
        if let face = people[part] {
            let far = Operator.focusDistance(world.camera, to: face.eyes), share = Double(1 - exp(-dt * 6))
            world.camera.focusDistance += (far - world.camera.focusDistance) * share
        }
    }

    /// Bruno helps today, so he stays behind the camera wherever it goes.
    private mutating func assist(_ world: inout FloorWorld) {
        guard world.time >= helped, let helper = world.floor["bruno"] else { return }
        helped = world.time + 0.8
        let yaw = world.camera.yaw, back = SIMD2(sin(yaw), cos(yaw)), side = SIMD2(cos(yaw), -sin(yaw)), gap = helper.place - world.place, frame = FilmFrame(world.camera)
        guard world.sees(helper.place, frame, margin: 0.12) || simd_length(gap) > 3.2 || simd_dot(gap, back) < 0.2 else { return }
        let steps: [SIMD2<Float>] = [SIMD2(1.4, 0.7), SIMD2(1.4, -0.7), SIMD2(2, 0.2), SIMD2(0.9, 1.1), SIMD2(0.9, -1.1), SIMD2(1.1, 0), SIMD2(2.6, 0.5), SIMD2(2.6, -0.5)]
        let places = steps.map { world.place + back * $0.x + side * $0.y }.filter { world.isClear($0) && !world.sees($0, frame, margin: 0.05) && world.reaches($0, from: helper.place) }
        guard let place = places.min(by: { simd_distance($0, helper.place) < simd_distance($1, helper.place) }) ?? world.wayOut(from: helper.place, [frame]) else { return }
        world.floor.command("bruno", [.go(place, pace: 0.95), .face(yaw + .pi), .look(.actor(FloorWorld.player))])
    }

    private func people(_ world: FloorWorld) -> People {
        var out: People = [:]
        for (part, id) in run.parts { out[part] = world.people[id] }
        return out
    }

    // MARK: One moment

    public mutating func step(_ dt: Float, _ world: inout FloorWorld) {
        run.step(dt, &world, isWaiting: run.moment == .ready)
        if isCarrying { carry(dt, &world); if !world.isRolling { assist(&world) } } else { (world.bound, world.burden) = (nil, 1) }
        switch phase {
        case .lens, .notes, .frame: break
        case .pick:
            let post = CameraMount(world.camera).post(over: world.floor.ground.height(at: world.place)).place
            world.goal = FloorGoal(world.over(post), radius: 0.4, "The camera")
        case .ready:
            let isPlaced = run.isSet(world)
            if isPlaced, world.choices.isEmpty, !world.isPerforming { world.choices = readyChoices }
            if !isPlaced, run.number > 0 { world.choices = [] }
        case .take: go(dt, &world)
        case .over: if !world.isPerforming { verdict = final }
        }
    }

    /// Frank looks at the monitor and says what he sees.
    private mutating func show(_ world: inout FloorWorld) {
        guard let wish else { return }
        asked += 1
        shown = world.time
        let people = people(world), found = wish.fault(people, world.camera)
        // The day is short: after a while every picture with the face in it is good enough.
        let isGoodEnough = asked >= 5 && found.map { ![.lost, .away, .covered].contains($0) } == true
        guard let fault = found, !isGoodEnough else {
            phase = .ready
            spot = world.place
            world.goal = nil
            world.tape.removeAll { $0.id == "camera" }
            world.tape.append(TapeMark("camera", at: world.place, facing: world.camera.yaw + .pi, colour: "yellow", shape: .cross))
            world.title = "That is the picture"
            world.hint = "The yellow cross is where you stand."
            world.perform([.line("frank", (isGoodEnough ? "The light does not wait for us. We shoot it like that." : "That is it. Do not move. Well, move, when they move.").said, .warm)])
            world.choices = []
            return
        }
        let part = FrameWish.part(angle, people), other = part == "a" ? "b" : "a"
        let words = switch fault {
        case .lost: say("Where is \(name(part))? I see a wall.")
        case .covered: say("\(name(other)) stands in front of the face. A step to the side.")
        case .line: "You are on the other side of the line. In the cut they would both look the same way.".said
        case .shoulder: say("I want the shoulder of \(name(other)) in it. Go behind it.")
        case .small: "Too far away. Come nearer, with your feet.".said
        case .big: "Too near. Give them air.".said
        case .high: "Too much sky over the head. Down a little.".said
        case .low: "You cut the head off. Up a little.".said
        case .nose: "Leave room in front of the eyes. They look somewhere.".said
        case .away: "I see a neck. I want the face.".said
        }
        world.perform([.line("frank", words, .neutral)])
        // It was looked for before the actors came. Now they are here, and they stand a little beside their marks.
        if run.isSet(world) { tip = place(world) ?? tip }
        // Nobody has to look for it for ever: first there is a cross on the floor, and then a hand on the shoulder.
        guard asked == 3 || asked >= 6, let tip else { return }
        let feet = CameraMount(tip).post(over: world.floor.ground.height(at: world.place)).place
        world.goal = FloorGoal(world.over(feet), radius: 0.3, "From here")
        if asked == 3 {
            world.perform([.line("bruno", "Try it from there. I have marked it for you.".said, .warm)])
        } else {
            world.perform([.line("bruno", "Come, I take you there. And now look.".said, .warm)])
            world.floor.command(FloorWorld.player, [.go(feet, pace: 0.6)])
            world.happenings.append(.look(yaw: tip.yaw, pitch: tip.pitch))
        }
    }

    private var readyChoices: [FloorChoice] { [FloorChoice("roll", "Camera is ready.", "When you say so, Nora calls the roll"), FloorChoice("glass", "Another lens, please.")] }

    // MARK: A take

    private mutating func roll(_ world: inout FloorWorld) {
        phase = .take
        watch = FrameWatch()
        (reel, print) = (Negative(), nil)
        world.choices = []
        world.title = "Quiet on set"
        world.hint = "Hold it. And when they walk, walk with them."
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
        if run.moment == .playing, let wish { watch.look(world, people(world), wish) }
        guard turn == .quiet else { return }
        judge(&world)
    }

    private mutating func judge(_ world: inout FloorWorld) {
        phase = .notes
        world.comeBack()
        run.reset(&world)
        world.isInFinder = false
        world.camera.support = .handheld
        let sheet = FloorVerdict(watch.notes(glass: Self.glass(lens, for: angle)), by: "bruno")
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
        if isSame {
            phase = .ready
            world.isInFinder = true
            world.happenings.append(.look(yaw: world.camera.yaw, pitch: world.camera.pitch))
            world.title = "Back to your cross"
            world.perform([.line("nora", "Back to one, please!".said)])
            return
        }
        setup = (setup + 1) % setups.count
        // It goes back on its legs, and everybody hears what comes next.
        world.camera.support = .sticks
        ask(&world)
    }

    // MARK: Hands

    public func prompts(_ world: FloorWorld) -> [FloorPrompt] {
        switch phase {
        case .pick: world.distance(to: world.camera.position) < 1.3 ? [FloorPrompt("camera", "Take the camera", at: world.camera.position)] : []
        case .frame: world.isPerforming ? [] : [FloorPrompt("show", "Frank, how is this?", at: world.over(world.place, 1.5))]
        default: []
        }
    }

    public mutating func act(_ act: FloorAct, on prompt: FloorPrompt?, _ world: inout FloorWorld) -> Bool {
        switch act {
        case let .choose(i):
            guard world.choices.indices.contains(i) else { return true }
            let choice = SetDay.split(world.choices[i].id)
            switch choice.kind {
            case "lens": put(Double(choice.rest) ?? 50, &world)
                if phase == .ready { phase = .frame; world.title = "Find the picture" }
            case "glass":
                world.choices = Self.lenses.map { FloorChoice("lens.\(Int($0.length))", say("\($0.length, digits: 0) mm"), $0.note) }
            case "roll": roll(&world)
            case "keep":
                phase = .over
                final = best
                world.choices = []
                world.stopPerforming()
                world.perform([.line("frank", (final?.isPassed == true ? "We have it. Thank you. Bruno, you can go on holiday." : "She was heavy today. Sleep, and tomorrow we do it again.").said, .amused)])
            case "again": again(choice.rest == "same", &world)
            case "watch": world.happenings.append(.screening)
            default: break
            }
            return true
        case .use where prompt?.id == "camera": shoulder(&world); return true
        case .use where prompt?.id == "show": show(&world); return true
        case .gesture, .walk, .finder, .leave: return isCarrying
        default: return false
        }
    }

    public mutating func end(_ world: inout FloorWorld) {
        (world.bound, world.burden) = (nil, 1)
        run.clear(&world)
    }
}

public extension FrameGame {
    func expert(_ world: FloorWorld) -> FloorMove {
        switch phase {
        case .lens:
            let good = Self.lenses.map(\.length).max { Self.glass($0, for: angle) < Self.glass($1, for: angle) } ?? 50
            return .press("lens.\(Int(good))", world)
        case .pick:
            if world.distance(to: world.camera.position) < 1.1 { return FloorMove(.use, on: "camera") }
            guard let goal = world.goal, world.player?.isIdle == true else { return FloorMove() }
            return FloorMove(.walk(SIMD2(goal.place.x, goal.place.z)))
        case .frame:
            guard let ideal = tip ?? ideal(world, lens: lens) else { return FloorMove() }
            var carried = ideal
            carried.support = .handheld
            let post = CameraMount(carried).post(over: world.floor.ground.height(at: world.place)).place
            // Nobody makes room for a picture that only exists in a head, so the feet begin.
            let way = FloorMove.step(to: world.floor.nextCorner(FloorWorld.player, to: post) ?? post, world, within: 0.1)
            let isThere = simd_distance(post, world.place) < 0.12, look = eyes(world, people(world))
            let isSteady = abs(Walker.difference(world.camera.yaw, look?.x ?? 0)) < 0.02 && !world.isPerforming
            // Whoever sees nothing wrong shows it. And whoever finds nothing better shows it too, after a while.
            let isFine = asked == 0 || world.time > shown + 8 || wish?.fault(people(world), world.camera) == nil
            return FloorMove(isThere && isSteady && isFine ? .use : nil, go: isThere ? nil : way, look: look)
        case .ready: return FloorMove(world.choices.firstIndex { $0.id == "roll" }.map { .choose($0) }, look: eyes(world, people(world)))
        case .take: return FloorMove(world.asked?.id == "rolling" ? .use : nil, go: follow(world), look: eyes(world, people(world)))
        case .notes: return .press(world.choices.contains { $0.id == "keep" } ? "keep" : "again.same", world)
        case .over: return FloorMove()
        }
    }

    /// Where to look so that the face is where Frank wants it, a little ahead of whoever walks.
    private func eyes(_ world: FloorWorld, _ people: People) -> SIMD2<Float>? {
        guard let wish, !people.isEmpty else { return nil }
        var camera = world.camera
        let faces = wish.faces(people), middle = faces.map(\.eyes).reduce(.zero, +) / Float(max(1, faces.count))
        Operator.compose(&camera, on: middle, at: wish.angle.favours == nil ? SIMD2(0.5, wish.eyes.y) : wish.eyes)
        return SIMD2(camera.yaw, camera.pitch)
    }

    /// Keeps the distance when somebody comes near or goes away.
    private func follow(_ world: FloorWorld) -> SIMD2<Float>? {
        guard let wish, let face = people(world)[FrameWish.part(angle, people(world))], let seen = face.framed(by: world.camera) else { return nil }
        let share = seen.headHeight / max(wish.size, 1e-3), way = SIMD2(face.eyes.x - world.place.x, face.eyes.z - world.place.y), far = simd_length(way)
        guard far > 0.1 else { return nil }
        if share < 0.62 { return way / far * 0.8 }
        return share > 1.8 ? -way / far * 0.7 : nil
    }
}
