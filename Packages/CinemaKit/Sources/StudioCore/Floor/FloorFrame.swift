import FilmScience
import Foundation
import simd
import StageModel

/// What a camera has in its picture.
struct FilmFrame: Sendable {
    let camera: CameraState
    let view: CameraGeometry

    init(_ camera: CameraState) { (self.camera, view) = (camera, CameraGeometry(camera)) }
}

/// What the film camera sees besides the scene: whoever of the crew stands in its way, and where they go instead.
extension FloorWorld {
    /// Whether a camera sees any of somebody who stands there.
    func sees(_ place: SIMD2<Float>, _ frame: FilmFrame, margin: Double = 0) -> Bool {
        let lens = frame.camera.position, gap = SIMD2(place.x - lens.x, place.y - lens.z), far = simd_length(gap)
        guard far > 0.05 else { return false }
        // Where the fourth wall belongs, the film has a wall. Nobody behind it is in the picture.
        if let hall = manifest.hall, place.y > hall.roomHigh.z, looksOut(frame.camera) { return false }
        let across = SIMD2(-gap.y, gap.x) / far * 0.24, range = -margin ... 1 + margin
        for side in [Float(0), 1, -1] {
            for height in [Float(0.35), 1, 1.5, 1.72] {
                guard let seen = frame.view.project(over(place + across * side, height)) else { continue }
                if range.contains(seen.frame.x), range.contains(seen.frame.y) { return true }
            }
        }
        return false
    }

    /// The picture as it is, and before the first word every picture that this shot will be.
    func frames(isWholeShot: Bool) -> [FilmFrame] { [FilmFrame(camera)] + (isWholeShot ? sweep : []) }

    /// Every picture that this shot will be, and what the lens passes when it turns from one to the next.
    var sweep: [FilmFrame] {
        // It goes to and fro between two faces, and the way is the same every time.
        func isSame(_ a: CameraState, _ b: CameraState) -> Bool {
            let turn: Float = (a.yaw - b.yaw).remainder(dividingBy: 2 * .pi), way: Float = simd_distance(a.position, b.position)
            return abs(turn) < 0.05 && way < 0.15 && a.focalLength == b.focalLength
        }
        var out = Array(shot.prefix(1))
        for (from, to) in zip(shot, shot.dropFirst()) {
            let turn: Float = (to.camera.yaw - from.camera.yaw).remainder(dividingBy: 2 * .pi), way: Float = simd_distance(from.camera.position, to.camera.position)
            // A lens that turns passes something new with every few degrees, and one that travels with every step.
            let steps = Int(max(abs(turn) / 0.22, way / 0.45)) + 1
            for step in 1 ... steps {
                let share = Float(step) / Float(steps)
                var camera = step == steps ? to.camera : from.camera
                camera.yaw = from.camera.yaw + turn * share
                camera.pitch = from.camera.pitch + (to.camera.pitch - from.camera.pitch) * share
                camera.position = from.camera.position + (to.camera.position - from.camera.position) * share
                if !out.contains(where: { isSame($0.camera, camera) }) { out.append(FilmFrame(camera)) }
            }
        }
        // Nobody knows beforehand to which side a head will turn, and the operator leaves room there. So a lens that pans goes a little further than the marks say.
        if let first = out.first, out.count > 1 {
            let turns = out.map { ($0.camera.yaw - first.camera.yaw).remainder(dividingBy: 2 * .pi) }, least = turns.min() ?? 0, most = turns.max() ?? 0
            if most - least > 0.1 {
                for (at, more) in [(least, Float(-0.2)), (most, 0.2)] {
                    guard var camera = zip(out, turns).first(where: { $0.1 == at })?.0.camera else { continue }
                    camera.yaw += more
                    out.append(FilmFrame(camera))
                }
            }
        }
        return out
    }

    /// Whoever of the crew is in the picture right now.
    public var intruders: [String] {
        let frame = FilmFrame(camera)
        return floor.people.filter { !inScene.contains($0.id) && sees($0.place, frame) }.map(\.id)
    }

    /// The nearest place outside the picture where somebody has room to stand and does not stand on anybody's toes.
    func wayOut(from here: SIMD2<Float>, _ frames: [FilmFrame], taken: [SIMD2<Float>] = []) -> SIMD2<Float>? {
        var found: [(place: SIMD2<Float>, cost: Float)] = []
        // In a narrow street the way out may lead past the camera, so it can be long.
        for reach in (1 ... 14).map({ Float($0) * 0.45 }) + (7 ... 16).map({ Float($0) }) {
            if reach > 6.5, !found.isEmpty { break }
            // From the far end of an alley the only free places are a narrow slit away.
            let turns = reach > 6.5 ? 90 : 20
            for step in 0 ..< turns {
                let angle = Float(step) / Float(turns) * 2 * .pi, place = here + SIMD2(sin(angle), cos(angle)) * reach
                guard floor.ground.isFree(place, radius: 0.3), !frames.contains(where: { sees(place, $0, margin: 0.14) }), !taken.contains(where: { simd_distance($0, place) < 0.6 }) else { continue }
                // Not where the scene is played either, even if this picture does not show it.
                let crowd = inScene.compactMap { floor[$0].map { simd_distance($0.place, place) } }.min() ?? 9
                let beside = simd_distance(place, SIMD2(camera.position.x, camera.position.z))
                // Right at the edge the first turn of the camera finds them again.
                let edge: Float = frames.contains { sees(place, $0, margin: 0.4) } ? 1.3 : 0
                found.append((place, reach + max(0, 1.6 - crowd) * 3 + max(0, 1 - beside) * 4 + edge))
            }
        }
        found.sort { $0.cost < $1.cost }
        guard let first = found.first else { return nil }
        // Behind a wall is near only for a bird: what counts is the way on foot.
        if walk(to: first.place, from: here)?.count == 1 { return first.place }
        let steps = walks(to: found.map(\.place), from: here)
        var best: (place: SIMD2<Float>, cost: Float)?
        for (spot, long) in zip(found, steps) {
            guard let long else { continue }
            let cost: Float = spot.cost + max(0, long - simd_distance(here, spot.place))
            if cost < (best?.cost ?? .infinity) { best = (spot.place, cost) }
        }
        return best?.place
    }

    /// Whoever of the crew is in the picture goes out of it by the shortest way. It is what people on a set do, and nobody has to say it.
    mutating func clearFrame(but busy: Set<String>, isWholeShot: Bool) {
        guard time >= cleared else { return }
        cleared = time + 0.6
        let frames = frames(isWholeShot: isWholeShot), scene = inScene.compactMap { floor[$0]?.place }
        let middle = scene.isEmpty ? place : scene.reduce(.zero, +) / Float(scene.count)
        var taken = floor.people.map(\.place)
        for person in floor.people where !busy.contains(person.id) && person.id != Self.player && !inScene.contains(person.id) && person.isIdle && frames.contains(where: { sees(person.place, $0, margin: 0.05) }) {
            guard let place = wayOut(from: person.place, frames, taken: taken) ?? wayOut(from: person.place, [frames[0]], taken: taken) else { continue }
            taken.append(place)
            stoodAside.insert(person.id)
            floor.command(person.id, [.go(place, pace: 1), .face(Walker.angle(from: place, to: middle))])
        }
    }

    private static let excuses = ["Excuse me, please.", "Mind your back!", "Coming through."]

    /// The player stands in the way of somebody who carries something. They say so, and whoever does not move by themselves
    /// is taken by the shoulders and put a step to the side.
    mutating func stepAside(for person: String, to place: SIMD2<Float>) {
        guard let there = floor[person], player?.isIdle == true, simd_length(lead.go) < 0.1 else { return }
        if !floor.isSpeaking(person) { floor.now(person, [.say(pick(Self.excuses).said, .warm)]) }
        let way = place - there.place, along = way / max(simd_length(way), 0.01)
        var best: (place: SIMD2<Float>, cost: Float)?
        for ring in [Float(0.9), 1.3, 1.8] {
            for step in 0 ..< 16 {
                let angle = Float(step) / 16 * 2 * .pi, free = self.place + SIMD2(sin(angle), cos(angle)) * ring, off = free - there.place
                guard isClear(free), reaches(free) else { continue }
                // Beside the way that they take, and not further along on it.
                let beside = abs(off.x * along.y - off.y * along.x), ahead = simd_dot(off, along)
                let cost: Float = ring + (ahead > -0.4 ? max(0, 0.85 - beside) * 6 : 0) + max(0, 0.9 - simd_distance(free, place)) * 4
                if cost < best?.cost ?? .infinity { best = (free, cost) }
            }
        }
        guard let free = best?.place else { return }
        floor.command(Self.player, [.go(free, pace: 0.8), .face(Walker.angle(from: free, to: there.place))])
    }

    /// A narrow street with people in it: whoever stands before a player who wants to pass, and does not get on, makes room for
    /// them, and goes back when they are gone. In a take nobody moves for anybody.
    mutating func makeRoom() {
        guard !isRolling else { stuck = nil; return }
        goBack()
        guard wantsToWalk else { stuck = nil; return }
        let since: Double = stuck ?? time
        stuck = since
        guard time - since > 0.5, time >= gaveWay else { return }
        let before = stoodAside
        var busy: Set<String> = []
        if let operated { busy.insert(operated) }
        giveWay(at: place, but: busy, within: 1)
        madeRoom.formUnion(stoodAside.subtracting(before))
    }

    /// The player has a hand on the stick, or a way to go, and stands on the spot all the same.
    private var wantsToWalk: Bool {
        guard let me = player, !me.walker.isBusy else { return false }
        let speed: Float = me.walker.speed, push: Float = simd_length(lead.go)
        guard speed < 0.2 else { return false }
        return push > 0.3 || floor.destination(Self.player) != nil
    }

    /// Whoever has made room goes back when the player is gone.
    private mutating func goBack() {
        for name in madeRoom {
            guard let there = floor[name], there.isIdle, let home = there.home else { continue }
            let far: Float = simd_distance(home.place, place)
            guard far > 1.7 else { continue }
            madeRoom.remove(name)
            stoodAside.remove(name)
            floor.sendHome(name)
        }
    }

    /// Whoever stands in the way of somebody with something heavy takes two steps aside. Nobody has to ask.
    mutating func giveWay(at place: SIMD2<Float>, but busy: Set<String> = [], within reach: Float = 0.75) {
        guard time >= gaveWay else { return }
        gaveWay = time + 0.5
        var taken = floor.people.map(\.place)
        for person in floor.people where person.id != Self.player && !busy.contains(person.id) && !inScene.contains(person.id) && person.isIdle && simd_distance(person.place, place) < reach {
            var best: (place: SIMD2<Float>, cost: Float)?
            for ring in [Float(1.2), 1.6, 2.1] {
                for step in 0 ..< 16 {
                    let angle = Float(step) / 16 * 2 * .pi, spot = place + SIMD2(sin(angle), cos(angle)) * ring
                    guard floor.ground.isFree(spot, radius: 0.3), !taken.contains(where: { simd_distance($0, spot) < 0.6 }) else { continue }
                    let cost = simd_distance(spot, person.place) + (sees(spot, FilmFrame(camera)) ? 2 : 0)
                    if cost < best?.cost ?? .infinity { best = (spot, cost) }
                }
            }
            guard let spot = best?.place else { continue }
            taken.append(spot)
            stoodAside.insert(person.id)
            floor.command(person.id, [.go(spot, pace: 0.9), .face(Walker.angle(from: spot, to: place))])
        }
    }

    /// Everybody who had to leave their place for a take goes back to it.
    mutating func comeBack(but busy: Set<String> = []) {
        for name in stoodAside.sorted() where !busy.contains(name) { floor.sendHome(name) }
        stoodAside = []
    }
}

extension Tracking {
    /// Every picture that this shot will be, from the first beat of the scene to the last.
    func pictures(of script: ScriptScene, world: FloorWorld, stock: CameraState) -> [CameraState] {
        var probe = self
        return Self.stages(of: script, in: world.manifest).map { probe.picture(of: $0, world: world, stock: stock) }
    }

    /// Flags and boards that this picture would show. Somebody takes them away before the camera rolls.
    func inTheWay(_ grip: [GripPiece], script: ScriptScene, world: FloorWorld, stock: CameraState) -> Set<String> {
        let views = pictures(of: script, world: world, stock: stock).map { CameraGeometry($0) }
        let corners = [SIMD3<Float>(0, 0, 0), SIMD3(0.35, 0.35, 0), SIMD3(-0.35, 0.35, 0), SIMD3(0.35, -0.35, 0), SIMD3(-0.35, -0.35, 0), SIMD3(0, 0.35, 0.35), SIMD3(0, -0.35, -0.35)]
        func isSeen(_ piece: GripPiece, _ view: CameraGeometry) -> Bool {
            corners.contains { corner in
                guard let seen = view.project(piece.position + corner)?.frame else { return false }
                return (-0.02 ... 1.02).contains(seen.x) && (-0.02 ... 1.02).contains(seen.y)
            }
        }
        return Set(grip.filter { piece in views.contains { isSeen(piece, $0) } }.map(\.id))
    }
}
