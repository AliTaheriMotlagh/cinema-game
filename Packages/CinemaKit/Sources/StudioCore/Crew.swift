import FilmScience
import Foundation
import StageModel
import simd

public typealias People = [String: Landmarks]

/// A stage with everything the lab needs to finish its picture.
public struct Setup: Codable, Hashable, Sendable {
    public var state: StageState
    public var grade: Grade
    public var key: KeySettings?
    public var plate: String?

    public init(state: StageState, grade: Grade = Grade(look: "neutral"), key: KeySettings? = nil, plate: String? = nil) {
        self.state = state
        self.grade = grade
        self.key = key
        self.plate = plate
    }

    public var camera: CameraState {
        get { state.camera }
        set { state.camera = newValue }
    }
}

/// How an experienced operator finds a frame: pick the size and angle, then nudge until the eyes sit right.
public enum Operator {
    /// Low, and close enough to see the shoes.
    public static func watchFeet(_ camera: inout CameraState, of person: Landmarks) {
        camera.position.y = 0.55
        camera.focalLength = 40
        compose(&camera, on: simd_mix(person.feet, person.hips, SIMD3(repeating: 0.55)), at: SIMD2(0.5, 0.5))
        camera.focusDistance = focusDistance(camera, to: person.hips)
    }

    /// Places the camera so that `heads` head-heights fill the frame. `angle` is in degrees round the actor from the
    /// direction the face points, positive to the actor's left. `raise` is the camera height above the eyes.
    public static func frame(
        _ camera: inout CameraState, on person: Landmarks, heads: Double, angle: Double, raise: Double = 0, eyes: SIMD2<Double> = SIMD2(0.5, 0.36)
    ) {
        let face = Double(simd_distance(person.headTop, person.chin))
        let distance = face * heads / (2 * tan(camera.verticalFieldOfView / 2))
        let round = atan2(Double(person.facing.x), Double(person.facing.z)) + angle * .pi / 180
        place(&camera, on: person, distance: distance, bearing: round, raise: raise, eyes: eyes)
    }

    public static func place(
        _ camera: inout CameraState, on person: Landmarks, distance: Double, bearing: Double, raise: Double, eyes: SIMD2<Double>
    ) {
        let level = max(0.3, (distance * distance - raise * raise).squareRoot())
        camera.position = person.eyes + SIMD3(Float(sin(bearing) * level), Float(raise), Float(cos(bearing) * level))
        camera.position.y = max(0.15, camera.position.y)
        compose(&camera, on: person.eyes, at: eyes)
        camera.focusDistance = focusDistance(camera, to: person.eyes)
    }

    /// Pans and tilts so a point lands at a place in the frame.
    public static func compose(_ camera: inout CameraState, on point: SIMD3<Float>, at place: SIMD2<Double>) {
        camera.roll = 0
        camera.aim(at: point)
        for _ in 0 ..< 6 {
            guard let now = CameraGeometry(camera).project(point)?.frame else { return }
            camera.yaw += Float((place.x - now.x) * camera.horizontalFieldOfView * 0.95)
            camera.pitch += Float((place.y - now.y) * camera.verticalFieldOfView * 0.95)
        }
    }

    public static func focusDistance(_ camera: CameraState, to point: SIMD3<Float>) -> Double {
        max(camera.family.closestFocus, Double(simd_dot(point - camera.position, camera.forward)))
    }
}

/// How a gaffer places and sets a lamp.
public enum Gaffer {
    public static func lux(stops: Double, camera: CameraState) -> Double { .pi * pow(2, stops) / camera.exposure.luminanceScale }

    /// A lamp round an actor. Angles are in degrees from the direction the face points; `stops` is the light it
    /// should give the actor, measured from middle grey.
    public static func lamp(
        _ id: String, _ name: String, _ fixture: String, on person: Landmarks, azimuth: Double, elevation: Double, distance: Double, stops: Double,
        camera: CameraState, kelvin: Double? = nil, diffusion: Diffusion = .none, hasGrid: Bool = false, beam: Double? = nil
    ) -> FilmLight {
        let round = atan2(Double(person.facing.x), Double(person.facing.z)) + azimuth * .pi / 180, up = elevation * .pi / 180
        let offset = SIMD3(Float(sin(round) * cos(up)), Float(sin(up)), Float(cos(round) * cos(up))) * Float(distance)
        var light = FilmLight(
            id: id, name: name, fixture: fixture, position: person.eyes + offset, target: person.eyes, kelvin: kelvin, beam: beam, diffusion: diffusion,
            hasGrid: hasGrid
        )
        let reach = Double(simd_distance(light.facePosition, person.eyes))
        light.dimmer = min(1, max(0.002, lux(stops: stops, camera: camera) / max(light.illuminance(at: reach), 1e-3)))
        return light
    }
}

/// The jobs nobody has taken: a competent crew that lights and covers a scene so a film can always be finished.
public enum AutoCrew {
    public enum Angle: String, Codable, CaseIterable, Sendable {
        case master, overA, overB, closeA, closeB, insert

        public var name: String {
            switch self {
            case .master: "Wide master"
            case .overA: "Over the shoulder, on A"
            case .overB: "Over the shoulder, on B"
            case .closeA: "Close-up on A"
            case .closeB: "Close-up on B"
            case .insert: "Two-shot profile"
            }
        }

        /// The part whose lines this angle favours.
        public var favours: String? {
            switch self {
            case .overA, .closeA: "a"
            case .overB, .closeB: "b"
            default: nil
            }
        }
    }

    /// Stands a camera for an angle. All angles stay on the same side of the line between the actors.
    /// With a `lens` given there is no other one: a wall that stops the camera makes the picture tighter.
    public static func camera(_ angle: Angle, base: CameraState, people: People, manifest: SetManifest?, side: Float? = nil, lens: Double? = nil) -> CameraState {
        // Another sensor or other lenses change neither the place of the camera nor the picture, only the lens on it.
        if lens == nil, base.sensor != SensorFormat.super35.id || base.family != .modern {
            var usual = base
            (usual.sensor, usual.family) = (SensorFormat.super35.id, .modern)
            var c = camera(angle, base: usual, people: people, manifest: manifest, side: side)
            c.refit(sensor: base.sensor, family: base.family)
            return c
        }
        var c = base
        guard let a = people["a"] else { return c }
        guard let b = people["b"] else {
            let heads: Double = switch angle {
            case .master: 9
            case .closeA, .closeB: 1.9
            case .insert: 5.5
            default: 3.4
            }
            c.focalLength = lens ?? (heads < 3 ? 65 : heads < 6 ? 40 : 29)
            Operator.frame(&c, on: a, heads: heads, angle: angle == .insert ? 70 : 28, raise: 0)
            return keepInside(c, manifest, lens: lens)
        }
        let middle = (a.eyes + b.eyes) / 2, outward = across(a, b) * (side ?? self.side(a, b, manifest))
        let line = Double(simd_distance(SIMD2(a.eyes.x, a.eyes.z), SIMD2(b.eyes.x, b.eyes.z)))
        switch angle {
        case .master, .insert:
            let isWide = angle == .master
            c.focalLength = lens ?? (isWide ? 28 : 50)
            let distance = Float(max((line + (isWide ? 2.2 : 1.1)) / (2 * tan(c.horizontalFieldOfView / 2)), 1.6))
            // Swing round until the room is deep enough, but never across the line.
            var best = SIMD3<Float>.zero, bestMiss = Float.infinity
            for degrees in [0.0, 12, -12, 24, -24, 36, -36, 48, -48, 58, -58] {
                let way = simd_quatf(angle: Float(degrees * .pi / 180), axis: SIMD3(0, 1, 0)).act(outward)
                let place = middle + way * distance + SIMD3(0, isWide ? 0.05 : -0.02, 0)
                let miss = simd_distance(place, inside(place, manifest)) + Float(abs(degrees)) * 0.004 + Float([a, b].count { isBlocked(from: inside(place, manifest), to: $0.eyes, manifest) }) * 1.5
                if miss < bestMiss { (best, bestMiss) = (place, miss) }
            }
            stand(&c, at: best, target: middle, manifest, lens: lens)
            Operator.compose(&c, on: middle, at: SIMD2(0.5, isWide ? 0.34 : 0.4))
            c.focusDistance = Operator.focusDistance(c, to: middle)
        case .overA, .overB, .closeA, .closeB:
            let (face, back) = angle == .overA || angle == .closeA ? (a, b) : (b, a)
            let away = simd_normalize(SIMD3(back.eyes.x - face.eyes.x, 0, back.eyes.z - face.eyes.z))
            let isOver = angle == .overA || angle == .overB
            let place: SIMD3<Float>
            if isOver {
                c.focalLength = lens ?? 50
                let near = max(0.35, Double(simd_dot(inside(back.eyes + away * 0.75 + outward * 0.42, manifest) - back.eyes, away)))
                let step = shoulderStep(near: near, line: line, view: c.horizontalFieldOfView)
                place = back.eyes + away * Float(near) + outward * Float(step) + SIMD3(0, 0.06, 0)
            } else {
                c.focalLength = lens ?? 75
                let height = Double(simd_distance(face.headTop, face.chin))
                place = face.eyes + simd_normalize(away * 0.86 + outward * 0.5) * Float(height * 2.1 / (2 * tan(c.verticalFieldOfView / 2)))
            }
            stand(&c, at: place, target: face.eyes, manifest, lens: lens)
            // Looking room: the partner stands on the far side of the lens from the open side, so leave space there.
            var aimed = c
            aimed.aim(at: face.eyes)
            let looksRight = simd_dot(outward, aimed.orientation.act(SIMD3<Float>(1, 0, 0))) < 0
            Operator.compose(&c, on: face.eyes, at: SIMD2(looksRight ? 0.38 : 0.62, isOver ? 0.36 : 0.38))
            // A wall behind the shoulder has pushed the camera aside: a shorter lens gets the shoulder back into the picture.
            while isOver, lens == nil, c.focalLength > 30, let x = CameraGeometry(c).project(back.eyes)?.frame.x, x < -0.12 || x > 1.12 {
                c.focalLength -= 2
                Operator.compose(&c, on: face.eyes, at: SIMD2(looksRight ? 0.38 : 0.62, 0.36))
            }
            c.focusDistance = Operator.focusDistance(c, to: face.eyes)
        }
        return c
    }

    /// How far to step aside behind somebody so that half their head stays at the edge of the picture. The further apart two
    /// people stand, the smaller the step.
    static func shoulderStep(near: Double, line: Double, view: Double) -> Double {
        var low = 0.05, high = 0.7
        for _ in 0 ..< 20 {
            let step = (low + high) / 2, between = atan2(step, near) - atan2(step, near + line)
            if between < view * 0.6 { low = step } else { high = step }
        }
        return (low + high) / 2
    }

    /// Straight out from the line between two people.
    static func across(_ a: Landmarks, _ b: Landmarks) -> SIMD3<Float> {
        let line = simd_normalize(SIMD3(b.eyes.x - a.eyes.x, 0, b.eyes.z - a.eyes.z))
        return SIMD3(-line.z, 0, line.x)
    }

    /// The side of the line that the crew works from, +1 or −1 along `across`: the one with more room.
    static func side(_ a: Landmarks, _ b: Landmarks, _ manifest: SetManifest?) -> Float {
        let out = across(a, b), middle = (a.eyes + b.eyes) / 2
        // With equal room, keep the side the set was built to be seen from.
        let usual: Float = simd_dot(out, SIMD3(-middle.x, 0, 5.5 - middle.z)) < 0 ? -1 : 1
        guard let manifest else { return usual }
        func room(_ way: SIMD3<Float>) -> Float {
            var reach: Float = 0
            for degrees in stride(from: -48.0, through: 48, by: 12) {
                let turned = simd_quatf(angle: Float(degrees * .pi / 180), axis: SIMD3(0, 1, 0)).act(way)
                var d: Float = 0
                while d < 9, simd_distance(inside(middle + turned * d, manifest), middle + turned * d) < 0.01 { d += 0.2 }
                reach = max(reach, d)
            }
            return reach
        }
        let one = room(out), other = room(-out)
        return abs(one - other) < 0.8 ? usual : one > other ? 1 : -1
    }

    /// Whether a prop stands between the lens and a face.
    static func isBlocked(from: SIMD3<Float>, to: SIMD3<Float>, _ manifest: SetManifest?, seeing: Set<String> = []) -> Bool {
        guard let manifest else { return false }
        return manifest.instances.contains { instance in
            let mesh = manifest.meshes[instance.mesh], size = mesh.high - mesh.low, t = instance.transform
            guard size.max() < 7, t.count == 16, !seeing.contains(instance.item) else { return false }
            let matrix = simd_float4x4(SIMD4(t[0], t[1], t[2], t[3]), SIMD4(t[4], t[5], t[6], t[7]), SIMD4(t[8], t[9], t[10], t[11]), SIMD4(t[12], t[13], t[14], t[15]))
            let back = matrix.inverse, p = back * SIMD4(from, 1), q = back * SIMD4(to, 1)
            let start = SIMD3(p.x, p.y, p.z), way = SIMD3(q.x, q.y, q.z) - start
            let t1 = (mesh.low - start) / way, t2 = (mesh.high - start) / way
            let enter = simd_min(t1, t2).max(), leave = simd_max(t1, t2).min()
            return enter < leave && leave > 0 && enter < 0.95
        }
    }

    /// Nearest place a camera fits, for whoever stands one from another file.
    static func fitted(_ place: SIMD3<Float>, _ manifest: SetManifest?) -> SIMD3<Float> { inside(place, manifest) }

    /// Nearest place a camera fits, clear of the walls.
    private static func inside(_ place: SIMD3<Float>, _ manifest: SetManifest?) -> SIMD3<Float> {
        guard let m = manifest else { return place }
        let gap = SIMD3<Float>(0.35, 0.1, 0.35)
        return simd_clamp(place, m.low + gap, m.high - gap)
    }

    /// Stands the camera, and fits a shorter lens when a wall stops it early.
    private static func stand(_ c: inout CameraState, at place: SIMD3<Float>, target: SIMD3<Float>, _ manifest: SetManifest?, lens: Double?) {
        c.position = inside(place, manifest)
        guard lens == nil else { return }
        let wanted = Double(simd_distance(place, target)), got = Double(simd_distance(c.position, target))
        if got < wanted * 0.97 { c.focalLength = max(18, c.focalLength * got / wanted) }
    }

    private static func keepInside(_ camera: CameraState, _ manifest: SetManifest?, lens: Double?) -> CameraState {
        guard let m = manifest else { return camera }
        var c = camera
        let target = c.position + c.forward * Float(c.focusDistance), eyes = CameraGeometry(c).project(target)?.frame ?? SIMD2(0.5, 0.5)
        guard simd_distance(inside(c.position, m), c.position) > 0.01 else { return c }
        stand(&c, at: c.position, target: target, m, lens: lens)
        Operator.compose(&c, on: target, at: eyes)
        c.focusDistance = max(c.family.closestFocus, Double(simd_distance(c.position, target)))
        return c
    }

    public enum Mood: String, Codable, CaseIterable, Sendable {
        case night, day, tense, warm

        public var name: String { rawValue.capitalized }
    }

    /// What the key gives a face, measured from middle grey.
    static func keyStops(_ mood: Mood, isSimple: Bool = false) -> Double { isSimple ? -0.9 : mood == .tense ? -0.4 : 0.1 }

    /// Key, fill and back light for two people, chosen by mood and set to the camera's stop. A film that will be shot outside
    /// this game is `isFrugal`: every lamp has to be rented and carried. Whoever is `turned` gets the key from the other side, because on this one a wall stands in its way.
    public static func light(_ state: inout StageState, people: People, manifest: SetManifest, mood: Mood, isDaylit: Bool = false, isFrugal: Bool = false, front film: SIMD3<Float>? = nil, turned: Set<String> = []) {
        guard let a = people["a"] ?? people.values.first else { return }
        let camera = state.camera
        let ratio: Double = switch mood {
        case .night: -2.6
        case .day: -1
        case .tense: -3.4
        case .warm: -1.4
        }
        // Lamps that stand beside a window have its colour, or nearly.
        // Where nothing but flames give light, the lamps burn warmer too, or one face would be orange and the other one blue.
        let isCandlelit = !manifest.isExterior && !manifest.practicals.isEmpty && manifest.practicals.allSatisfy { !$0.isWindow && $0.kelvin < 2500 }
        let kelvin: Double = isCandlelit ? 3200 : mood == .day ? 5600 : isDaylit ? 5000 : mood == .warm ? 3000 : 3400
        var lights: [FilmLight] = []
        let middle = people["b"].map { (a.eyes + $0.eyes) / 2 } ?? a.eyes
        let toRoom = (manifest.low + manifest.high) / 2 - middle
        let front = film ?? people["b"].map { across(a, $0) * side(a, $0, manifest) } ?? simd_normalize(SIMD3(toRoom.x, 0, toRoom.z + 0.6))
        // On a stage the truck is full. For somebody's flat with a fuse and a staircase, the smallest lamp that is enough comes along.
        func smallest(_ fixtures: [String], or usual: String, _ lamp: (String) -> FilmLight) -> FilmLight {
            guard isFrugal else { return lamp(usual) }
            let tried = fixtures.map(lamp)
            return tried.first { $0.dimmer < 0.98 } ?? tried[tried.count - 1]
        }
        // Beside a window two people need a soft lamp each, on the side the window forgets. Walls and ceiling do the rest.
        let isSimple = isFrugal && isDaylit
        for (id, person) in people.sorted(by: { $0.key < $1.key }).prefix(2) {
            // Light each face from the far side, so the camera sees the shadow side.
            let cross = simd_cross(person.facing, front).y
            let side: Double = (cross > 0) == turned.contains(id) ? 1 : -1
            var key = smallest(["panel", "softbox"], or: "panel") {
                Gaffer.lamp(
                    "auto.key.\(id)", "Key \(id.uppercased())", $0, on: person, azimuth: 42 * side, elevation: 32, distance: 1.9, stops: keyStops(mood, isSimple: isSimple),
                    camera: camera, kelvin: kelvin, hasGrid: true
                )
            }
            key.position = simd_clamp(key.position, manifest.low, manifest.high)
            key.aim(at: person.eyes)
            lights.append(key)
            if lights.count < 4, !isSimple {
                var back = smallest(isDaylit || mood == .day ? ["tube", "panel", "daylight1200"] : ["pocket", "fresnel650", "fresnel2k"], or: "fresnel650") {
                    Gaffer.lamp(
                        "auto.back.\(id)", "Back \(id.uppercased())", $0, on: person, azimuth: 150 * side, elevation: 56, distance: 2.2,
                        stops: mood == .day ? -0.8 : -0.1, camera: camera, kelvin: $0 == "tube" || $0 == "panel" ? kelvin : nil, beam: 18
                    )
                }
                back.position = simd_clamp(back.position, manifest.low, manifest.high)
                back.aim(at: person.eyes)
                lights.append(back)
            }
        }
        defer { state.lights = lights }
        guard !isSimple else { return }
        lights.append(smallest(["panel", "softbox", "book"], or: "book") {
            var fill = FilmLight(
                id: "auto.fill", name: "Fill", fixture: $0, position: simd_clamp(middle + front * 2.8 + SIMD3(0, 0.7, 0), manifest.low, manifest.high),
                target: middle, kelvin: kelvin
            )
            let reach = Double(simd_distance(fill.position, middle))
            fill.dimmer = min(1, Gaffer.lux(stops: ratio, camera: camera) / max(fill.illuminance(at: reach), 1e-3))
            return fill
        })
    }
}
