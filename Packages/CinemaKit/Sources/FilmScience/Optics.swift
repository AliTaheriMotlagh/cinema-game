import Foundation

/// The size of the image area behind the lens, in millimetres.
public struct SensorFormat: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let width: Double
    public let height: Double

    public var diagonal: Double { (width * width + height * height).squareRoot() }

    /// The largest blur spot that still reads as sharp. Cinema convention ties it to the format's diagonal.
    public var acceptableBlur: Double { diagonal / 1500 }

    public static let super16 = SensorFormat(id: "s16", name: "Super 16", width: 12.52, height: 7.41)
    public static let super35 = SensorFormat(id: "s35", name: "Super 35", width: 24.89, height: 18.66)
    public static let largeFormat = SensorFormat(id: "lf", name: "Large Format", width: 36.70, height: 25.54)
    public static let sixtyFive = SensorFormat(id: "65", name: "65 mm", width: 54.12, height: 25.58)

    public static let all: [SensorFormat] = [.super16, .super35, .largeFormat, .sixtyFive]

    public static func named(_ id: String) -> SensorFormat { all.first { $0.id == id } ?? .super35 }

    /// The part of the sensor used by a delivery aspect ratio, after de-squeezing.
    public func gate(aspect: Double, squeeze: Double = 1) -> (width: Double, height: Double) {
        let recorded = aspect / squeeze
        let native = width / height
        return recorded >= native ? (width, width / recorded) : (height * recorded, height)
    }
}

/// Thin-lens geometry. Distances are in metres, focal lengths and blur in millimetres.
public enum Optics {
    /// Angle covered across a gate dimension, in radians. An anamorphic squeeze widens only the horizontal one.
    public static func fieldOfView(focalLength: Double, gate: Double, squeeze: Double = 1) -> Double {
        2 * atan(gate * squeeze / (2 * focalLength))
    }

    /// Focal length that covers `angle` radians across a gate dimension.
    public static func focalLength(fieldOfView angle: Double, gate: Double) -> Double {
        gate / (2 * tan(angle / 2))
    }

    /// Diameter, on the sensor in millimetres, of the disc made by a point at `distance` when focused at `focus`.
    public static func blurDiameter(focalLength: Double, stop: Double, focus: Double, distance: Double) -> Double {
        let f = focalLength / 1000
        guard focus > f, distance > 0 else { return .infinity }
        let aperture = f / stop
        return abs(aperture * f * (distance - focus) / (distance * (focus - f))) * 1000
    }

    /// Focus here and everything from half this distance to infinity is acceptably sharp.
    public static func hyperfocal(focalLength: Double, stop: Double, acceptableBlur: Double) -> Double {
        (focalLength * focalLength / (stop * acceptableBlur) + focalLength) / 1000
    }

    /// Near and far limits of acceptable sharpness. `far` is infinite at or beyond the hyperfocal distance.
    public static func depthOfField(
        focalLength: Double, stop: Double, focus: Double, acceptableBlur: Double
    ) -> (near: Double, far: Double) {
        let f = focalLength / 1000
        let h = hyperfocal(focalLength: focalLength, stop: stop, acceptableBlur: acceptableBlur)
        let near = focus * (h - f) / (h + focus - 2 * f)
        let far = focus >= h ? .infinity : focus * (h - f) / (h - focus)
        return (near, far)
    }

    /// Height of an object on the sensor, in millimetres.
    public static func imageHeight(objectHeight: Double, distance: Double, focalLength: Double) -> Double {
        objectHeight * focalLength / distance
    }

    /// Distance that keeps a subject the same size after a lens change: the arithmetic behind a dolly zoom.
    public static func matchedDistance(from distance: Double, focalLength: Double, to newFocalLength: Double) -> Double {
        distance * newFocalLength / focalLength
    }

    /// How much larger the near ear-to-nose plane renders than the far one. Above about 1.15 a face looks distorted.
    public static func facialDistortion(distance: Double, headDepth: Double = 0.2) -> Double {
        guard distance > headDepth else { return .infinity }
        return distance / (distance - headDepth)
    }

    /// Focal lengths in a typical cine prime set.
    public static let primes: [Double] = [18, 21, 25, 29, 35, 40, 50, 65, 75, 100, 135]
}

/// Formats distances the way a camera crew calls them.
public enum DistanceFormat {
    public static func metres(_ value: Double) -> String {
        guard value.isFinite else { return "∞" }
        return value < 10 ? String(format: "%.2f m", value) : String(format: "%.1f m", value)
    }

    public static func feet(_ value: Double) -> String {
        guard value.isFinite else { return "∞" }
        let totalInches = Int((value * 39.3701).rounded())
        return "\(totalInches / 12)′\(totalInches % 12)″"
    }
}
