import Foundation
import simd

/// Shot sizes, tightest first.
public enum ShotSize: Int, Codable, CaseIterable, Comparable, Sendable {
    case extremeCloseUp, closeUp, mediumCloseUp, medium, cowboy, wide, extremeWide

    public static func < (a: ShotSize, b: ShotSize) -> Bool { a.rawValue < b.rawValue }

    /// How many head-heights the frame is tall at the subject.
    public var headsInFrame: ClosedRange<Double> {
        switch self {
        case .extremeCloseUp: 0...1.25
        case .closeUp: 1.25...2.3
        case .mediumCloseUp: 2.3...3.4
        case .medium: 3.4...5
        case .cowboy: 5...7
        case .wide: 7...13
        case .extremeWide: 13...1000
        }
    }

    /// A frame height, in heads, that sits comfortably inside the size.
    public var idealHeads: Double {
        switch self {
        case .extremeCloseUp: 1
        case .closeUp: 1.8
        case .mediumCloseUp: 2.8
        case .medium: 4.2
        case .cowboy: 6
        case .wide: 9
        case .extremeWide: 18
        }
    }

    public static func classify(headsInFrame heads: Double) -> ShotSize {
        allCases.first { $0.headsInFrame.contains(heads) } ?? .extremeWide
    }

    public var abbreviation: String {
        ["ECU", "CU", "MCU", "MS", "MWS", "WS", "EWS"][rawValue]
    }

    public var name: String {
        ["Extreme close-up", "Close-up", "Medium close-up", "Medium shot", "Cowboy shot", "Wide shot",
         "Extreme wide shot"][rawValue]
    }
}

/// Where a person lands in the frame. Points run from (0, 0) top left to (1, 1) bottom right.
public struct FrameSubject: Codable, Hashable, Sendable {
    public var headTop: SIMD2<Double>
    public var chin: SIMD2<Double>
    public var eyes: SIMD2<Double>
    public var feet: SIMD2<Double>
    /// Direction the face points on screen: −1 fully left, 0 at camera, +1 fully right.
    public var gaze: Double
    /// Distance from the lens in metres.
    public var distance: Double
    public var isInFront: Bool

    public init(
        headTop: SIMD2<Double>, chin: SIMD2<Double>, eyes: SIMD2<Double>, feet: SIMD2<Double>,
        gaze: Double, distance: Double, isInFront: Bool = true
    ) {
        self.headTop = headTop
        self.chin = chin
        self.eyes = eyes
        self.feet = feet
        self.gaze = gaze
        self.distance = distance
        self.isInFront = isInFront
    }

    public var headHeight: Double { max(1e-4, chin.y - headTop.y) }
    public var shotSize: ShotSize { ShotSize.classify(headsInFrame: 1 / headHeight) }
    public var isFramed: Bool { isInFront && (0...1).contains(eyes.x) && (0...1).contains(eyes.y) }
}

/// Rules of thumb an operator frames by, each scored 0...1.
public enum Composition {
    /// Space above the head as a share of frame height that feels right for a shot size. Tight shots may crop hair.
    public static func headroomRange(for size: ShotSize) -> ClosedRange<Double> {
        switch size {
        case .extremeCloseUp: -0.6...0.02
        case .closeUp: -0.08...0.09
        case .mediumCloseUp: 0.02...0.12
        case .medium: 0.05...0.15
        case .cowboy: 0.05...0.18
        case .wide: 0.06...0.35
        case .extremeWide: 0.1...0.85
        }
    }

    public static func headroom(_ subject: FrameSubject) -> Double {
        falloff(subject.headTop.y, inside: headroomRange(for: subject.shotSize), softness: 0.12)
    }

    /// Room in front of the face. The further someone looks off camera, the further they belong from the edge they face.
    public static func leadRoom(_ subject: FrameSubject) -> Double {
        let turn = min(1, abs(subject.gaze) * 1.4)
        guard turn > 0.2 else { return falloff(subject.eyes.x, inside: 0.3...0.7, softness: 0.25) }
        let target = 0.5 - 0.16 * turn * (subject.gaze > 0 ? 1 : -1)
        return falloff(subject.eyes.x, inside: (target - 0.08)...(target + 0.08), softness: 0.22)
    }

    /// Closeness of the eyes to a rule-of-thirds line.
    public static func thirds(_ subject: FrameSubject) -> Double {
        let dx = min(abs(subject.eyes.x - 1.0 / 3), abs(subject.eyes.x - 2.0 / 3))
        let dy = min(abs(subject.eyes.y - 1.0 / 3), abs(subject.eyes.y - 2.0 / 3))
        return falloff((dx * dx + dy * dy).squareRoot(), inside: 0...0.05, softness: 0.2)
    }

    /// Share of the frame left empty beside a subject, for negative-space compositions.
    public static func negativeSpace(_ subject: FrameSubject) -> Double { max(subject.eyes.x, 1 - subject.eyes.x) }

    /// How evenly two people share the frame.
    public static func balance(_ a: FrameSubject, _ b: FrameSubject) -> Double {
        let centre = (a.eyes.x + b.eyes.x) / 2
        return falloff(abs(centre - 0.5), inside: 0...0.05, softness: 0.2)
    }

    /// 1 inside the range, easing to 0 a `softness` away from it.
    public static func falloff(_ value: Double, inside range: ClosedRange<Double>, softness: Double) -> Double {
        let outside = max(range.lowerBound - value, value - range.upperBound, 0)
        let t = max(0, 1 - outside / softness)
        return t * t * (3 - 2 * t)
    }
}

/// The geometry that keeps a cut from confusing the audience. Points are seen from above, in metres.
public enum Coverage {
    /// +1 or −1 for each side of the line between two actors, 0 when standing on it.
    public static func side(ofLineFrom a: SIMD2<Double>, to b: SIMD2<Double>, camera: SIMD2<Double>) -> Int {
        let cross = (b.x - a.x) * (camera.y - a.y) - (b.y - a.y) * (camera.x - a.x)
        let distance = cross / max(simd_distance(a, b), 1e-6)
        return abs(distance) < 0.05 ? 0 : (distance > 0 ? 1 : -1)
    }

    /// Angle in degrees between two camera positions as seen by the subject.
    public static func angleBetween(_ c1: SIMD2<Double>, _ c2: SIMD2<Double>, subject: SIMD2<Double>) -> Double {
        let u = simd_normalize(c1 - subject), v = simd_normalize(c2 - subject)
        return acos(min(1, max(-1, simd_dot(u, v)))) * 180 / .pi
    }

    /// A cut between two views of one subject jumps unless the angle moves 30° or the size clearly changes.
    public static func isJumpCut(angle: Double, from a: ShotSize, to b: ShotSize) -> Bool {
        angle < 30 && abs(a.rawValue - b.rawValue) < 2
    }

    /// How well two singles of a conversation match: same size, same lens, mirrored angles.
    public static func singlesMatch(
        sizes: (Double, Double), focalLengths: (Double, Double), angles: (Double, Double)
    ) -> Double {
        let size = Composition.falloff(abs(log2(sizes.0 / sizes.1)), inside: 0...0.15, softness: 0.7)
        let lens = Composition.falloff(abs(log2(focalLengths.0 / focalLengths.1)), inside: 0...0.05, softness: 1)
        let angle = Composition.falloff(abs(abs(angles.0) - abs(angles.1)), inside: 0...6, softness: 30)
        return size * 0.45 + lens * 0.25 + angle * 0.3
    }
}
