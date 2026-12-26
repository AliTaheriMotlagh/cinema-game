import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// Light as a director talks about it: what it should do to a face, and what that means for whoever carries the lamp.
struct LampWish: Hashable, Sendable {
    enum Kind: String, CaseIterable, Sendable {
        /// Kind, and from the front, so that nothing is hidden.
        case open
        /// One half of a face, because the other half lies.
        case half
        /// An edge of light, and nobody knows yet who that is.
        case edge
        /// The sun is hard, and somebody gives the eyes back.
        case eyes
    }

    /// From where, in words that everybody on a set understands.
    enum Way: String, CaseIterable, Sendable { case front, side, back, below }

    let kind: Kind

    /// How far round the face a lamp stands, in degrees from the nose.
    var round: ClosedRange<Double> {
        switch kind {
        case .open: 20 ... 58
        case .half: 72 ... 108
        case .edge: 128 ... 168
        case .eyes: 15 ... 65
        }
    }

    /// How far above the eyes it hangs, in degrees.
    var above: ClosedRange<Double> {
        switch kind {
        case .open: 16 ... 46
        case .half: 6 ... 40
        case .edge: 18 ... 58
        case .eyes: 2 ... 36
        }
    }

    var way: Way {
        switch kind {
        case .open, .eyes: .front
        case .half: .side
        case .edge: .back
        }
    }

    /// The lamps that Viktor would think about. The first of them is the one.
    func lamps(isBright: Bool) -> [String] {
        switch kind {
        case .open where isBright: ["daylight4k", "softbox", "pocket"]
        case .open: ["softbox", "fresnel650", "pocket"]
        case .half: ["fresnel650", "softbox", "pocket"]
        case .edge: ["fresnel650", "softbox", "lantern"]
        case .eyes: ["daylight4k", "fresnel650", "softbox"]
        }
    }

    /// Stops over or under the stop of the camera. An edge may be a little more, and help for the sun has to be less than the sun.
    var over: Double {
        switch kind {
        case .open, .half: 0
        case .edge: 0.7
        case .eyes: -1.3
        }
    }

    /// Lamps of the company that would spoil it stay off.
    func spoils(_ lamp: String, talker: String) -> Bool {
        if lamp == "auto.key.\(talker)" { return true }
        return switch kind {
        case .open, .eyes: false
        case .half: lamp == "auto.back.\(talker)"
        case .edge: lamp == "auto.fill" || lamp == "auto.back.\(talker)"
        }
    }

    /// What Frank says he wants, with the name of whoever it is about.
    func words(_ name: String) -> String {
        switch kind {
        case .open: say("I want to see everything in the face of \(name). Nothing is hidden, and the light is kind.")
        case .half: say("Half of what \(name) says is a lie. Give me half a face.")
        case .edge: say("I do not want to know yet who \(name) is. An edge of light, and the rest is night.")
        case .eyes: say("The sun makes two black holes in the face of \(name). I want the eyes back, and nobody may see that we helped.")
        }
    }

    /// Why light from there would be wrong for it.
    func objection(to way: Way) -> String {
        switch (way, kind) {
        case (.below, _): "From below everybody tells a ghost story. Keep that one for a camp fire."
        case (.back, _): "Then the face is black, and only the hair shines."
        case (.side, .open): "That cuts the face in two. Kind is something else."
        case (.side, .edge): "Then we know one half already. Frank wants to know nothing."
        case (.side, _): "Then there are two suns, and one of them is ours."
        case (.front, .edge): "From there everybody sees at once who it is."
        case (.front, _): "From there you light all of it, and nothing lies any more."
        }
    }

    /// Why another lamp would be better for it.
    func objection(to lamp: String) -> String {
        switch (lamp, kind) {
        case ("pocket", _): "With that one you light a keyhole, and not a face."
        case ("lantern", _): "That one shines everywhere at once. Where is your night then?"
        case ("softbox", .eyes), ("softbox", .open): "Against the sun that is a candle on a cake."
        case ("softbox", .edge): "That one is so large that it lights the walls as well. Frank wants night."
        case ("softbox", _): "That one is kind to everybody. It creeps round the nose, and your half is gone."
        case (_, .eyes): "Tungsten beside the sun? Orange, like a carrot."
        default: "Small and hard. Every line in the face gets a shadow of its own."
        }
    }

    /// The lamp as it stands beside Viktor: off, low, and dimmed a little.
    func lamp(_ fixture: String, at place: SIMD3<Float>, kelvin: Double) -> FilmLight {
        let kind = Fixture.named(fixture), beam: Double = min(max(38, kind.beam.lowerBound), kind.beam.upperBound)
        return FilmLight(id: LampGame.inHand, name: "Key".said, fixture: fixture, position: place, target: place + SIMD3(0, 0, 1), dimmer: 0.3, kelvin: kelvin, beam: beam, diffusion: fixture == "daylight4k" && self.kind == .open ? .half : .none, hasGrid: fixture == "softbox", isOn: false)
    }

    /// What a scene asks for, in the order in which it is tried: by day help for the sun, in a bright room no night.
    static func all(for script: ScriptScene, isSunny: Bool) -> [LampWish] {
        if isSunny { return [LampWish(kind: .eyes)] }
        return switch script.mood {
        case .day: [LampWish(kind: .open), LampWish(kind: .half)]
        case .warm: [LampWish(kind: .open), LampWish(kind: .half), LampWish(kind: .edge)]
        default: [LampWish(kind: .half), LampWish(kind: .edge), LampWish(kind: .open)]
        }
    }
}

/// Where a lamp is, seen from a face.
struct LampPlace: Sendable {
    /// Degrees from the nose, 0 to 180.
    var round: Double
    /// Degrees above the eyes.
    var above: Double
    /// Metres from the lamp to the eyes.
    var far: Double
    /// The lamp stands on the side of the nose that the camera does not see.
    var isFarSide: Bool

    init(_ lamp: SIMD3<Float>, face: Landmarks, camera: SIMD3<Float>) {
        let gap = lamp - face.eyes, nose = SIMD2(face.facing.x, face.facing.z), flat = SIMD2(gap.x, gap.z), wide = simd_length(flat), eye = SIMD2(camera.x - face.eyes.x, camera.z - face.eyes.z)
        let share: Float = wide > 1e-3 && simd_length(nose) > 1e-3 ? simd_dot(flat, nose) / (wide * simd_length(nose)) : 1
        round = Double(acos(min(1, max(-1, share)))) * 180 / .pi
        above = Double(atan2(gap.y, max(wide, 1e-3))) * 180 / .pi
        far = Double(simd_length(gap))
        let mine: Float = nose.x * flat.y - nose.y * flat.x, its: Float = nose.x * eye.y - nose.y * eye.x
        isFarSide = mine * its < 0
    }
}
