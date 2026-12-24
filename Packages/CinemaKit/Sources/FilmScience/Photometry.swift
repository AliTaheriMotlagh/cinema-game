import Foundation

/// How light spreads from film lamps. Illuminance in lux, intensity in candela, distances in metres.
public enum Photometry {
    public static let luxPerFootCandle = 10.7639

    /// Inverse-square law for a source small enough to count as a point.
    public static func illuminance(candela: Double, distance: Double, incidence: Double = 0) -> Double {
        candela * max(0, cos(incidence)) / (distance * distance)
    }

    /// Illuminance on the axis of a round, evenly glowing source. Tends to the inverse-square law far away and
    /// levels off close up, which is why light from a big soft source falls off gently.
    public static func illuminance(luminance: Double, radius: Double, distance: Double) -> Double {
        .pi * luminance * radius * radius / (radius * radius + distance * distance)
    }

    /// Lighting ratio as crews write it: (key + fill) : fill.
    public static func contrastRatio(keySide: Double, fillSide: Double) -> Double {
        max(keySide, 1e-6) / max(fillSide, 1e-6)
    }

    /// Width of a shadow's soft edge on a surface behind the object that casts it.
    public static func penumbra(sourceSize: Double, sourceToObject: Double, objectToSurface: Double) -> Double {
        sourceSize * objectToSurface / max(sourceToObject, 1e-6)
    }

    /// How soft a source looks from the subject: the angle it fills, in radians.
    public static func apparentSize(width: Double, distance: Double) -> Double { 2 * atan(width / (2 * distance)) }

    public static func footCandles(lux: Double) -> Double { lux / luxPerFootCandle }
}

/// Named key-light positions that portrait lighting is taught with.
public enum KeyPattern: String, Codable, CaseIterable, Sendable {
    case butterfly, loop, rembrandt, split, rim

    /// Classifies from where the key sits relative to the direction the face points, in degrees.
    public static func classify(azimuth: Double, elevation: Double) -> KeyPattern {
        switch abs(azimuth) {
        case ..<15: .butterfly
        case ..<36: .loop
        case ..<68: elevation >= 20 ? .rembrandt : .loop
        case ..<112: .split
        default: .rim
        }
    }

    public var name: String {
        switch self {
        case .butterfly: "Butterfly"
        case .loop: "Loop"
        case .rembrandt: "Rembrandt"
        case .split: "Split"
        case .rim: "Rim"
        }
    }

    public var note: String {
        switch self {
        case .butterfly: "Key straight ahead and high. A small shadow sits under the nose."
        case .loop: "Key about 30° round. The nose shadow loops towards the cheek."
        case .rembrandt: "Key about 45° round and high. A triangle of light lands on the far cheek."
        case .split: "Key at 90°. Half the face falls into shadow."
        case .rim: "Key behind the actor. Only the edges light up."
        }
    }
}
