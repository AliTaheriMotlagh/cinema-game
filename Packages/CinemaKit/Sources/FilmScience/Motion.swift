import Foundation
import simd

/// Judges how a camera moved from evenly spaced samples of its position and aim.
public struct MoveAnalysis: Codable, Hashable, Sendable {
    /// Metres travelled.
    public let travel: Double
    /// Fastest pan or tilt, in degrees per second.
    public let peakTurn: Double
    /// 1 for a move with one clean start and stop, falling as speed wobbles.
    public let smoothness: Double

    public init(positions: [SIMD3<Double>], aims: [SIMD3<Double>], sampleRate: Double) {
        precondition(positions.count == aims.count)
        guard positions.count > 8 else {
            (travel, peakTurn, smoothness) = (0, 0, 1)
            return
        }
        let steps = zip(positions.dropFirst(), positions).map { simd_distance($0, $1) }
        let turns = zip(aims.dropFirst(), aims).map { a, b in
            acos(min(1, max(-1, simd_dot(simd_normalize(a), simd_normalize(b))))) * 180 / .pi
        }
        travel = steps.reduce(0, +)
        let smoothedTurns = Self.average(turns, window: 5)
        peakTurn = (smoothedTurns.max() ?? 0) * sampleRate
        // Tremor is how far the hand strays from its own smooth path, compared with how far it travels each step.
        let wobble = Self.tremor(positions, scale: max(travel / Double(steps.count), 0.0008))
        let shake = Self.tremor(aims, scale: max(turns.reduce(0, +) / Double(turns.count), 0.03) * .pi / 180)
        smoothness = max(0, 1 - max(wobble, shake))
    }

    private static func average(_ values: [Double], window: Int) -> [Double] {
        values.indices.map { i in
            let low = max(0, i - window), high = min(values.count - 1, i + window)
            return values[low...high].reduce(0, +) / Double(high - low + 1)
        }
    }

    private static func tremor(_ path: [SIMD3<Double>], scale: Double) -> Double {
        let window = 4
        guard path.count > window * 2 + 2 else { return 0 }
        let strays = (window ..< path.count - window).map { i -> Double in
            let mean = path[(i - window)...(i + window)].reduce(SIMD3(), +) / Double(window * 2 + 1)
            return simd_distance(path[i], mean)
        }
        return min(1, strays.reduce(0, +) / Double(strays.count) / scale)
    }

    /// Fastest pan, in degrees per second, before detail strobes at 24 frames a second: an object should take
    /// about seven seconds to cross the frame.
    public static func strobeLimit(horizontalFieldOfView degrees: Double) -> Double { degrees / 7 }

    /// Speed above which a pan blurs so completely that it reads as a deliberate whip.
    public static func whipSpeed(horizontalFieldOfView degrees: Double) -> Double { degrees * 3 }
}

/// Easing shared by dolly moves, focus pulls and interface motion.
public enum Ease {
    public static func smooth(_ t: Double) -> Double {
        let x = min(1, max(0, t))
        return x * x * (3 - 2 * x)
    }

    public static func smoother(_ t: Double) -> Double {
        let x = min(1, max(0, t))
        return x * x * x * (x * (x * 6 - 15) + 10)
    }
}

/// Where the sun is and what its light is like. Angles in degrees.
public struct SunModel: Codable, Hashable, Sendable {
    public var latitude: Double
    public var dayOfYear: Double

    public init(latitude: Double = 30, dayOfYear: Double = 100) {
        self.latitude = latitude
        self.dayOfYear = dayOfYear
    }

    /// Altitude above the horizon and compass azimuth (0 north, 90 east) at a solar hour, 0...24.
    public func position(hour: Double) -> (altitude: Double, azimuth: Double) {
        let radians = Double.pi / 180
        let declination = 23.44 * sin((dayOfYear - 81) * 360 / 365 * radians) * radians
        let phi = latitude * radians, hourAngle = (hour - 12) * 15 * radians
        let sinAltitude = sin(phi) * sin(declination) + cos(phi) * cos(declination) * cos(hourAngle)
        let altitude = asin(min(1, max(-1, sinAltitude)))
        let azimuth = atan2(-sin(hourAngle), tan(declination) * cos(phi) - sin(phi) * cos(hourAngle))
        return (altitude / radians, (azimuth / radians + 360).truncatingRemainder(dividingBy: 360))
    }

    /// Direct sunlight on a surface facing the sun, in lux. Clear sky, IES model.
    public static func sunIlluminance(altitude: Double) -> Double {
        guard altitude > -0.8 else { return 0 }
        let sine = sin(max(altitude, 0.5) * .pi / 180)
        return 128_000 * exp(-0.21 / sine) * min(1, (altitude + 0.8) / 1.3)
    }

    /// Light from the blue sky on level ground, in lux.
    public static func skyIlluminance(altitude: Double) -> Double {
        if altitude < 0 { return 400 * pow(10, altitude / 3) }
        return 800 + 15_500 * sin(altitude * .pi / 180).squareRoot()
    }

    public static func sunKelvin(altitude: Double) -> Double {
        5600 - 3700 * exp(-max(0, altitude) / 11)
    }

    public enum Light: String, Codable, CaseIterable, Sendable {
        case night, blueHour, goldenHour, day, highNoon

        public var name: String {
            switch self {
            case .night: "Night"
            case .blueHour: "Blue hour"
            case .goldenHour: "Golden hour"
            case .day: "Day"
            case .highNoon: "High sun"
            }
        }
    }

    public static func light(altitude: Double) -> Light {
        switch altitude {
        case ..<(-6): .night
        case ..<(-0.5): .blueHour
        case ..<9: .goldenHour
        case ..<55: .day
        default: .highNoon
        }
    }
}
