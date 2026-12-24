import Foundation
import simd

public typealias RGB = SIMD3<Double>

/// Colour conversions shared by the lamps, the camera and the grading suite. RGB is linear Rec. 709 unless noted.
public enum ColorScience {
    public static let luma = RGB(0.2126, 0.7152, 0.0722)

    public static func luminance(_ c: RGB) -> Double { simd_dot(c, luma) }

    static let xyzFromRGB = simd_double3x3(rows: [
        RGB(0.4123908, 0.3575843, 0.1804808), RGB(0.2126390, 0.7151687, 0.0721923), RGB(0.0193308, 0.1191948, 0.9505322),
    ])
    static let rgbFromXYZ = xyzFromRGB.inverse
    static let bradford = simd_double3x3(rows: [
        RGB(0.8951, 0.2664, -0.1614), RGB(-0.7502, 1.7135, 0.0367), RGB(0.0389, -0.0685, 1.0296),
    ])

    // MARK: Colour temperature

    /// CIE xy chromaticity of a lamp: glowing filament below 4000 K, daylight above 5000 K, blended between.
    public static func chromaticity(kelvin: Double) -> SIMD2<Double> {
        let t = min(max(kelvin, 1700), 20000)
        if t <= 4000 { return planckian(t) }
        if t >= 5000 { return daylight(t) }
        return simd_mix(planckian(t), daylight(t), SIMD2(repeating: (t - 4000) / 1000))
    }

    private static func planckian(_ t: Double) -> SIMD2<Double> {
        let x: Double = t < 4000
            ? -0.2661239e9 / pow(t, 3) - 0.2343589e6 / pow(t, 2) + 0.8776956e3 / t + 0.179910
            : -3.0258469e9 / pow(t, 3) + 2.1070379e6 / pow(t, 2) + 0.2226347e3 / t + 0.240390
        let y: Double = if t < 2222 {
            -1.1063814 * x * x * x - 1.34811020 * x * x + 2.18555832 * x - 0.20219683
        } else if t < 4000 {
            -0.9549476 * x * x * x - 1.37418593 * x * x + 2.09137015 * x - 0.16748867
        } else {
            3.0817580 * x * x * x - 5.87338670 * x * x + 3.75112997 * x - 0.37001483
        }
        return SIMD2(x, y)
    }

    private static func daylight(_ t: Double) -> SIMD2<Double> {
        let x = t <= 7000
            ? -4.6070e9 / pow(t, 3) + 2.9678e6 / pow(t, 2) + 0.09911e3 / t + 0.244063
            : -2.0064e9 / pow(t, 3) + 1.9018e6 / pow(t, 2) + 0.24748e3 / t + 0.237040
        return SIMD2(x, -3 * x * x + 2.870 * x - 0.275)
    }

    static func whitePoint(kelvin: Double) -> RGB {
        let c = chromaticity(kelvin: kelvin)
        return RGB(c.x / c.y, 1, (1 - c.x - c.y) / c.y)
    }

    /// Linear RGB of a lamp with luminance 1. `tint` is in stops of green: plus-green gel above zero, minus below.
    public static func lampColor(kelvin: Double, tint: Double = 0) -> RGB {
        var rgb = rgbFromXYZ * whitePoint(kelvin: kelvin)
        rgb.y *= pow(2, tint)
        rgb = simd_max(rgb, RGB(repeating: 0))
        return rgb / luminance(rgb)
    }

    /// Matrix a camera applies so that light of `kelvin` records as neutral.
    public static func whiteBalance(kelvin: Double, tint: Double = 0) -> simd_double3x3 {
        let source = bradford * whitePoint(kelvin: kelvin)
        let target = bradford * whitePoint(kelvin: 6504)
        let scale = simd_double3x3(diagonal: target / source)
        let green = simd_double3x3(diagonal: RGB(1, pow(2, -tint), 1))
        return green * rgbFromXYZ * bradford.inverse * scale * bradford * xyzFromRGB
    }

    /// Mired shift between two colour temperatures: how strong a gel must be to turn one into the other.
    public static func miredShift(from: Double, to: Double) -> Double { 1e6 / to - 1e6 / from }

    // MARK: Transfer curves

    /// ACEScct log encoding, the working space of the grade.
    public static func logEncode(_ x: Double) -> Double {
        x <= 0.0078125 ? 10.5402377416545 * x + 0.0729055341958355 : (log2(x) + 9.72) / 17.52
    }

    public static func logDecode(_ y: Double) -> Double {
        y <= 0.155251141552511 ? (y - 0.0729055341958355) / 10.5402377416545 : pow(2, y * 17.52 - 9.72)
    }

    public static func displayEncode(_ x: Double) -> Double {
        x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055
    }

    public static func displayDecode(_ y: Double) -> Double {
        y <= 0.04045 ? y / 12.92 : pow((y + 0.055) / 1.055, 2.4)
    }

    // MARK: Scopes

    /// Position on a vectorscope: blue-difference across, red-difference up, each −0.5...0.5.
    public static func vectorscope(_ encoded: RGB) -> SIMD2<Double> {
        let y = luminance(encoded)
        return SIMD2((encoded.z - y) / 1.8556, (encoded.x - y) / 1.5748)
    }

    /// Angle of the skin-tone line. Skin of every shade falls close to it, because blood is the same colour.
    public static let skinToneAngle = 123.0 * Double.pi / 180

    /// Degrees between a colour's hue and the skin-tone line.
    public static func skinToneError(_ encoded: RGB) -> Double {
        let v = vectorscope(encoded)
        guard simd_length(v) > 1e-4 else { return 0 }
        var difference = atan2(v.y, v.x) - skinToneAngle
        while difference > .pi { difference -= 2 * .pi }
        while difference < -.pi { difference += 2 * .pi }
        return difference * 180 / .pi
    }

    // MARK: Hue relationships for production and costume design

    /// Hue 0...360, saturation and value 0...1.
    public static func hsv(_ c: RGB) -> (hue: Double, saturation: Double, value: Double) {
        let high = c.max(), low = c.min(), delta = high - low
        guard delta > 1e-9 else { return (0, 0, high) }
        let sector: Double = if high == c.x {
            ((c.y - c.z) / delta).truncatingRemainder(dividingBy: 6)
        } else if high == c.y {
            (c.z - c.x) / delta + 2
        } else {
            (c.x - c.y) / delta + 4
        }
        return ((sector * 60 + 360).truncatingRemainder(dividingBy: 360), delta / high, high)
    }

    public static func rgb(hue: Double, saturation: Double, value: Double) -> RGB {
        let h = (hue.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 60
        let c = value * saturation
        let x = c * (1 - abs(h.truncatingRemainder(dividingBy: 2) - 1))
        let m = value - c
        let rgb: RGB = switch Int(h) {
        case 0: RGB(c, x, 0)
        case 1: RGB(x, c, 0)
        case 2: RGB(0, c, x)
        case 3: RGB(0, x, c)
        case 4: RGB(x, 0, c)
        default: RGB(c, 0, x)
        }
        return rgb + RGB(repeating: m)
    }

    /// Smallest angle between two hues, 0...180.
    public static func hueDistance(_ a: Double, _ b: Double) -> Double {
        let d = abs(a - b).truncatingRemainder(dividingBy: 360)
        return min(d, 360 - d)
    }
}

/// Lift, gamma, gain and the rest of a colourist's first page. Works on log-encoded values.
public struct Grade: Codable, Hashable, Sendable {
    public var lift: RGB
    public var gamma: RGB
    public var gain: RGB
    public var contrast: Double
    public var saturation: Double
    /// Warm (positive) or cool (negative), −1...1.
    public var temperature: Double
    /// Magenta (positive) or green (negative), −1...1.
    public var tint: Double
    /// Printer-light style exposure trim in stops, applied before the log curve.
    public var exposure: Double
    public var look: String
    public var lookStrength: Double

    public init(
        lift: RGB = .zero, gamma: RGB = .zero, gain: RGB = .zero, contrast: Double = 1, saturation: Double = 1,
        temperature: Double = 0, tint: Double = 0, exposure: Double = 0, look: String = "neutral",
        lookStrength: Double = 1
    ) {
        self.lift = lift
        self.gamma = gamma
        self.gain = gain
        self.contrast = contrast
        self.saturation = saturation
        self.temperature = temperature
        self.tint = tint
        self.exposure = exposure
        self.look = look
        self.lookStrength = lookStrength
    }

    public static let neutral = Grade()

    /// Middle grey in the log space: contrast turns around this value so exposure does not shift.
    public static let pivot = ColorScience.logEncode(Exposure.middleGrey)

    /// The balance part of the grade for one log-encoded colour. The GPU runs the same steps.
    public func apply(toLog value: RGB) -> RGB {
        var c = value
        c += RGB(temperature, 0, -temperature) * 0.06 + RGB(tint, -tint, tint) * 0.03
        c = (c - Self.pivot) * contrast + Self.pivot
        // Lift moves shadows and leaves highlights alone, gain does the reverse, gamma moves the middle.
        c += lift * 0.25 * (1 - simd_clamp(c, .zero, .one))
        c += gain * 0.25 * simd_clamp(c, .zero, .one)
        let middle = simd_clamp(c, .zero, .one)
        c += gamma * middle * (1 - middle)
        let grey = ColorScience.luminance(c)
        return RGB(repeating: grey) + (c - grey) * saturation
    }
}
