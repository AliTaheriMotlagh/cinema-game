import FilmScience
import StageModel
import simd

/// Two films in one: whoever speaks and whoever listens are never in the same picture.
public extension AutoCrew {
    /// How much of a person each angle shows, counted in heads, and the lens that a crew would bring for it.
    private static func size(_ angle: Angle) -> (heads: Double, lens: Double) {
        switch angle {
        case .closeA, .closeB: (2.1, 75)
        case .overA, .overB: (3.8, 50)
        case .master, .insert: (7.5, 28)
        }
    }

    /// The one person an angle shows when nobody shares a picture.
    static func alone(_ angle: Angle) -> String {
        switch angle {
        case .master, .overA, .closeA: "a"
        case .insert, .overB, .closeB: "b"
        }
    }

    /// Degrees away from the partner’s place in which a crew looks for a picture with one person in it. Nil is the place of the
    /// partner itself, a little in front of them: from there nobody ever sees them.
    static let turns: [Float?] = [14, 28, 42, 56, 70, nil]

    /// A picture of one person. The camera stays on its side of the line, and goes to the partner’s own place when it must.
    static func single(_ angle: Angle, base: CameraState, people: People, manifest: SetManifest?, side: Float? = nil, turn: Float?) -> CameraState {
        let who = alone(angle)
        guard let face = people[who], let partner = people[who == "a" ? "b" : "a"] else { return camera(angle, base: base, people: people, manifest: manifest, side: side) }
        var c = base
        let (heads, lens) = size(angle), height = Double(simd_distance(face.headTop, face.chin))
        let away = simd_normalize(SIMD3(partner.eyes.x - face.eyes.x, 0, partner.eyes.z - face.eyes.z))
        let outward = who == "a" ? across(face, partner) : -across(face, partner), out = outward * (side ?? self.side(face, partner, manifest) * (who == "a" ? 1 : -1))
        let line = Double(simd_distance(SIMD2(face.eyes.x, face.eyes.z), SIMD2(partner.eyes.x, partner.eyes.z)))
        c.focalLength = lens
        var distance = height * heads / (2 * tan(c.verticalFieldOfView / 2))
        // In front of the partner there is only so much room, and the lens has to do the rest.
        if turn == nil { distance = min(distance, max(0.6, line * 0.84)) }
        let radians = (turn ?? 14) * .pi / 180
        let wanted = face.eyes + (away * cos(radians) + out * sin(radians)) * Float(distance)
        c.position = fitted(wanted, manifest)
        let got = Double(simd_distance(c.position, face.eyes))
        let usual = height * heads / (2 * tan(c.verticalFieldOfView / 2))
        if got < usual * 0.97 { c.focalLength = max(18, lens * got / usual) }
        var aimed = c
        aimed.aim(at: face.eyes)
        let looksRight = simd_dot(out, aimed.orientation.act(SIMD3<Float>(1, 0, 0))) < 0
        Operator.compose(&c, on: face.eyes, at: SIMD2(looksRight ? 0.4 : 0.6, heads > 5 ? 0.3 : 0.37))
        c.focusDistance = Operator.focusDistance(c, to: face.eyes)
        return c
    }

    /// Where a camera stands for an angle in a film with a rule, at this moment.
    static func camera(_ angle: Angle, base: CameraState, people: People, manifest: SetManifest?, rule: Rule?) -> CameraState {
        guard rule == .apart, people.count > 1 else { return camera(angle, base: base, people: people, manifest: manifest, lens: rule?.lens) }
        let places = turns.lazy.map { single(angle, base: base, people: people, manifest: manifest, turn: $0) }
        return places.first { c in people.allSatisfy { $0.key == alone(angle) || !shows(c, $0.value) } } ?? single(angle, base: base, people: people, manifest: manifest, turn: nil)
    }

    /// Whether any part of somebody that one would notice is in the picture.
    static func shows(_ camera: CameraState, _ person: Landmarks) -> Bool {
        let geometry = CameraGeometry(camera), side = simd_normalize(SIMD3(person.facing.z, 0, -person.facing.x) + SIMD3(1e-5, 0, 0)) * 0.2
        let points = [person.headTop, person.eyes, person.chin, person.chest, person.chest + side, person.chest - side, person.hips, person.leftHand, person.rightHand, person.feet]
        return points.contains { point in
            guard let seen = geometry.project(point), seen.depth > 0.05 else { return false }
            return (0 ... 1).contains(seen.frame.x) && (0 ... 1).contains(seen.frame.y)
        }
    }

    /// What an angle is called on the slate. Nobody films over a shoulder that must not be seen.
    static func name(_ angle: Angle, under rule: Rule?) -> String {
        guard rule == .apart else { return angle.name }
        return switch angle {
        case .master: "Wide on A"
        case .insert: "Wide on B"
        case .overA: "Medium on A"
        case .overB: "Medium on B"
        case .closeA, .closeB: angle.name
        }
    }
}

extension CameraTake {
    /// A take that is worked out reading by reading.
    init(base: CameraState, recording duration: Double, _ camera: (Double, Int) -> CameraState) {
        self.init(base: base)
        for i in 0 ... Int((duration * Self.sampleRate).rounded(.up)) { record(camera(Double(i) / Self.sampleRate, i)) }
    }
}
