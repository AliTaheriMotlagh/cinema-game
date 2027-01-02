import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// Viktor's key light in the hands of the player: the side that it comes from, the lamp that can do it, the way there past a
/// picture that must not see it, and the last third of a stop.
public struct LampGame: FloorGame {
    enum Phase: Equatable { case way, lamp, fetch, carry, aim, take, fallen, notes, over }
    /// What the wheel turns while the hands are on the lamp.
    public enum Tool: String, CaseIterable, Sendable { case high, dim, beam }

    public let task = FloorTask.named("set.lamp")!
    let cast: String
    public private(set) var run: SceneRun
    private(set) var phase = Phase.way
    public private(set) var verdict: FloorVerdict?
    public private(set) var footage: FloorPrint?
    private var best: FloorVerdict?
    private var final: FloorVerdict?
    private var latest: FloorPrint?
    private let wishes: [LampWish]
    /// By day a soft lamp gets lost, and a strong one behind a silk does its work.
    private let isBright: Bool
    private var turn = 0
    /// Answers that Viktor had to correct.
    private var slips = 0
    /// Ways and lamps that he has talked about already.
    private var struck: Set<String> = []
    private var tool = Tool.high
    private var hasBag = false
    /// Where the lamp could stand so that nothing is wrong with it.
    private var tip: (place: SIMD2<Float>, height: Float, post: SIMD2<Float>)?
    private var isShown = false
    private var refused = 0
    private var since = 0.0
    private var helped = 0.0
    /// When a lamp without a sandbag falls, and how far it has come.
    private var falls: Double?
    private var fell: (from: SIMD3<Float>, way: SIMD2<Float>, flat: Float, at: Double)?
    /// The view has been turned to the face once, because the feet are where they belong.
    private var hasLooked = false
    /// The lamp as it was when the player let go of it.
    private var left: FilmLight?
    private var sheet: [SheetNote] = []

    /// The lamp while it is carried or stands beside Viktor, and when it burns.
    static let inHand = "hand.key", standing = "key.player"
    /// How high a lamp is while somebody carries it.
    static let low: Float = 1.35
    /// Beside the body and a little ahead of it, so that whoever carries it can see where they go.
    private static let beside: Float = 0.62, before: Float = 0.25
    /// Nearer than this it burns the skin.
    private static let nearest: Float = 0.95

    init(_ film: SceneWork, story: Story, cast: String, isSunny: Bool) {
        (run, self.cast) = (SceneRun(film, story: story), cast)
        wishes = LampWish.all(for: film.script, isSunny: isSunny)
        let soft = LampWish(kind: .open).lamp("softbox", at: .zero, kelvin: 4000), settings = film.state.camera.exposure
        isBright = Self.stops(soft, from: 2.4, settings) < -0.4
    }

    /// Stops over or under the stop of the camera that a lamp gives at its brightest, straight ahead.
    private static func stops(_ lamp: FilmLight, from far: Double, _ settings: ExposureSettings) -> Double {
        var full = lamp
        (full.isOn, full.dimmer) = (true, 1)
        let stop = Exposure.meteredStop(lux: full.illuminance(at: far), settings: settings)
        return 2 * log2(max(stop, 0.01) / max(settings.tStop, 0.1))
    }

    private func strongest(from far: Double, _ world: FloorWorld) -> Double {
        Self.stops(wish.lamp(lamps[0], at: .zero, kelvin: 4000), from: far, world.camera.exposure) - wish.over
    }

    /// The lamps on offer, the right one first.
    private var lamps: [String] { wish.lamps(isBright: isBright) }

    private var wish: LampWish { wishes[turn % wishes.count] }
    /// Whose light it is: whoever has the most to say, or the other one, where there is no room for a lamp round the first.
    private var talker: String { isForOther ? run.script.marks.keys.sorted().first { $0 != run.talker } ?? run.talker : run.talker }
    private var isForOther = false
    private var isOver = false
    private var angle: AutoCrew.Angle { isOver ? (talker == "a" ? .overA : .overB) : talker == "a" ? .closeA : .closeB }
    private var name: String { run.story.character(talker).said }
    public var play: ScenePlay? { run.play }
    public var isBusy: Bool { ![.way, .lamp, .notes].contains(phase) }
    private var isHolding: Bool { phase == .carry || phase == .aim }

    // MARK: What it is for

    public mutating func begin(_ world: inout FloorWorld) {
        run.gather(world)
        run.bringOnEverybody(but: cast, &world)
        run.setUp(angle, &world)
        // In a yard with a pool in the middle there is not room everywhere. Then the camera looks at the other one, and
        // where that does not help either, it goes back behind a shoulder.
        for (other, over) in [(true, false), (false, true), (true, true), (false, false)] where !hasRoom(world) {
            (isForOther, isOver) = (other, over)
            run.setUp(angle, &world)
        }
        run.lightScene(&world, after: 3, but: spoiled)
        world.perform([.line("viktor", "Good, two hands. First we listen what it is for.".said, .warm)])
        ask(&world)
    }

    /// Lamps of the company that would spoil this light.
    private var spoiled: Set<String> { Set(run.film.state.lights.map(\.id).filter { wish.spoils($0, talker: talker) }) }

    private mutating func ask(_ world: inout FloorWorld) {
        phase = .way
        // Nobody asks for a light that has no place in this room.
        turn = (turn ..< turn + wishes.count).first { hasRoom(world, for: $0) } ?? turn
        (slips, struck, hasBag, tip, isShown, refused) = (0, [], false, nil, false, 0)
        world.lamps.removeAll { [Self.inHand, Self.standing].contains($0.id) }
        world.title = "What the light is for"
        world.hint = wish.words(name)
        world.floor.command("frank", [.look(.actor(FloorWorld.player))])
        world.perform([.line("frank", wish.words(name), .determined), .line("viktor", "Where does it come from?".said)])
        offerWays(&world)
    }

    /// The other lamps of the scene come on a moment later, and every one of them stands somewhere. Between them there has to be a place as well.
    private func hasRoom(_ world: FloorWorld) -> Bool { wishes.indices.contains { hasRoom(world, for: $0) } }
    private func hasRoom(_ world: FloorWorld, for turn: Int) -> Bool {
        var other = self, lit = world
        other.turn = turn
        let dark = other.spoiled.union(world.lamps.map(\.id))
        lit.lamps += run.film.state.lights.filter { !dark.contains($0.id) }
        return other.spot(lit) != nil
    }

    private static let ways: [(way: LampWish.Way, title: String)] = [(.front, "From the front, a little to the side"), (.side, "From the side"), (.back, "From behind"), (.below, "From below")]

    private mutating func offerWays(_ world: inout FloorWorld) {
        world.choices = Self.ways.filter { !struck.contains("way.\($0.way.rawValue)") }.map { FloorChoice("way.\($0.way.rawValue)", $0.title) }
    }

    private mutating func offerLamps(_ world: inout FloorWorld) {
        // The right one does not always stand at the top.
        let all = lamps, order = [1, 0, 2].map { all[($0 + turn) % all.count] }
        world.choices = order.filter { !struck.contains("lamp.\($0)") }.map { FloorChoice("lamp.\($0)", Fixture.named($0).name, Fixture.named($0).note) }
    }

    private mutating func answer(way: LampWish.Way, _ world: inout FloorWorld) {
        world.stopPerforming()
        guard way == wish.way else {
            slips += 1
            struck.insert("way.\(way.rawValue)")
            world.perform([.line("viktor", wish.objection(to: way).said, .amused)])
            offerWays(&world)
            return
        }
        phase = .lamp
        world.title = "Which lamp?"
        world.perform([.line("viktor", "Yes. And with which one?".said, .warm)])
        offerLamps(&world)
    }

    private mutating func answer(lamp: String, _ world: inout FloorWorld) {
        world.stopPerforming()
        guard lamp == lamps[0] else {
            slips += 1
            struck.insert("lamp.\(lamp)")
            world.perform([.line("viktor", wish.objection(to: lamp).said, .amused)])
            offerLamps(&world)
            return
        }
        world.choices = []
        phase = .fetch
        let place = beside(world), usual = run.film.state.lights.first { $0.id == "auto.key.\(talker)" }?.kelvin ?? 3400
        world.lamps.append(wish.lamp(lamp, at: world.over(place, Self.low), kelvin: lamp == "daylight4k" ? 5600 : usual))
        world.title = "Fetch the lamp"
        world.hint = ""
        world.goal = FloorGoal(world.over(place), radius: 0.7, "The lamp")
        world.perform((wish.kind == .open && isBright ? [.line("viktor", "Strong, and with a silk in front of it. Then it is kind as well.".said, .warm)] : [])
            + [.line("viktor", "That is the one. It is off and cold, so you can take it. Hands on the stand, and mind the cable.".said, .warm)])
    }

    /// Where Viktor has the lamp ready.
    private func beside(_ world: FloorWorld) -> SIMD2<Float> {
        guard let there = world.floor["viktor"] else { return world.place }
        var best: (place: SIMD2<Float>, cost: Float)?
        for ring in [Float(0.9), 1.2, 1.6] {
            for step in 0 ..< 16 {
                let angle = there.walker.facing + Float(step) / 16 * 2 * .pi, place = there.place + SIMD2(sin(angle), cos(angle)) * ring
                guard world.isClear(place, radius: 0.34), world.floor.ground.isLevel(place), world.reaches(place) else { continue }
                let cost: Float = simd_distance(place, world.place) * 0.4 + ring
                if cost < best?.cost ?? .infinity { best = (place, cost) }
            }
        }
        return best?.place ?? DirectGame.front(of: "viktor", world) ?? there.place
    }

    // MARK: The lamp in the hands

    private func face(_ world: FloorWorld) -> Landmarks? { run.opening[talker] ?? run.parts[talker].flatMap { world.people[$0] } }
    private func lamp(_ world: FloorWorld) -> FilmLight? { world.lamps.first { $0.id == Self.inHand || $0.id == Self.standing } }
    private func seen(_ world: FloorWorld) -> LampPlace? {
        guard let lamp = self.lamp(world), let face = self.face(world) else { return nil }
        return LampPlace(lamp.position, face: face, camera: lens(world))
    }

    private mutating func change(_ world: inout FloorWorld, _ change: (inout FilmLight) -> Void) {
        guard let i = world.lamps.firstIndex(where: { $0.id == Self.inHand || $0.id == Self.standing }) else { return }
        change(&world.lamps[i])
    }

    private mutating func pickUp(_ world: inout FloorWorld) {
        let isNew = phase == .fetch
        phase = .carry
        (since, hasBag) = (world.time, false)
        // Nobody walks about with a lamp that burns.
        change(&world) { ($0.id, $0.isOn) = (Self.inHand, false) }
        world.things.removeAll { $0.id == "lamp.bag" }
        world.noise(isNew ? .lift : .breaker, at: world.over(world.place, 1))
        (world.goal, world.wheel, world.gauges, world.choices) = (nil, nil, [], [])
        world.isFeedWanted = true
        world.title = "Find the place for it"
        world.hint = wish.words(name)
        if tip == nil { tip = self.spot(world) }
        if isNew { world.perform([.line("viktor", "Now round the face with it, until the needle is in the green. And stay out of the picture.".said)]) }
    }

    /// The column of the stand in both hands, and the lamp beside the body.
    private mutating func carry(_ dt: Float, _ world: inout FloorWorld) {
        guard let me = world.player else { return }
        world.bound = world.yaw + .pi
        world.burden = 0.62
        world.giveWay(at: world.place)
        let ahead = me.walker.ahead, left = SIMD2(ahead.y, -ahead.x), place = me.place + left * Self.beside + ahead * Self.before
        let height: Float = Self.low + 0.012 * sin(Float(world.time) * 9) * min(1, me.walker.speed)
        let target = face(world)?.eyes, spot = world.over(place, height), look = SIMD3(-sin(world.yaw), 0, -cos(world.yaw))
        change(&world) {
            $0.position = spot
            $0.aim(at: target.map { SIMD3($0.x, spot.y, $0.z) } ?? spot + look)
        }
        hold(&world)
        guard let seen = self.seen(world) else { return }
        world.gauges = [FloorGauge("round", "Round the face, from the nose", seen.round / 180, good: wish.round.lowerBound / 180 ... wish.round.upperBound / 180, text: numeral(seen.round, digits: 0, unit: "°"))]
        // Nobody has to look for it for ever.
        if tip == nil, world.time - since > 6, Int(world.time * 60).isMultiple(of: 60) { tip = self.spot(world) }
        if !isShown, let tip, world.time - since > 24 || refused >= 2 {
            isShown = true
            world.tape.append(TapeMark("lamp", at: tip.place, facing: 0, colour: "yellow", shape: .cross))
            world.goal = FloorGoal(world.over(tip.post), radius: 0.2, "About here")
            hasLooked = false
            world.perform([.line("viktor", "About there. I have put a cross on the floor.".said, .warm)])
        }
        // Whoever has come to the arrow gets their head turned to the face. After that it is their own again.
        if isShown, !hasLooked, let tip, let target, simd_distance(tip.post, world.place) < 0.22 {
            turnHead(&world, to: target, share: 1 - exp(-dt * 7))
            let wanted = Self.yaw(from: world.place, to: target)
            hasLooked = abs(Walker.difference(world.yaw, wanted)) < 0.04
        }
    }

    private func hold(_ world: inout FloorWorld) {
        guard let lamp = self.lamp(world), let me = world.player else { return }
        // Seen from the feet: how far to the left, how high, how far ahead.
        let gap = SIMD2(lamp.position.x - me.place.x, lamp.position.z - me.place.y), ahead = me.walker.ahead, left = SIMD2(ahead.y, -ahead.x), up = SIMD3<Float>(0, 1, 0)
        let side = simd_dot(gap, left), front = simd_dot(gap, ahead)
        world.floor.now(FloorWorld.player, [.grasp(.left, SIMD3(side - 0.03, 1.12, front), along: up), .grasp(.right, SIMD3(side - 0.05, 0.9, front), along: up)])
    }

    /// Why a lamp cannot stand there. Nil when it can.
    private func objection(_ place: SIMD2<Float>, post: SIMD2<Float>, height: Float?, _ world: FloorWorld) -> (who: String, words: String)? {
        guard let face = self.face(world) else { return nil }
        if simd_distance(place, SIMD2(face.eyes.x, face.eyes.z)) < Self.nearest { return ("viktor", "Not so near. The skin burns, and nobody looks into that.") }
        if !world.isOpen(place, radius: 0.2) || !world.floor.ground.isLevel(place) { return ("viktor", "There it does not stand. It needs room for three legs.") }
        return complaint(place, post: post, height: height, world)
    }

    /// The pictures that Bruno is going to have. While he still carries the camera to its place, what it sees on the way does not count.
    private func pictures(_ world: FloorWorld) -> [FilmFrame] { world.shot.isEmpty ? [FilmFrame(world.camera)] : world.shot }
    private func lens(_ world: FloorWorld) -> SIMD3<Float> { pictures(world)[0].camera.position }

    /// What Bruno sees that is not in the script.
    private func complaint(_ place: SIMD2<Float>, post: SIMD2<Float>, height: Float?, _ world: FloorWorld) -> (who: String, words: String)? {
        let frames = pictures(world)
        if frames.contains(where: { isSeen(place, height: height, $0, world) }) { return ("bruno", "There is a lamp in my picture. Very beautiful, but it is not in the script.") }
        if frames.contains(where: { world.sees(post, $0) }) { return ("bruno", "The lamp I do not see. But I see you.") }
        return nil
    }

    /// Whether a camera sees any of a lamp on its stand, or of the stand alone as long as nobody has set the height.
    private func isSeen(_ place: SIMD2<Float>, height: Float?, _ frame: FilmFrame, _ world: FloorWorld) -> Bool {
        if let hall = world.manifest.hall, place.y > hall.roomHigh.z, world.looksOut(frame.camera) { return false }
        let face = wish.lamp(lamps[0], at: .zero, kelvin: 4000).faceSize, wide = Float(max(face.x, face.y)) / 2
        let off = SIMD2(place.x - frame.camera.position.x, place.y - frame.camera.position.z), far = max(simd_length(off), 0.01), across = SIMD2(-off.y, off.x) / far * wide
        var parts: [SIMD2<Float>] = stride(from: Float(0.1), to: height ?? 1.3, by: 0.3).map { SIMD2(0, $0) }
        if let height {
            for side in [Float(-1), 0, 1] { parts += [SIMD2(side, height - wide), SIMD2(side, height), SIMD2(side, height + wide)] }
        }
        return parts.contains { part in
            guard let seen = frame.view.project(world.over(place + across * part.x, part.y)) else { return false }
            return (-0.015 ... 1.015).contains(seen.frame.x) && (-0.015 ... 1.015).contains(seen.frame.y)
        }
    }

    /// Where the feet of whoever holds a lamp are, when they look from there at the face.
    private static func post(for place: SIMD2<Float>, face: SIMD2<Float>) -> SIMD2<Float> {
        // The body looks at the face past the lamp. Two turns are enough to get both right.
        var post = place
        for _ in 0 ..< 4 {
            let gap = face - post, ahead = gap / max(simd_length(gap), 0.01), left = SIMD2(ahead.y, -ahead.x)
            post = place - left * beside - ahead * before
        }
        return post
    }

    /// A place where this lamp has nothing against it, as near to the middle of what Frank wants as the room allows.
    private func spot(_ world: FloorWorld) -> (place: SIMD2<Float>, height: Float, post: SIMD2<Float>)? {
        guard let face = self.face(world) else { return nil }
        let eyes = SIMD2(face.eyes.x, face.eyes.z), nose = atan2(face.facing.x, face.facing.z), middle = (wish.round.lowerBound + wish.round.upperBound) / 2, half = (wish.round.upperBound - wish.round.lowerBound) / 2
        let highest = Self.highest(world), up = (wish.above.lowerBound + wish.above.upperBound) / 2
        var best: (place: SIMD2<Float>, height: Float, post: SIMD2<Float>, cost: Double)?
        for off in [0.0, 0.3, -0.3, 0.6, -0.6, 0.85, -0.85, 0.15, -0.15, 0.45, -0.45, 0.95, -0.95] {
            for side in [1.0, -1.0] {
                for far in [Float(1.9), 2.3, 1.6, 2.8, 1.35, 3.4, 2.1, 1.75, 1.15, 0.95] {
                    let turn = nose + Float((middle + off * half) * side * .pi / 180), place = eyes + SIMD2(sin(turn), cos(turn)) * far
                    let wanted = face.eyes.y + Float(tan(up * .pi / 180)) * far, ground = world.floor.ground.height(at: place), height = min(highest, max(Self.low, wanted - ground))
                    let seen = LampPlace(world.over(place, height), face: face, camera: lens(world)), post = Self.post(for: place, face: eyes)
                    guard wish.above.contains(seen.above) else { continue }
                    let full = strongest(from: Double(simd_distance(world.over(place, height), face.eyes)), world)
                    // The eye of the player goes along behind them, and needs some room there.
                    let away = post - eyes, behind = post + away / max(simd_length(away), 0.1) * 0.8, isTight = !world.floor.ground.isFree(behind, radius: 0.1)
                    var cost: Double = (isTight ? 0.7 : 0) + abs(off) + (seen.isFarSide || wish.kind == .edge ? 0 : 1.4) + Double(abs(far - 1.9)) * 0.35 + max(0, 0.6 - full) * 1.5
                    guard cost < best?.cost ?? .infinity else { continue }
                    // Nobody puts a stand down to the centimetre, and right at the edge of the picture that would be needed.
                    if isAtTheEdge(place, height: height, world) { cost += 1.2 }
                    // Nor right beside something else, where three legs only just fit in.
                    if !world.isOpen(place, radius: 0.3) { cost += 1.2 }
                    guard cost < best?.cost ?? .infinity, objection(place, post: post, height: height, world) == nil, world.isOpen(post), isRoomy(post, world), !isShaded(place, by: eyes, world), Self.isInRoom(place, eyes, world), world.reaches(post) else { continue }
                    best = (place, height, post, cost)
                }
            }
        }
        return best.map { ($0.place, $0.height, $0.post) }
    }

    /// Nobody stands on a place to the centimetre, so a step beside it has to be out of the picture as well.
    private func isRoomy(_ post: SIMD2<Float>, _ world: FloorWorld) -> Bool {
        let frames = pictures(world), steps: [SIMD2<Float>] = [SIMD2(0.2, 0), SIMD2(-0.2, 0), SIMD2(0, 0.2), SIMD2(0, -0.2)]
        return !steps.contains { step in frames.contains { world.sees(post + step, $0, margin: 0.03) } }
    }

    /// A step further on, and the camera would see it.
    private func isAtTheEdge(_ place: SIMD2<Float>, height: Float, _ world: FloorWorld) -> Bool {
        let frames = pictures(world), steps: [SIMD2<Float>] = [SIMD2(0.2, 0), SIMD2(-0.2, 0), SIMD2(0, 0.2), SIMD2(0, -0.2)]
        return steps.contains { step in frames.contains { isSeen(place + step, height: height, $0, world) } }
    }

    /// The other one of the two stands between the lamp and the face.
    private func isShaded(_ place: SIMD2<Float>, by eyes: SIMD2<Float>, _ world: FloorWorld) -> Bool {
        run.opening.contains { part, body in
            guard part != talker else { return false }
            let way = eyes - place, long = max(simd_length_squared(way), 1e-3), gap = SIMD2(body.chest.x, body.chest.z) - place, share = min(1, max(0, simd_dot(gap, way) / long))
            return simd_distance(gap, way * share) < 0.34
        }
    }

    /// A lamp behind a wall of the set lights the wall.
    private static func isInRoom(_ place: SIMD2<Float>, _ eyes: SIMD2<Float>, _ world: FloorWorld) -> Bool { world.floor.ground.sight(from: eyes, to: place, margin: 0) > 0.98 }

    static func highest(_ world: FloorWorld) -> Float { world.manifest.hall.map { $0.roomHigh.y - 0.28 } ?? 3.2 }

    // MARK: Hands on it

    private mutating func putDown(_ world: inout FloorWorld) {
        guard let lamp = self.lamp(world) else { return }
        let place = SIMD2(lamp.position.x, lamp.position.z)
        if let no = objection(place, post: world.place, height: nil, world) {
            refused += 1
            world.perform([.line(no.who, no.words.said, .amused)])
            return
        }
        phase = .aim
        (since, helped, tool) = (world.time, world.time, .high)
        change(&world) { ($0.id, $0.isOn) = (Self.standing, true) }
        world.tape.removeAll { $0.id == "lamp" }
        world.goal = nil
        world.noise(.put, at: world.over(place))
        world.noise(.breaker, at: lamp.position)
        // Everybody closes their eyes for a moment, because somebody says so.
        world.floor.now(FloorWorld.player, [.say("Striking!".said)])
        world.title = "Set it"
        world.hint = "Height first, then the brightness. The left hand turns the wheel, and the beam goes where you look."
        offerTools(&world)
    }

    private mutating func offerTools(_ world: inout FloorWorld) {
        let isSpot = lamp(world).map { $0.kind.shape == .spot && !$0.isSoftened } ?? false
        world.choices = [FloorChoice("tool.high", "Height", isOn: tool == .high), FloorChoice("tool.dim", "Dimmer", isOn: tool == .dim)]
        if isSpot { world.choices.append(FloorChoice("tool.beam", "Spot or flood", isOn: tool == .beam)) }
        world.choices += [FloorChoice("tool.bag", "Sandbag", isOn: hasBag), FloorChoice("tool.move", "Carry it on")]
    }

    private static let faintest = 7.0

    /// What the wheel stands on for one of the tools, from 0 to 1.
    private func dial(_ tool: Tool, _ lamp: FilmLight, _ world: FloorWorld) -> Double {
        switch tool {
        case .high:
            let ground = world.floor.ground.height(at: SIMD2(lamp.position.x, lamp.position.z)), top = Self.highest(world)
            return Double((lamp.position.y - ground - Self.low) / max(top - Self.low, 0.1))
        case .dim: return 1 + log2(max(lamp.dimmer, 1e-4)) / Self.faintest
        case .beam:
            let range = lamp.kind.beam
            return (lamp.beam - range.lowerBound) / max(range.upperBound - range.lowerBound, 1)
        }
    }

    private mutating func set(_ tool: Tool, to value: Double, _ world: inout FloorWorld) {
        let share = min(1, max(0, value)), top = Self.highest(world), ground = lamp(world).map { world.floor.ground.height(at: SIMD2($0.position.x, $0.position.z)) } ?? 0
        change(&world) { lamp in
            switch tool {
            case .high: lamp.position.y = ground + Self.low + (top - Self.low) * Float(share)
            case .dim: lamp.dimmer = pow(2, (share - 1) * Self.faintest)
            case .beam:
                let range = lamp.kind.beam
                lamp.beam = range.lowerBound + (range.upperBound - range.lowerBound) * share
            }
        }
    }

    private func reading(_ tool: Tool, _ lamp: FilmLight, _ world: FloorWorld) -> String {
        switch tool {
        case .high: say("\(Double(lamp.position.y - world.floor.ground.height(at: SIMD2(lamp.position.x, lamp.position.z))), digits: 1) m")
        case .dim: numeral(lamp.dimmer * 100, digits: lamp.dimmer < 0.1 ? 1 : 0, unit: "%")
        case .beam: numeral(lamp.beam, digits: 0, unit: "°")
        }
    }

    private static let labels: [Tool: String] = [.high: "Height", .dim: "Dimmer", .beam: "Spot or flood"]

    private mutating func aim(_ dt: Float, _ world: inout FloorWorld) {
        guard let me = world.player, let lamp = self.lamp(world), let face = self.face(world) else { return }
        world.bound = me.walker.facing
        world.burden = 0
        // The feet stand still, so the hand that walks turns the wheel.
        let ahead = SIMD2(-sin(world.yaw), -cos(world.yaw)), push = Double(simd_dot(world.lead.go, ahead)), by = world.turned + (abs(push) > 0.25 ? push * Double(dt) * 0.34 : 0)
        if by != 0 { set(tool, to: dial(tool, lamp, world) + by, &world) }
        // The beam goes where the eyes go, as heavy things do: a little later.
        let head = world.people[FloorWorld.player]?.eyes ?? world.over(me.place, 1.62), far = simd_distance(head, face.eyes)
        let look = SIMD3(-sin(world.yaw) * cos(world.pitch), sin(world.pitch), -cos(world.yaw) * cos(world.pitch)), target = head + look * far
        change(&world) { lamp in
            let before = (lamp.yaw, lamp.pitch), share = 1 - exp(-dt * 7)
            lamp.aim(at: target)
            lamp.yaw = before.0 + Walker.difference(before.0, lamp.yaw) * share
            lamp.pitch = before.1 + (lamp.pitch - before.1) * share
        }
        hold(&world)
        guard let now = self.lamp(world), let seen = self.seen(world) else { return }
        world.wheel = FloorWheel(Self.labels[tool] ?? "", dial(tool, now, world), text: reading(tool, now, world))
        world.gauges = [
            FloorGauge("high", "Above the eyes", seen.above / 80, good: wish.above.lowerBound / 80 ... wish.above.upperBound / 80, text: numeral(seen.above, digits: 0, unit: "°")),
            FloorGauge("stop", "On the face", ((off(world) ?? -4) + 3) / 6, good: (3 - 1.0 / 3) / 6 ... (3 + 1.0 / 3) / 6, text: stop(world).map { numerals(Exposure.name(ofStop: $0)) } ?? "—"),
        ]
        advise(seen, &world)
    }

    /// What an incident meter says that somebody holds beside the face and turns to this lamp.
    private func stop(_ world: FloorWorld) -> Double? {
        guard let person = run.parts[talker], let lamp = self.lamp(world), let seen = self.seen(world) else { return nil }
        let sides = ["front", "left", "right", "back"].compactMap { world.meters["\(person).\($0)"]?.perLight[lamp.id] }
        let flat = sides.map { $0 * $0 }.reduce(0, +).squareRoot(), lux = flat / max(0.3, cos(seen.above * .pi / 180))
        return lux < 0.05 ? nil : Exposure.meteredStop(lux: lux, settings: world.camera.exposure)
    }

    /// Stops over or under what this light should be.
    private func off(_ world: FloorWorld) -> Double? { stop(world).map { 2 * log2($0 / max(world.camera.exposure.tStop, 0.1)) - wish.over } }

    /// Viktor stands beside it and says what he sees, now and then.
    private mutating func advise(_ seen: LampPlace, _ world: inout FloorWorld) {
        guard world.time - since > 14, world.time - helped > 9, !world.isPerforming else { return }
        helped = world.time
        let off = self.off(world)
        let words: String? = if seen.above > wish.above.upperBound { "Lower. The eyes lie in the shadow of the forehead." } else if seen.above < wish.above.lowerBound { "Higher. The nose has to throw its shadow down, and not across." } else if off == nil {
            "It shines past the face. Look where you want the light."
        } else if let off, off > 0.4 { "Too much. Half of it is one stop." } else if let off, off < -0.4 { "More. The needle has not got there yet." } else if !hasBag { "Do you hear that? That is a stand without a sandbag." } else { nil }
        if let words { world.perform([.line("viktor", words.said)]) }
    }

    private mutating func use(tool id: String, _ world: inout FloorWorld) {
        switch id {
        case "bag":
            guard let lamp = self.lamp(world) else { return }
            hasBag.toggle()
            world.things.removeAll { $0.id == "lamp.bag" }
            if hasBag {
                let me = world.place, at = SIMD2(lamp.position.x, lamp.position.z), way = at - me, side = simd_length(way) > 0.01 ? simd_normalize(way) : SIMD2(1, 0)
                world.things.append(Exhibit(id: "lamp.bag", item: "sandbag", model: "bag", position: world.over(at + side * 0.24), turn: atan2(side.x, side.y)))
                world.noise(.put, at: world.over(at))
            }
            offerTools(&world)
        case "move": pickUp(&world)
        default:
            tool = Tool(rawValue: id) ?? .high
            offerTools(&world)
        }
    }

    // MARK: A take

    private mutating func done(_ world: inout FloorWorld) {
        guard let lamp = self.lamp(world), let seen = self.seen(world) else { return }
        let place = SIMD2(lamp.position.x, lamp.position.z)
        if let no = complaint(place, post: world.place, height: lamp.position.y - world.floor.ground.height(at: place), world) {
            refused += 1
            world.perform([.line(no.who, no.words.said, .amused)])
            return
        }
        left = lamp
        sheet = notes(seen, off(world))
        phase = .take
        (latest, fell) = (nil, nil)
        (world.choices, world.wheel, world.gauges, world.bound, world.burden) = ([], nil, [], nil, 1)
        world.floor.now(FloorWorld.player, [.grasp(.left, nil), .grasp(.right, nil)])
        world.title = "Quiet on set"
        world.hint = "Stand still beside your lamp. It is hot now."
        // A stand without a bag has stood well for years. Until it does not.
        falls = hasBag || world.dice.share() > 0.62 ? nil : 2.5 + world.dice.share() * 3
        run.rollForAll(&world)
    }

    private mutating func go(_ dt: Float, _ world: inout FloorWorld) {
        let turn = run.pass(dt, &world)
        if turn == .action {
            world.title = ""
            world.hint = ""
            falls = falls.map { $0 + world.time }
        }
        if let at = falls, run.moment == .playing, world.time >= at { fall(&world); return }
        if turn == .over, let take = run.inTheCan(of: cast, world) { latest = FloorPrint(take: take, eyes: .crew, lamps: world.lamps.filter(\.isOn)) }
        guard turn == .quiet else { return }
        judge(&world)
    }

    /// It tips, slowly at first, and then the whole street hears it.
    private mutating func fall(_ world: inout FloorWorld) {
        guard let lamp = lamp(world) else { return }
        falls = nil
        phase = .fallen
        let down = wayDown(lamp, world)
        fell = (lamp.position, down.way, down.flat, world.time)
        world.noise(.creak, at: lamp.position)
    }

    /// The longest way down on which it hits nobody, and how far over it goes until something stops it: a wall, a desk, the floor.
    /// Only the face that it was meant for is never in its way.
    private func wayDown(_ lamp: FilmLight, _ world: FloorWorld) -> (way: SIMD2<Float>, flat: Float) {
        let place = SIMD2(lamp.position.x, lamp.position.z), aim = SIMD2(lamp.direction.x, lamp.direction.z), far = simd_length(aim)
        let front: SIMD2<Float> = far > 0.01 ? aim / far : SIMD2(0, 1), side = SIMD2(-front.y, front.x), tall = max(lamp.position.y - world.floor.ground.height(at: place), 0.5)
        let ways: [SIMD2<Float>] = [side, -side, -front, simd_normalize(side - front), simd_normalize(-side - front), simd_normalize(side + front), simd_normalize(front - side)]
        var best: (way: SIMD2<Float>, flat: Float) = (side, Self.down), most = -Float.infinity
        for way in ways {
            var reach: Float = 0, least: Float = 1.2
            for step in 1 ... 16 {
                let off = tall * Float(step) / 16, spot = place + way * off
                guard Self.isIndoors(spot, world) else { break }
                reach = off
                for person in world.floor.people { least = min(least, simd_distance(person.place, spot)) }
            }
            let end = place + way * tall, isBare = world.floor.ground.isFree(end, radius: 0.1)
            var flat = min(Self.down, asin(min(1, reach / tall)))
            // What stands there is about as high as a table.
            if reach >= tall * 0.99, !isBare { flat = acos(min(1, 0.85 / tall)) }
            let worth: Float = flat * 3 + least * 2 + (isBare ? 0.4 : 0)
            if worth > most { (most, best) = (worth, (way, flat)) }
        }
        return best
    }

    /// Inside the walls of a set. Towards the hall it has none.
    private static func isIndoors(_ spot: SIMD2<Float>, _ world: FloorWorld) -> Bool {
        guard let hall = world.manifest.hall else { return true }
        let gap: Float = 0.12
        return spot.x > hall.roomLow.x + gap && spot.x < hall.roomHigh.x - gap && spot.y > hall.roomLow.z + gap
    }

    /// Flat on the floor, but for the thickness of its housing.
    private static let down: Float = .pi / 2 - 0.07

    private mutating func tumble(_ dt: Float, _ world: inout FloorWorld) {
        guard let fell else { return }
        let since = Float(world.time - fell.at), ground = world.floor.ground.height(at: SIMD2(fell.from.x, fell.from.z)), tall = fell.from.y - ground
        // As a pole falls: it hardly moves, and then it is down.
        let angle = min(fell.flat, 0.05 * exp(since * 4.2)), isDown = angle >= fell.flat
        let off = sin(angle) * tall, place = SIMD3(fell.from.x + fell.way.x * off, ground + max(0.16, cos(angle) * tall), fell.from.z + fell.way.y * off)
        let wasOn = lamp(world)?.isOn == true, bright = left?.dimmer ?? 1
        change(&world) { lamp in
            lamp.position = place
            lamp.foot = SIMD3(fell.from.x, ground, fell.from.z)
            // The glass goes, and for a moment it is brighter than it ever was.
            lamp.dimmer = angle > fell.flat * 0.8 ? min(1, bright * 2.2) : bright
            lamp.isOn = lamp.isOn && !isDown
        }
        // First one hears it, and then nobody can help looking where it comes down.
        if since > 0.25, since < 2.2 {
            let far = sin(fell.flat) * tall, end = SIMD3(fell.from.x + fell.way.x * far, ground + 0.8, fell.from.z + fell.way.y * far)
            turnHead(&world, to: end, share: 1 - exp(-dt * 6))
        }
        guard isDown, wasOn else { return }
        world.noise(.crash, at: place)
        for person in world.floor.people where simd_distance(person.place, SIMD2(place.x, place.z)) < 9 {
            world.floor.now(person.id, [.look(.point(place)), .feel(.afraid, 1), .gesture("gestic_listen_nervous_01", 2.4)])
        }
        // Viktor has a second one on the truck, and puts it where the first one stood.
        run.breakOff(&world, [
            .wait(0.7), .line("nora", "Cut! Is everybody all right?".said, .nervous), .line("viktor", "That is why every stand gets a sandbag. Every one. Every time.".said, .determined),
            .blink, .wait(0.3), .signal("lamp.new"), .wait(0.5),
        ])
    }

    /// Turns the head of the player there, by a share of the way.
    private func turnHead(_ world: inout FloorWorld, to place: SIMD3<Float>, share: Float) {
        guard let me = world.player else { return }
        let eyes = world.people[FloorWorld.player]?.eyes ?? world.over(me.place, 1.62), gap = place - eyes, flat = simd_length(SIMD2(gap.x, gap.z))
        guard flat > 0.2 else { return }
        let yaw = atan2(-gap.x, -gap.z), pitch = min(0.1, max(-0.3, atan2(gap.y, flat)))
        world.happenings.append(.look(yaw: world.yaw + Walker.difference(world.yaw, yaw) * share, pitch: world.pitch + (pitch - world.pitch) * share))
    }

    private mutating func broken(_ dt: Float, _ world: inout FloorWorld) {
        tumble(dt, &world)
        if world.signals.contains("lamp.new") {
            fell = nil
            if let left { change(&world) { $0 = left } }
            for person in world.floor.people { world.floor.now(person.id, [.feel(.neutral, 0)]) }
        }
        guard run.pass(dt, &world) == .quiet else { return }
        // However beautiful it was, about this one nobody is polite.
        if !sheet.isEmpty { sheet[sheet.count - 1] = SheetNote("Sandbag", 0, "It fell over".said, weight: 4, good: "", bad: "Where is the sandbag? A lamp falls once, and then it falls on somebody.") }
        judge(&world)
    }

    // MARK: What came of it

    private func notes(_ seen: LampPlace, _ off: Double?) -> [SheetNote] {
        let middle = (wish.round.lowerBound + wish.round.upperBound) / 2, half = (wish.round.upperBound - wish.round.lowerBound) / 2, up = (wish.above.lowerBound + wish.above.upperBound) / 2, reach = (wish.above.upperBound - wish.above.lowerBound) / 2
        var out = [
            SheetNote("What it is for", 1 - Double(slips) * 0.5, slips == 0 ? "Understood at once".said : say("\(slips) times explained"), weight: 1.8, good: "You listened first, and then you took a lamp. Most people do it the other way round.", bad: "First ask what the light is for. The lamp is the last question, and not the first."),
            SheetNote("Where it comes from", TakeSheet.near(seen.round, middle, within: half, gone: half + 42), say("\(seen.round, digits: 0)° round the face"), weight: 2.4, good: "It comes from where Frank wanted it. The rest is cooking.", bad: "It comes from the wrong side, and no dimmer can repair that."),
            SheetNote("How high", TakeSheet.near(seen.above, up, within: reach, gone: reach + 26), say("\(seen.above, digits: 0)° above the eyes"), weight: 1.2, good: "The height is right. There is light in the eyes.", bad: seen.above > up ? "Too high. The eyes were two caves." : "Too low. People look like that only in front of a fridge."),
            SheetNote("Brightness", off.map { TakeSheet.near($0, 0, within: 0.36, gone: 2) } ?? 0, off.map { Exposure.describe(stops: $0) } ?? "No light on the face".said, weight: 2.4, good: "On the stop. Bruno did not touch the iris.", bad: (off ?? -3) > 0 ? "Too bright. The skin has no colour any more." : "Too dark. The meter is there so that nobody has to guess."),
        ]
        if wish.kind != .edge {
            out.append(SheetNote("The far side", seen.isFarSide ? 1 : 0.35, seen.isFarSide ? "The camera sees the shadow".said : "The camera sees the bright side".said, weight: 0.8, good: "From the far side. So the camera sees a face, and not a plate.", bad: "Light it from the side that the camera does not see. Then a face gets a shape."))
        }
        out.append(SheetNote("Sandbag", hasBag ? 1 : 0, hasBag ? "On the leg".said : "Forgotten".said, weight: 1.2, good: "And a bag on the leg. I can go for a coffee.", bad: "Where is the sandbag? A lamp falls once, and then it falls on somebody."))
        return out
    }

    private mutating func judge(_ world: inout FloorWorld) {
        phase = .notes
        world.comeBack()
        run.reset(&world)
        var verdict = FloorVerdict(sheet, by: "viktor")
        if !hasBag { verdict.remark = sheet.last?.bad ?? verdict.remark }
        if verdict.score >= best?.score ?? 0 { (best, footage) = (verdict, latest ?? footage) }
        world.title = "What Viktor thinks"
        world.hint = ""
        world.perform([.line("viktor", verdict.remark.said, verdict.isPassed ? .warm : .determined)])
        world.happenings.append(.sheet(verdict))
        world.choices = footage == nil ? [] : [FloorChoice("watch", "Can I see it?")]
        world.choices += best?.isPassed == true ? [FloorChoice("keep", "That is my light.")] : run.goHome
        if wishes.count > 1 { world.choices.append(FloorChoice("again.next", "Another light.")) }
        if !verdict.isPassed { world.choices.append(FloorChoice("again.same", "I set it once more.")) }
    }

    private mutating func again(_ isSame: Bool, _ world: inout FloorWorld) {
        world.stopPerforming()
        world.choices = []
        if isSame {
            // Back to the lamp, wherever the feet have gone in the meantime.
            phase = .fetch
            change(&world) { ($0.id, $0.isOn) = (Self.inHand, false) }
            world.title = "Back to your lamp"
            if let lamp = self.lamp(world) { world.goal = FloorGoal(world.over(SIMD2(lamp.position.x, lamp.position.z)), radius: 0.8, "The lamp") }
            return
        }
        turn += 1
        let off = spoiled
        for i in world.lamps.indices where off.contains(world.lamps[i].id) { world.lamps[i].isOn = false }
        run.lightScene(&world, after: 1, but: off)
        world.isFeedWanted = false
        world.things.removeAll { $0.id == "lamp.bag" }
        ask(&world)
    }

    // MARK: One moment

    public mutating func step(_ dt: Float, _ world: inout FloorWorld) {
        run.step(dt, &world, isWaiting: run.moment == .ready)
        switch phase {
        case .way, .lamp, .notes: break
        case .fetch: change(&world) { [low = Self.low, ground = world.floor.ground] lamp in lamp.position.y = ground.height(at: SIMD2(lamp.position.x, lamp.position.z)) + low }
        case .carry: carry(dt, &world)
        case .aim: aim(dt, &world)
        case .take: go(dt, &world)
        case .fallen: broken(dt, &world)
        case .over: if !world.isPerforming { verdict = final }
        }
    }

    public func prompts(_ world: FloorWorld) -> [FloorPrompt] {
        guard let lamp = self.lamp(world) else { return [] }
        switch phase {
        case .fetch: return world.distance(to: lamp.position) < 1.25 ? [FloorPrompt("lamp.take", "Take the lamp", at: lamp.position)] : []
        case .carry: return [FloorPrompt("lamp.put", "Put it down", at: world.over(world.place, 1.2))]
        case .aim: return [FloorPrompt("lamp.done", "That is my light.", at: world.over(world.place, 1.2))]
        default: return []
        }
    }

    public mutating func act(_ act: FloorAct, on prompt: FloorPrompt?, _ world: inout FloorWorld) -> Bool {
        switch act {
        case let .choose(i):
            guard world.choices.indices.contains(i) else { return true }
            let choice = SetDay.split(world.choices[i].id)
            switch choice.kind {
            case "way": answer(way: LampWish.Way(rawValue: choice.rest) ?? .below, &world)
            case "lamp": answer(lamp: choice.rest, &world)
            case "tool": use(tool: choice.rest, &world)
            case "keep":
                phase = .over
                final = best
                world.choices = []
                world.stopPerforming()
                world.perform([.line("frank", (final?.isPassed == true ? "That is what I meant. Viktor, keep that one." : "It was a dark day. Tomorrow the sun comes up again.").said, .warm)])
            case "again": again(choice.rest == "same", &world)
            case "watch": world.happenings.append(.screening)
            default: break
            }
            return true
        case .use where prompt?.id == "lamp.take": pickUp(&world); return true
        case .use where prompt?.id == "lamp.put": putDown(&world); return true
        case .use where prompt?.id == "lamp.done": done(&world); return true
        case .gesture, .finder: return isHolding
        case .walk: return phase == .aim
        default: return false
        }
    }

    public mutating func end(_ world: inout FloorWorld) {
        (world.bound, world.burden) = (nil, 1)
        world.lamps.removeAll { [Self.inHand, Self.standing].contains($0.id) }
        world.things.removeAll { $0.id == "lamp.bag" }
        for i in world.lamps.indices { world.lamps[i].isOn = false }
        run.clear(&world)
    }

    /// The eye wants to see the face that all this is for.
    public func interest(_ world: FloorWorld) -> String? { phase == .aim ? run.parts[talker] : nil }
}

// MARK: Whoever has done it for years

public extension LampGame {
    func expert(_ world: FloorWorld) -> FloorMove {
        switch phase {
        case .way: return .press("way.\(wish.way.rawValue)", world)
        case .lamp: return .press("lamp.\(lamps[0])", world)
        case .fetch:
            guard let lamp = self.lamp(world) else { return FloorMove() }
            if world.distance(to: lamp.position) < 1.05 { return FloorMove(.use, on: "lamp.take") }
            guard world.player?.isIdle == true else { return FloorMove() }
            return FloorMove(.walk(SIMD2(lamp.position.x, lamp.position.z)))
        case .carry:
            guard let tip, let face = self.face(world) else { return FloorMove(.use) }
            // First to the place where the feet belong, and then a look at the face over the lamp.
            // After a complaint a hand's breadth counts.
            let near: Float = refused > 0 ? 0.05 : 0.1
            let look = SIMD2(Self.yaw(from: world.place, to: face.eyes), 0), isThere = simd_distance(tip.post, world.place) < near + 0.04
            let way = world.stepping(to: tip.post, within: near)
            let isTurned = abs(Walker.difference(world.yaw, look.x)) < 0.05
            return FloorMove(isThere && isTurned && !world.isPerforming ? .use : nil, go: isThere ? nil : way, look: look)
        case .aim: return handle(world)
        case .take:
            // The camera walks with the actors, and whoever stands beside a lamp makes room for it.
            let frames = world.frames(isWholeShot: true)
            guard frames.contains(where: { world.sees(world.place, $0) }), let out = world.wayOut(from: world.place, frames) else { return FloorMove() }
            return FloorMove(go: world.stepping(to: out))
        case .fallen, .over: return FloorMove()
        case .notes: return .press(world.choices.contains { $0.id == "keep" } ? "keep" : "again.same", world)
        }
    }

    private static func yaw(from place: SIMD2<Float>, to eyes: SIMD3<Float>) -> Float { atan2(place.x - eyes.x, place.y - eyes.z) }

    /// Bag, height, beam, brightness: always in the same order.
    private func handle(_ world: FloorWorld) -> FloorMove {
        guard let face = self.face(world), let lamp = self.lamp(world), let seen = self.seen(world) else { return FloorMove() }
        let head = world.people[FloorWorld.player]?.eyes ?? world.over(world.place, 1.62), gap = face.eyes - head
        let look = SIMD2(Self.yaw(from: SIMD2(head.x, head.z), to: face.eyes), atan2(gap.y, simd_length(SIMD2(gap.x, gap.z))))
        func press(_ id: String) -> FloorMove {
            var move = FloorMove.press(id, world)
            move.look = look
            return move
        }
        func turn(_ way: Double) -> FloorMove { FloorMove(look: look, wheel: way * 0.012) }
        if !hasBag { return press("tool.bag") }
        let up = (wish.above.lowerBound + wish.above.upperBound) / 2, high = dial(.high, lamp, world), short = up - seen.above
        if abs(short) > 3, short > 0 ? high < 0.99 : high > 0.01 { return tool == .high ? turn(short > 0 ? 1 : -1) : press("tool.high") }
        let isAimed = abs(Walker.difference(world.yaw, look.x)) < 0.03 && abs(world.pitch - look.y) < 0.04
        guard isAimed, let off = self.off(world) else { return FloorMove(look: look) }
        if abs(off) > 0.16, off > 0 ? dial(.dim, lamp, world) > 0.01 : dial(.dim, lamp, world) < 0.995 { return tool == .dim ? turn(off > 0 ? -min(1, off) : min(1, -off)) : press("tool.dim") }
        // Bruno would see it, so it goes on to where he does not.
        let place = SIMD2(lamp.position.x, lamp.position.z)
        if complaint(place, post: world.place, height: lamp.position.y - world.floor.ground.height(at: place), world) != nil, refused > 0 { return press("tool.move") }
        return FloorMove(world.isPerforming ? nil : .use, look: look)
    }
}
