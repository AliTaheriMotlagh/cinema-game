import FilmScience
import Foundation
import simd
import StageModel

/// What a picture does to whoever looks at it, read from where the camera and the lamps stand. Four needles, and every one of
/// them answers to more than one hand on the set.
public struct Impression: Hashable, Sendable {
    public enum Needle: String, Codable, CaseIterable, Identifiable, Sendable {
        case strength, nearness, secret, unease

        public var id: String { rawValue }

        public var name: String {
            switch self {
            case .strength: "Small or strong"
            case .nearness: "Far or near"
            case .secret: "Open or hidden"
            case .unease: "Calm or uneasy"
            }
        }

        /// The value in a word.
        func word(_ value: Double) -> String {
            let words = switch self {
            case .strength: ["Very small", "Small", "As tall as you", "Strong", "Very strong"]
            case .nearness: ["Very far", "Far", "Across a table", "Near", "Very near"]
            case .secret: ["Open", "Nearly open", "Half hidden", "Hidden", "Nobody knows who"]
            case .unease: ["Calm", "Nearly calm", "Something is wrong", "Uneasy", "Frightening"]
            }
            return words[min(words.count - 1, max(0, Int(value * Double(words.count))))]
        }
    }

    /// All of them from 0 to 1. In the middle of `strength` somebody is as tall as you are.
    private var values: [Needle: Double] = [:]

    public subscript(_ needle: Needle) -> Double {
        get { values[needle] ?? 0 }
        set { values[needle] = min(1, max(0, newValue)) }
    }

    public init() {}

    /// The middle of several, for a scene that is not the same from one cut to the next.
    static func mean(_ all: [Impression]) -> Impression {
        var out = Impression()
        for needle in Needle.allCases { out[needle] = all.reduce(0) { $0 + $1[needle] } / Double(max(1, all.count)) }
        return out
    }
}

extension InsideScene {
    /// How a face is hidden by its lamp, and how uneasy that makes somebody.
    private static let lamps: [String: (secret: Double, unease: Double)] = ["front": (0, 0), "side": (0.55, 0.12), "below": (0.3, 0.62), "behind": (0.92, 0.22), "above": (0.62, 0.3)]

    /// The same for a lamp that somebody carries round a face, from where it is now. Far away it gives little, and what is dark hides something.
    private static func carried(_ lamp: FilmLight, _ face: SIMD3<Float>, seenFrom eye: SIMD3<Float>) -> (secret: Double, unease: Double) {
        func mixed(_ a: String, _ b: String, _ share: Double) -> (secret: Double, unease: Double) {
            let from = lamps[a]!, to = lamps[b]!, t = min(1, max(0, share))
            return (from.secret + (to.secret - from.secret) * t, from.unease + (to.unease - from.unease) * t)
        }
        let way = lamp.position - face, gap = eye - face, flat = Double(simd_length(SIMD2(way.x, way.z)))
        let turn = abs((atan2(Double(way.x), Double(way.z)) - atan2(Double(gap.x), Double(gap.z))).remainder(dividingBy: 2 * .pi)) * 180 / .pi, up = atan2(Double(way.y), max(0.05, flat)) * 180 / .pi
        var out = turn < 90 ? mixed("front", "side", turn / 90) : mixed("side", "behind", (turn - 90) / 90)
        let most = up < 0 ? lamps["below"]! : lamps["above"]!, share = min(1, max(0, up < 0 ? (-up - 12) / 30 : (up - 35) / 25))
        out = (out.secret + (most.secret - out.secret) * share, out.unease + (most.unease - out.unease) * share)
        return (min(1, out.secret + min(0.4, max(0, Double(simd_length(way)) - 2.4) * 0.16)), out.unease)
    }

    /// How uneasy a camera makes somebody that does not stand still.
    private static let moves: [String: Double] = ["push": 0.1, "vertigo": 0.45, "circle": 0.08, "hand": 0.2, "whip": 0.22]

    /// What the picture does to somebody who looks at it.
    public func impression(_ setup: Setup, _ version: Version, people: People, about: String) -> Impression {
        var out = Impression()
        guard let face = people[about] else { return out }
        let camera = setup.camera, gap = camera.position - face.eyes, lens = CameraGeometry(camera)
        // From a head that is a tenth of the picture to one that fills it.
        if let top = lens.project(face.headTop)?.frame, let chin = lens.project(face.chin)?.frame { out[.nearness] = log2(max(0.01, simd_distance(top, chin)) / 0.06) / log2(0.62 / 0.06) }
        // Fifteen degrees are a lot already. Whoever is a dot in a large picture is nobody to be afraid of either.
        let above = Double(atan2(gap.y, max(0.05, simd_length(SIMD2(gap.x, gap.z))))) * 180 / .pi
        out[.strength] = 0.5 - above / 40 - 0.4 * max(0, 1 - out[.nearness] / 0.22)
        // Whoever plays it small keeps something back, and whoever plays it big nothing at all.
        let acting = version[.acting] == "smaller" ? 0.16 : version[.acting] == "bigger" ? -0.14 : 0, stir = Self.moves[version[.move]] ?? 0
        if version[.acting] == "bigger" { out[.strength] += 0.1 }
        let hour = version[.hour], light = setup.state.lights.first { $0.id == Self.held }.map { Self.carried($0, face.eyes, seenFrom: camera.position) } ?? Self.lamps[version[.light]], isNight = hour == "night" || hour == Version.film && !(6 ... 18.4).contains(work.script.hour)
        // Whoever turns away keeps something to themselves.
        let turned = Double(simd_dot(simd_normalize(SIMD3(face.facing.x, 0, face.facing.z)), simd_normalize(SIMD3(gap.x, 0, gap.z) + SIMD3(0, 0, 1e-5))))
        let dark: [AutoCrew.Mood: Double] = [.day: 0.08, .warm: 0.14], mood = isSunny && hour == Version.film ? 0.08 : hour == "night" ? 0.42 : hour == "dusk" ? 0.25 : dark[work.script.mood] ?? 0.4
        out[.secret] = (light?.secret ?? mood) + max(0, 0.35 - turned) * 0.35 + (hour == "fog" ? 0.22 : hour == "smoke" ? 0.1 : 0) + acting
        let tilt = abs(Double(camera.roll)) / 0.24, isBent = camera.focalLength < 25 && out[.nearness] > 0.55, fast = version[.cuts] == "fast"
        out[.unease] = (light?.unease ?? 0) + stir + tilt * 0.6 + (isBent ? 0.22 : 0) + (fast ? 0.3 : 0) + (isNight ? 0.14 : 0) + (hour == "fog" ? 0.18 : hour == "smoke" ? 0.1 : 0) + max(0, abs(out[.strength] - 0.5) - 0.3) * 0.4
        return out
    }
}
