import FilmScience
import Foundation
import simd
import StageModel

/// The film camera while Bruno has it. A wide shot stands on its legs where every place of the scene can be seen, and only
/// turns its head. Everything nearer goes on his shoulder and follows.
struct Tracking: Sendable {
    let angle: AutoCrew.Angle
    /// Whoever has the camera.
    let who: String
    private(set) var side: Float?
    private var post: SIMD3<Float>?
    private var lens: Double?
    /// Somebody has decided on a lens. Nil leaves it to the angle.
    var glass: Double?
    /// Where a lens on the shoulder was wanted, and the nearest place to it where somebody can stand.
    private var spot: (wanted: SIMD3<Float>, place: SIMD3<Float>)?
    /// Seconds since anybody took a step.
    private var settled: Float = 1
    /// Seconds that everybody has waited for the camera by now, and how long whoever carries it has not got on.
    private var late: Float = 0
    private var stuck: Float = 0
    /// Where the faces were in the picture when somebody chose this place with their own eyes. They are kept there.
    private var held: [String: SIMD2<Double>] = [:]
    /// There is no room for legs at the post, so it stays on the shoulder.
    private var isCarried = false
    /// It stands on a dolly, and somebody else moves it.
    var isOnRails = false

    /// A place and a lens that somebody has chosen through a finder. The camera stands there on its legs, or on a shoulder where
    /// there is no room for them, and only turns its head.
    init(from chosen: CameraState, _ angle: AutoCrew.Angle, people: People, who: String = "bruno") {
        (self.angle, self.who) = (angle, who)
        (post, lens, isCarried) = (chosen.position, chosen.focalLength, chosen.support == .handheld)
        let parts: [String] = angle.favours.map { [$0] } ?? people.keys.sorted()
        for part in parts { if let eyes = Self.eyes(of: part, people, chosen) { held[part] = eyes } }
    }

    /// Where somebody's eyes are in a picture. Nil when they are not in it.
    private static func eyes(of part: String, _ people: People, _ camera: CameraState) -> SIMD2<Double>? {
        let inside = 0.02 ... 0.98
        guard let seen = people[part]?.framed(by: camera), seen.isInFront, inside.contains(seen.eyes.x), inside.contains(seen.eyes.y) else { return nil }
        return seen.eyes
    }

    /// What a picture is, by who is in it: everybody, one face over the shoulder of the other one, or one face alone. Nil when
    /// there is no face in it.
    static func angle(of camera: CameraState, _ people: People) -> AutoCrew.Angle? {
        var faces: [(part: String, size: Double)] = [], backs: [(part: String, size: Double)] = []
        for (part, person) in people.sorted(by: { $0.key < $1.key }) {
            guard eyes(of: part, people, camera) != nil, let seen = person.framed(by: camera) else { continue }
            // From behind there is no face.
            let turned = simd_dot(person.facing, simd_normalize(camera.position - person.eyes))
            if turned > 0.08 { faces.append((part, seen.headHeight)) } else { backs.append((part, seen.headHeight)) }
        }
        guard let first = faces.max(by: { $0.size < $1.size }) else { return nil }
        if people.count < 2 { return first.size > 0.2 ? .closeA : .master }
        // Everybody is in it, and nobody is big: that is a picture of a room, whoever turns their back to it.
        if faces.count + backs.count > 1, (faces + backs).allSatisfy({ $0.size < 0.19 }) { return .master }
        if faces.count > 1, let least = faces.map(\.size).min(), first.size < least * 1.7 { return .master }
        let isA = (faces.count > 1 ? faces.min { $0.size < $1.size }?.part : first.part) == "a"
        // Somebody in front with their back to the lens, or with half of their face, is a shoulder.
        if faces.count > 1 || !backs.isEmpty || first.size < 0.2 { return isA ? .overA : .overB }
        return isA ? .closeA : .closeB
    }

    /// The same place while people move: every face goes back to where it was in the picture.
    func aimed(_ stock: CameraState, _ people: People) -> CameraState? {
        guard let post, let lens else { return nil }
        var out = stock
        (out.position, out.focalLength, out.support) = (isOnRails ? stock.position : post, glass ?? lens, isOnRails ? .dolly : isCarried ? .handheld : .sticks)
        let parts = held.keys.filter { people[$0] != nil }.sorted(), seen = parts.isEmpty ? people.keys.sorted() : parts
        let faces = seen.compactMap { people[$0]?.eyes }, count = Float(max(faces.count, 1))
        guard !faces.isEmpty else { return out }
        let middle: SIMD3<Float> = faces.reduce(.zero, +) / count
        let wanted: SIMD2<Double> = parts.isEmpty ? SIMD2(0.5, 0.36) : parts.compactMap { held[$0] }.reduce(.zero, +) / Double(parts.count)
        Operator.compose(&out, on: middle, at: wanted)
        out.focusDistance = Operator.focusDistance(out, to: middle)
        return out
    }

    init(_ angle: AutoCrew.Angle, who: String = "bruno", script: ScriptScene, world: FloorWorld, stock: CameraState) {
        (self.angle, self.who) = (angle, who)
        guard angle == .master else { return }
        let stages = Self.stages(of: script, in: world.manifest)
        guard let found = Self.legs(for: stages, stock: stock, world: world) else { return }
        (post, lens) = found
    }

    /// Who stands where, from the first beat to the last, with stand-ins.
    /// `until` stops before a beat, and then the last of them is how it is when that begins.
    static func stages(of script: ScriptScene, in manifest: SetManifest, until last: Int? = nil) -> [People] {
        let staging = Staging.of(script.id)
        var marks: [String: Mark] = [:]
        for part in script.marks.keys { marks[part] = script.mark(part, in: manifest) }
        func people() -> People {
            var out: People = [:]
            for (part, mark) in marks {
                var way = SIMD3<Float>(sin(mark.facing), 0, cos(mark.facing))
                if mark.posture == .stand, let other = marks.first(where: { $0.key != part })?.value {
                    let gap = SIMD3(other.position.x - mark.position.x, 0, other.position.z - mark.position.z)
                    if simd_length(gap) > 0.2 { way = simd_normalize(gap) }
                }
                out[part] = mark.posture == .sit ? Landmarks(sitting: 1.72, at: mark.position, facing: way) : Landmarks(standing: 1.72, at: mark.position, facing: way)
            }
            return out
        }
        var out = [people()]
        for (i, beat) in script.beats.prefix(last ?? script.beats.count).enumerated() {
            let before = marks
            if case let .walk(name) = beat.kind, let mark = manifest.mark(name) { marks[beat.part] = mark }
            for part in before.keys.sorted() { if let move = staging.move(of: part, after: i), let mark = manifest.mark(move.mark) { marks[part] = mark } }
            if marks != before { out.append(people()) }
        }
        return out
    }

    /// Puts the legs down where nobody hides anybody, on the side the set was built to be seen from.
    static func legs(for stages: [People], stock: CameraState, world: FloorWorld) -> (SIMD3<Float>, Double)? {
        let m = world.manifest, ground = world.floor.ground
        let front: Float = m.hall.map { $0.roomHigh.z + 0.7 } ?? m.high.z - 0.5, middle = stages.flatMap(\.values).map(\.eyes.z).reduce(0, +) / Float(max(1, stages.reduce(0) { $0 + $1.count }))
        var short = stock
        short.focalLength = 24
        let widest = Float(short.horizontalFieldOfView), eyes = stages.flatMap(\.values).map { SIMD2($0.eyes.x, $0.eyes.z) }, centre = eyes.reduce(.zero, +) / Float(max(1, eyes.count))
        var best: (place: SIMD3<Float>, miss: Float, reach: Float)?
        for x in stride(from: m.low.x + 0.5, through: m.high.x - 0.5, by: 0.45) {
            for z in stride(from: middle + 0.6, through: front, by: 0.45) {
                let foot = SIMD2(x, z), back = foot - centre, behind = foot + back / max(simd_length(back), 0.1) * 0.72
                guard world.isOpen(foot, radius: 0.3), world.isOpen(behind, radius: 0.22) else { continue }
                let place = SIMD3(x, ground.height(at: foot) + 1.52, z)
                var miss: Float = 0, reach: Float = 0
                for people in stages {
                    let views = people.values.map { SIMD2($0.eyes.x - x, $0.eyes.z - z) }, far = views.map(simd_length)
                    let nearest = far.min() ?? 1
                    miss += max(0, 1.7 - nearest) * 4 + abs(far.reduce(0, +) / Float(far.count) - 3.3) * 0.35
                    for person in people.values {
                        if AutoCrew.isBlocked(from: place, to: person.eyes, m) { miss += 1.2 }
                        // A face from the front is worth more than a neck.
                        let to = simd_normalize(place - person.eyes)
                        miss += (1 - simd_dot(to, person.facing)) * 0.35
                    }
                    guard views.count > 1 else { reach = max(reach, 0.55); continue }
                    let between = abs(Walker.difference(atan2(views[0].x, views[0].y), atan2(views[1].x, views[1].y)))
                    if between < 0.2 { miss += (0.2 - between) * 9 }
                    reach = max(reach, between + 0.42)
                }
                miss += max(0, reach - widest) * 8 * Float(stages.count)
                // A lamp in the picture is a lamp that has to be moved.
                let ahead = Walker.angle(from: foot, to: centre)
                for lamp in world.lamps {
                    let way = lamp.position - place, flat = simd_length(SIMD2(way.x, way.z))
                    if abs(Walker.difference(ahead, atan2(way.x, way.z))) < reach / 2 + 0.08, abs(atan2(way.y, max(flat, 0.1))) < 0.32 { miss += 0.7 * Float(stages.count) }
                }
                if miss < best?.miss ?? .infinity { best = (place, miss, reach) }
            }
        }
        guard let best else { return nil }
        // The longest lens that still has both of them in it.
        var lens = 38.0
        while lens > 22 {
            short.focalLength = lens
            if Float(short.horizontalFieldOfView) >= best.reach { break }
            lens -= 1
        }
        return (best.place, lens)
    }

    /// Where the camera would like to be with these people in front of it.
    func wanted(_ world: FloorWorld, stock: CameraState, people: People) -> CameraState {
        var base = stock
        (base.position, base.yaw, base.pitch) = (world.camera.position, world.camera.yaw, world.camera.pitch)
        return aimed(base, people) ?? AutoCrew.camera(angle, base: base, people: people, manifest: world.manifest, side: side, lens: glass)
    }

    /// The picture as it will be once whoever has the camera has got there.
    mutating func picture(of people: People, world: FloorWorld, stock: CameraState) -> CameraState {
        if side == nil, let a = people["a"], let b = people["b"] { side = AutoCrew.side(a, b, world.manifest) }
        var out = wanted(world, stock: stock, people: people)
        guard post == nil else { return out }
        out.position = reachable(world, out, people)
        let seen = look(out, wanted(world, stock: stock, people: people), people)
        (out.yaw, out.pitch) = (seen.yaw, seen.pitch)
        return out
    }

    /// Somebody of the cast is on their way.
    private func isWalking(_ world: FloorWorld) -> Bool { world.isRolling && world.inScene.contains { (world.floor[$0]?.walker.speed ?? 0) > 0.35 } }

    /// One moment. The camera is as heavy as it is: nobody moves it faster than a walk, and it starts and stops softly.
    /// `ends` is where people are on their way to: whoever has the camera was at the rehearsal and knows it.
    mutating func step(_ dt: Float, _ world: inout FloorWorld, stock: CameraState, people: People, ends: People = [:]) {
        guard !people.isEmpty else { return }
        if side == nil, let a = people["a"], let b = people["b"] { side = AutoCrew.side(a, b, world.manifest) }
        var wanted = wanted(world, stock: stock, people: people)
        settled = isWalking(world) ? 0 : settled + dt
        // The slate has to be sharp, and then the face.
        var focus = wanted.focusDistance
        if let board = world.carried.first(where: { $0.id == "slate" }), let mina = world.floor["mina"], mina.walker.speed < 0.2 {
            let far = Double(simd_dot(board.position - world.camera.position, world.camera.forward))
            if (0.3 ... 1.6).contains(far) { focus = far }
        }
        let gap = SIMD2(wanted.position.x - world.camera.position.x, wanted.position.z - world.camera.position.z)
        if isOnRails {
            // Whoever rides has only the head of it in their hands, and does not turn it to where the others stand who push.
            if let rails = world.rails {
                let ahead = rails.facing + .pi, off = Walker.difference(ahead, wanted.yaw)
                wanted.yaw = ahead + min(1.05, max(-1.05, off))
            }
            world.turn(dt, to: wanted, haste: 3.4)
        } else if post != nil, world.camera.support == .sticks, simd_length(gap) < 0.35 {
            world.glide(dt, to: wanted)
            world.follow(camera: who)
        } else {
            if post == nil {
                let looks = look(world.camera, wanted, people, lead: lead(world, people))
                let later = people.merging(ends) { $1 }
                wanted.position = ends.isEmpty ? reachable(world, wanted, people) : reachable(world, self.wanted(world, stock: stock, people: later), later)
                if world.isRolling, settled < 0.5, ends.isEmpty { wanted.position = hold(world, wanted, people) }
                (wanted.yaw, wanted.pitch) = (looks.yaw, looks.pitch)
                if focus == wanted.focusDistance { focus = looks.focusDistance }
            }
            world.carry(camera: who, dt, to: wanted, isSettingDown: isOnLegs)
            hurry(dt, &world, to: wanted)
        }
        let share = Double(1 - exp(-dt * 5))
        world.camera.focalLength += (wanted.focalLength - world.camera.focalLength) * share * 0.35
        world.camera.focusDistance += (focus - world.camera.focusDistance) * share
        (world.camera.exposure, world.camera.whiteBalance, world.camera.aspect, world.camera.tint) = (stock.exposure, stock.whiteBalance, stock.aspect, stock.tint)
    }

    /// Whoever carries the camera gets past everybody in the end. The player is asked to step aside, and nobody waits for ever.
    private mutating func hurry(_ dt: Float, _ world: inout FloorWorld, to wanted: CameraState) {
        let gap = SIMD2(wanted.position.x - world.camera.position.x, wanted.position.z - world.camera.position.z), far = simd_length(gap)
        guard !world.isRolling, far > 0.3, let there = world.floor[who] else { (late, stuck) = (0, 0); return }
        late += dt
        stuck = there.walker.speed < 0.3 ? stuck + dt : 0
        if stuck > 1.2, simd_distance(world.place, there.place) < 0.95 {
            stuck = 0
            world.stepAside(for: who, to: SIMD2(wanted.position.x, wanted.position.z))
        }
        // It is what a cut is for: the next time anybody looks, the camera stands where it belongs.
        guard late > 24 else { return }
        late = 0
        world.camera = wanted
        world.camera.support = isOnLegs ? .sticks : .handheld
        let post = CameraMount(world.camera).post(over: world.floor.ground.height(at: SIMD2(wanted.position.x, wanted.position.z)))
        world.floor.put(who, at: post.place, facing: post.facing)
    }

    /// The face this angle is for, a little ahead of it when it is on its way, at the place in the frame where it would be from the right spot.
    private func look(_ camera: CameraState, _ wanted: CameraState, _ people: People, lead: SIMD3<Float> = .zero) -> CameraState {
        var out = camera
        out.focalLength = wanted.focalLength
        guard let name = angle.favours ?? people.keys.min(), let face = people[name] else { return wanted }
        let seen = CameraGeometry(wanted).project(face.eyes)?.frame ?? SIMD2(0.5, 0.4), at = SIMD2(min(0.7, max(0.3, seen.x)), min(0.6, max(0.25, seen.y)))
        Operator.compose(&out, on: face.eyes + lead, at: at)
        out.focusDistance = Operator.focusDistance(out, to: face.eyes)
        return out
    }

    /// How far ahead of a face the lens looks while it moves.
    private func lead(_ world: FloorWorld, _ people: People) -> SIMD3<Float> {
        guard let face = people[angle.favours ?? people.keys.min() ?? ""] else { return .zero }
        let body = world.floor.people.first { person in simd_distance(person.place, SIMD2(face.chest.x, face.chest.z)) < 0.5 }?.walker.velocity ?? .zero
        return SIMD3(body.x, 0, body.y) * 0.22
    }

    /// The nearest place to the wanted one where whoever carries the camera has room for their feet, on the same side of the
    /// line between the two, with nothing between the lens and the face.
    private mutating func reachable(_ world: FloorWorld, _ wanted: CameraState, _ people: People) -> SIMD3<Float> {
        // Heads sway a little while nobody walks. That is no reason to carry a camera about.
        if let spot, simd_distance(spot.wanted, wanted.position) < (settled > 0.5 ? 0.32 : 0.15) { return spot.place }
        guard let name = angle.favours ?? people.keys.min(), let face = people[name]?.eyes, let there = world.floor[who] else { return wanted.position }
        let ground = world.floor.ground, other = people.first { $0.key != name }?.value.eyes, off = SIMD2(wanted.position.x - face.x, wanted.position.z - face.z)
        func side(_ p: SIMD3<Float>) -> Float {
            guard let other else { return 1 }
            let line = SIMD2(other.x - face.x, other.z - face.z), way = SIMD2(p.x - face.x, p.z - face.z)
            return line.x * way.y - line.y * way.x
        }
        let mine = side(wanted.position)
        var found: [(place: SIMD3<Float>, feet: SIMD2<Float>, cost: Float)] = []
        for scale in [Float(1), 0.85, 1.15, 0.7, 0.55] {
            for turn in [Float(0), 0.18, -0.18, 0.36, -0.36, 0.55, -0.55, 0.75, -0.75, 1, -1, 1.3, -1.3] {
                let c = cos(turn), n = sin(turn), way = SIMD2(off.x * c - off.y * n, off.x * n + off.y * c) * scale
                guard simd_length(way) > 0.85 else { continue }
                var camera = wanted
                camera.support = .handheld
                camera.position = SIMD3(face.x + way.x, wanted.position.y, face.z + way.y)
                camera.aim(at: face)
                let feet = CameraMount(camera).post(over: ground.height(at: SIMD2(camera.position.x, camera.position.z))).place
                let lens = SIMD2(camera.position.x, camera.position.z)
                guard world.isOpen(feet) else { continue }
                var cost: Float = abs(turn) + abs(log(scale)) * 1.2
                if AutoCrew.isBlocked(from: camera.position, to: face, world.manifest) { cost += 3 }
                // Behind the wall of the set there is room, and nothing to see, and nobody holds a camera through it. Rather the other side of the line than that.
                if ground.sight(from: lens, to: SIMD2(face.x, face.z), margin: 0) < 1 { cost += 4 }
                if ground.sight(from: feet, to: lens, margin: 0) < 1 { cost += 4 }
                if side(camera.position) * mine < 0 { cost += 2.5 }
                // Where it is already is better than another place that is just as good, as long as nobody walks.
                if settled > 0.5, let spot { cost += min(1, simd_distance(spot.place, camera.position)) * 0.4 }
                if let other {
                    // A shoulder at the edge of the picture is wanted. A head in the middle of it is not.
                    let gap = SIMD2(other.x - camera.position.x, other.z - camera.position.z), long = simd_length(way), along = simd_dot(gap, -way) / long, beside = abs(gap.x * way.y - gap.y * way.x) / long
                    if simd_length(gap) < 0.42 { cost += 2 }
                    if along > 0, along < long, beside < 0.13 { cost += 2 }
                }
                found.append((camera.position, feet, cost))
            }
        }
        let best = found.sorted { $0.cost < $1.cost }.prefix(8).first { world.reaches($0.feet, from: there.place) }?.place ?? spot?.place ?? wanted.position
        spot = (wanted.position, best)
        return best
    }

    /// While somebody walks, whoever has the camera stays, unless they come too near or get away.
    private func hold(_ world: FloorWorld, _ wanted: CameraState, _ people: People) -> SIMD3<Float> {
        var here = world.camera.position
        here.y = wanted.position.y
        guard let name = angle.favours ?? people.keys.min(), let face = people[name] else { return here }
        let gap = SIMD3(here.x - face.eyes.x, 0, here.z - face.eyes.z), far = simd_length(gap), usual = max(1, simd_length(SIMD3(wanted.position.x - face.eyes.x, 0, wanted.position.z - face.eyes.z)))
        let near = min(max(far, 1.05), usual * 1.4)
        guard far > 0.01, near != far else { return here }
        return SIMD3(face.eyes.x, here.y, face.eyes.z) + gap / far * near
    }

    /// It ends on its legs, and not on a shoulder.
    private var isOnLegs: Bool { post != nil && !isCarried }

    /// The camera stands where it is wanted, or nearly.
    func isThere(_ world: FloorWorld, stock: CameraState, people: People) -> Bool {
        if isOnRails { return world.camera.support == .dolly }
        let goal = post == nil ? spot?.place ?? .zero : wanted(world, stock: stock, people: people).position, gap = SIMD2(goal.x - world.camera.position.x, goal.z - world.camera.position.z)
        return simd_length(gap) < 0.3 && (world.camera.support == .sticks) == isOnLegs
    }
}

extension FloorWorld {
    /// The camera on its legs, pushed about a little and turned on its head.
    mutating func glide(_ dt: Float, to wanted: CameraState) {
        let gap = wanted.position - camera.position, far = simd_length(gap), share = 1 - exp(-dt * 1.8)
        if far > 1e-4 { camera.position += gap / far * min(far * share, 1.1 * dt) }
        turn(dt, to: wanted, haste: 2.3)
    }

    fileprivate mutating func turn(_ dt: Float, to wanted: CameraState, haste: Float) {
        let share = 1 - exp(-dt * haste)
        camera.yaw += Walker.difference(camera.yaw, wanted.yaw) * share
        camera.pitch += (wanted.pitch - camera.pitch) * share
    }

    /// The camera on somebody's shoulder. They take it off its legs, go where it is wanted, and put it down there if it is to stand.
    mutating func carry(camera who: String, _ dt: Float, to wanted: CameraState, isSettingDown: Bool) {
        guard let there = floor[who] else { return }
        let ground = floor.ground.height(at: there.place)
        if camera.support != .handheld {
            // First one has to get there.
            let post = CameraMount(camera).post(over: ground), far = simd_distance(there.place, post.place)
            guard far < 0.4 else {
                operated = nil
                if time >= attended {
                    attended = time + 0.4
                    floor.command(who, [.go(post.place, pace: 0.8), .face(post.facing)])
                }
                return
            }
            camera.support = .handheld
            attended = 0
        }
        var goal = wanted
        goal.support = .handheld
        if isSettingDown {
            let gap = SIMD2(wanted.position.x - camera.position.x, wanted.position.z - camera.position.z)
            if simd_length(gap) < 0.3 {
                camera.support = .sticks
                return
            }
        }
        let post = CameraMount(goal).post(over: ground), far = simd_distance(there.place, post.place), isTravelling = far > 1.3 && !isRolling
        if isTravelling {
            if time >= attended {
                attended = time + 0.4
                floor.command(who, [.go(post.place, pace: 0.85), .face(post.facing)])
            }
            // On the way it looks where they go.
            goal.yaw = there.walker.facing - .pi
            goal.pitch = 0
        } else {
            // A long way sideways goes round whatever stands there.
            if far > 0.9, time >= attended {
                attended = time + 0.35
                corner = floor.nextCorner(who, to: post.place)
            }
            floor.command(who, [.shift(far > 0.9 ? corner ?? post.place : post.place, facing: CameraMount(camera).post(over: ground).facing)])
        }
        turn(dt, to: goal, haste: isTravelling ? 5 : 7)
        rest(camera: who, dt, height: wanted.position.y)
        grip(who)
    }

    /// The lens goes with the shoulder that it lies on.
    mutating func rest(camera who: String, _ dt: Float, height: Float) {
        guard let there = floor[who] else { return }
        operated = who
        let mount = CameraMount(camera), post = mount.post(over: floor.ground.height(at: there.place)).place, off = there.place - post, share = 1 - exp(-dt * 16)
        camera.position.x += off.x * share
        camera.position.z += off.y * share
        camera.position.y += (height - camera.position.y) * (1 - exp(-dt * 3))
    }

    /// Both hands on it, wherever it goes.
    mutating func grip(_ who: String) {
        guard let there = floor[who] else { return }
        let back = simd_quatf(angle: -there.walker.facing, axis: SIMD3(0, 1, 0)), mount = CameraMount(camera), grips = mount.grips, handles = mount.handles
        let left = back.act(grips.left - there.walker.position), right = back.act(grips.right - there.walker.position)
        floor.now(who, [.grasp(.left, left, along: handles.left.map(back.act)), .grasp(.right, right, along: back.act(handles.right))])
    }

    /// The camera on its dolly, and whoever operates rides behind it with both hands on it.
    mutating func roll(_ dt: Float, camera who: String, height: Float) {
        guard let rails else { return }
        (camera.support, operated) = (.dolly, who)
        camera.position = rails.lens(height: height, camera)
        let post = CameraMount(camera).post(over: rails.start.y + Rails.deck)
        floor.ride(who, to: SIMD3(post.place.x, rails.start.y + Rails.deck, post.place.y), facing: post.facing, dt: dt)
        grip(who)
    }

    /// Whoever operates stands behind the camera on its legs, and keeps both hands on it. Nobody, and it stands there alone.
    mutating func follow(camera who: String?) {
        if operated != who, let before = operated { floor.now(before, [.grasp(.left, nil), .grasp(.right, nil)]) }
        operated = who
        guard hasCamera, let who, let there = floor[who] else { return }
        let post = CameraMount(camera).post(over: floor.ground.height(at: SIMD2(camera.position.x, camera.position.z))), far = simd_distance(there.place, post.place)
        if time >= attended, there.isIdle || far > 1 {
            attended = time + 0.4
            if far > 0.25 { floor.command(who, [.go(post.place, pace: min(0.8, 0.4 + far)), .face(post.facing)]) } else if abs(Walker.difference(there.walker.facing, post.facing)) > 0.25 { floor.command(who, [.face(post.facing)]) }
        }
        if far < 0.4 { grip(who) }
    }
}

/// A microphone on a pole, and whoever holds it up.
public struct Boom: Hashable, Sendable {
    public var holder: String
    public var tip: SIMD3<Float>
    /// What it points at.
    public var target: SIMD3<Float>
    /// The end of the pole behind the hands. Whoever holds it knows.
    public internal(set) var end: SIMD3<Float>?

    public init(holder: String, tip: SIMD3<Float>, target: SIMD3<Float>) { (self.holder, self.tip, self.target) = (holder, tip, target) }
}

extension FloorWorld {
    /// Arms up: both hands go to the pole over the head.
    mutating func raise() {
        guard var pole = boom, let person = floor[pole.holder] else { return }
        let feet = person.walker.position, over = feet + SIMD3(0, 1.94, 0), way = simd_normalize(pole.tip - over)
        pole.end = over - way * 0.62
        boom = pole
        let back = simd_quatf(angle: -person.walker.facing, axis: SIMD3(0, 1, 0))
        // The hand that is nearer to the microphone is on the side of the pole.
        let front = back.act(over + way * 0.26 - feet), rear = back.act(over - way * 0.3 - feet), isLeft = back.act(way).x > 0
        floor.now(pole.holder, [.grasp(isLeft ? .left : .right, front, along: back.act(way)), .grasp(isLeft ? .right : .left, rear, along: back.act(way))])
    }

    mutating func lower() {
        guard let pole = boom else { return }
        boom = nil
        floor.now(pole.holder, [.grasp(.left, nil), .grasp(.right, nil)])
    }
}

/// Leo with his pole: over whoever speaks, as near as the frame allows.
struct Booming: Sendable {
    /// How far from the hands the microphone can be, in metres.
    static let pole: Float = 4.9
    let who: String
    /// His arms are tired, and the microphone hangs in the picture.
    var isTired = false
    private var tip: SIMD3<Float>?
    /// When he last looked where the edge of the picture is.
    private var looked = 0.0

    init(_ who: String = "leo") { self.who = who }

    /// Finds a place beside the picture from which the pole reaches everybody, and goes there.
    func stand(_ world: inout FloorWorld, over people: [SIMD3<Float>]) {
        guard let there = world.floor[who], !people.isEmpty else { return }
        let middle = people.reduce(.zero, +) / Float(people.count), centre = SIMD2(middle.x, middle.z), frame = FilmFrame(world.camera)
        var spots: [(place: SIMD2<Float>, reach: Float)] = [], places: [(place: SIMD2<Float>, miss: Float)] = [], isTooWide = true
        for reach in [Float(1.9), 2.3, 2.7, 3.2, 3.8, 4.4] {
            for step in 0 ..< 24 {
                let angle = Float(step) / 24 * 2 * .pi, place = centre + SIMD2(sin(angle), cos(angle)) * reach
                if world.floor.ground.isFree(place, radius: 0.3) { spots.append((place, reach)) }
            }
        }
        // A place behind a wall may be near by, and yet the way to it leads through the picture.
        let ways = world.floor.ground.walks(from: there.place, to: spots.map(\.place)), later = world.sweep
        for (spot, way) in zip(spots, ways) {
            if let way {
                let (place, reach) = spot
                var miss = way * 0.3 + abs(reach - 2.1)
                let isSeen = world.sees(place, frame, margin: 0.1), isSeenLater = later.contains { world.sees(place, $0, margin: 0.05) }
                if !isSeen, !isSeenLater { isTooWide = false }
                // Where the picture will go later is only the second best place.
                miss += (isSeen ? 9 : 0) + (isSeenLater ? 3 : 0)
                // Nobody walks through the picture to get to a better place.
                if world.isRolling {
                    for share in [Float(0.2), 0.4, 0.6, 0.85] where world.sees(there.place + (place - there.place) * share, frame, margin: 0.03) { miss += 1.8 }
                }
                for person in people where simd_distance(SIMD2(person.x, person.z), place) < 1 { miss += 2 }
                if simd_distance(place, SIMD2(world.camera.position.x, world.camera.position.z)) < 0.9 { miss += 2 }
                places.append((place, miss))
            }
        }
        places.sort { $0.miss < $1.miss }
        guard var best = places.first else { return }
        // The best place is no use to him when the camera stands in the only way to it.
        var refused: [SIMD2<Float>] = []
        for one in places where !refused.contains(where: { simd_distance($0, one.place) < 0.8 }) {
            if world.floor.hasWay(who, to: one.place) { best = one; break }
            refused.append(one.place)
            if refused.count == 6 { break }
        }
        // Too wide for a pole, or a picture that turns to every side: everybody wears a wire, and he waits where this shot never looks.
        if isTooWide, let place = world.wayOut(from: there.place, [frame] + later) ?? world.wayOut(from: there.place, [frame]) { best.place = place }
        let facing = Walker.angle(from: best.place, to: centre)
        // With the pole up he goes sideways and keeps his eyes on the scene.
        let isBeside = simd_distance(best.place, there.place) < 2.4 && world.floor.ground.isClear(from: there.place, to: best.place)
        world.floor.command(who, tip != nil && isBeside ? [.shift(best.place, facing: facing), .go(best.place, pace: 0.6), .face(facing)] : [.go(best.place, pace: 0.85), .face(facing)])
    }

    /// How low the microphone may come over a face before the lens sees it.
    static func height(over mouth: SIMD3<Float>, _ camera: CameraState) -> Float {
        let view = CameraGeometry(camera)
        var up: Float = 0.38
        while up < 1.15 {
            guard let seen = view.project(mouth + SIMD3(0, up - 0.17, 0))?.frame, (0 ... 1).contains(seen.x), seen.y > -0.04 else { return up }
            up += 0.04
        }
        return up
    }

    /// The highest place at which the lens does see it.
    static func height(in camera: CameraState, over mouth: SIMD3<Float>) -> Float {
        let view = CameraGeometry(camera)
        var up: Float = 1.4
        while up > 0.12 {
            if let seen = view.project(mouth + SIMD3(0, up, 0))?.frame, seen.y > 0.11 { return up }
            up -= 0.03
        }
        return up
    }

    mutating func step(_ dt: Float, _ world: inout FloorWorld, on speaker: String) {
        guard let there = world.floor[who], tip != nil || there.walker.speed < 0.3, let face = world.people[speaker] else { return }
        // The picture has moved on, and now he is in it.
        if world.time >= looked {
            looked = world.time + 0.4
            if there.isIdle, world.sees(there.place, FilmFrame(world.camera), margin: 0.03) {
                looked = world.time + 1.2
                stand(&world, over: world.inScene.compactMap { world.people[$0]?.mouth })
            }
        }
        // No pole is longer than that.
        guard simd_distance(there.place, SIMD2(face.mouth.x, face.mouth.z)) < Self.pole else {
            if world.boom != nil { world.lower() }
            tip = nil
            return
        }
        // A hand in front of the mouth and over it.
        let front = face.mouth + face.facing * 0.22, up = isTired ? Self.height(in: world.camera, over: front) : Self.height(over: front, world.camera)
        let wanted = front + SIMD3(0, up, 0)
        let old = tip ?? wanted + SIMD3(0, 0.4, 0), share = 1 - exp(-dt * 3.2)
        let new = old + (wanted - old) * share
        tip = new
        world.boom = Boom(holder: who, tip: new, target: face.mouth)
        world.raise()
    }
}
