import Foundation
import Wording

/// The four camera controls that decide how much light is recorded.
public struct ExposureSettings: Codable, Hashable, Sendable {
    public var tStop: Double
    public var shutterAngle: Double
    public var frameRate: Double
    public var exposureIndex: Double
    public var neutralDensity: Double

    public init(
        tStop: Double = 2.8, shutterAngle: Double = 180, frameRate: Double = 24,
        exposureIndex: Double = 800, neutralDensity: Double = 0
    ) {
        self.tStop = tStop
        self.shutterAngle = shutterAngle
        self.frameRate = frameRate
        self.exposureIndex = exposureIndex
        self.neutralDensity = neutralDensity
    }

    /// How long each frame gathers light, in seconds.
    public var exposureTime: Double { shutterAngle / 360 / frameRate }

    /// Multiplies scene luminance (cd/m²) so that a correctly exposed 18% grey card lands on 0.18.
    public var luminanceScale: Double {
        Exposure.middleGrey * exposureTime * exposureIndex * pow(2, -neutralDensity)
            / (Exposure.meterConstant * tStop * tStop)
    }

    /// Stops of light gained (positive) or lost (negative) when changing from `self` to `other`.
    public func stops(to other: ExposureSettings) -> Double {
        log2(other.luminanceScale / luminanceScale)
    }
}

public enum Exposure {
    public static let middleGrey = 0.18
    /// ISO 2720 reflected-light meter calibration constant, in cd·s·ISO/m².
    public static let meterConstant = 12.5

    /// Full stops on a cine lens.
    public static let fullStops: [Double] = [1.4, 2, 2.8, 4, 5.6, 8, 11, 16, 22]

    /// Neutral density filters a camera carries, in stops. Written on set as 0.3 of density per stop.
    public static let ndFilters: [Double] = [0, 1, 2, 3, 4, 5, 6, 7]

    /// Every position a lens can take between two stops, a third of a stop apart.
    public static func thirdStops(from fastest: Double = 1.4, to slowest: Double = 22) -> [Double] {
        let first = (6 * log2(fastest)).rounded()
        let last = (6 * log2(slowest)).rounded()
        return stride(from: first, through: last, by: 1).map { pow(2, $0 / 6) }
    }

    /// Stops between a measured value and middle grey. Zero is a perfectly exposed grey card.
    public static func stopsFromMiddleGrey(_ linear: Double) -> Double {
        log2(max(linear, 1e-9) / middleGrey)
    }

    /// The T-stop an incident light meter recommends for `lux` falling on the subject.
    public static func meteredStop(lux: Double, settings: ExposureSettings) -> Double {
        let luminance = lux * middleGrey / .pi
        return (luminance * settings.exposureTime * settings.exposureIndex * pow(2, -settings.neutralDensity)
            / meterConstant).squareRoot()
    }

    /// Stops of extra light needed to shoot at a higher frame rate without changing anything else.
    public static func slowMotionPenalty(from base: Double, to rate: Double) -> Double { log2(rate / base) }

    /// Shutter angles that expose whole pulses of mains-powered lamps, so the picture does not pulse.
    public static func flickerFreeAngle(near angle: Double, frameRate: Double, mains: Double) -> Double {
        let pulse = 360 * frameRate / (2 * mains)
        return max(1, (angle / pulse).rounded()) * pulse
    }

    /// Peak-to-peak brightness pulsing, 0...1, when filming a lamp that flickers with the mains.
    public static func flicker(shutterAngle: Double, frameRate: Double, mains: Double, lampDepth: Double) -> Double {
        let exposure = shutterAngle / 360 / frameRate
        let frequency = 2 * mains
        // Frames that start in step with the mains always see the same light, whatever the shutter.
        let cyclesPerFrame = frequency / frameRate
        let drift = abs(cyclesPerFrame - cyclesPerFrame.rounded())
        guard drift > 1e-6 else { return 0 }
        let x = Double.pi * frequency * exposure
        return lampDepth * abs(sin(x) / x)
    }

    /// "T2.8", "T2.8 ⅓", "T2.8 ⅔": how a focus puller calls the iris.
    public static func name(ofStop stop: Double) -> String {
        let thirds = Int((6 * log2(stop)).rounded())
        let whole = Int((Double(thirds) / 3).rounded(.down))
        let remainder = thirds - whole * 3
        let marks: [Int: String] = [0: "1", 1: "1.4", 2: "2", 3: "2.8", 4: "4", 5: "5.6", 6: "8", 7: "11", 8: "16", 9: "22"]
        guard let base = marks[whole] else { return String(format: "T%.1f", stop) }
        return "T\(base)" + ["", " ⅓", " ⅔"][remainder]
    }

    /// "+1⅓ stops", "−⅔ stop", "on the nose".
    public static func describe(stops: Double) -> String {
        let thirds = Int((abs(stops) * 3).rounded())
        guard thirds > 0 else { return say("on the nose") }
        let whole = thirds / 3
        let fraction = ["", "⅓", "⅔"][thirds % 3]
        let amount = numerals((stops < 0 ? "−" : "+") + (whole == 0 ? fraction : "\(whole)\(fraction)"))
        return thirds > 3 ? say("\(amount) stops") : say("\(amount) stop")
    }
}
