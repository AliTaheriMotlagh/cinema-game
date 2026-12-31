import FilmScience
import Foundation
import simd

/// A lamp you can order from the lighting truck. Output figures are typical of the real thing.
public struct Fixture: Codable, Hashable, Identifiable, Sendable {
    public enum Shape: String, Codable, Sendable { case spot, panel, tube, lantern }

    public let id: String
    public let name: String
    public let note: String
    public let shape: Shape
    /// Size of the glowing face in metres.
    public let width: Double
    public let height: Double
    /// Total light out of the front, in lumens.
    public let lumens: Double
    /// Full beam angle in degrees, narrowest to widest.
    public let beam: ClosedRange<Double>
    public let kelvin: ClosedRange<Double>
    public let isFullColour: Bool
    public let watts: Double
    public let dayRate: Int

    public static let all: [Fixture] = [
        Fixture(id: "pocket", name: "150 W Pocket spot", note: "Tiny, tight and hard. Picks out an eye or a prop.",
                shape: .spot, width: 0.06, height: 0.06, lumens: 1500, beam: 6...40, kelvin: 3200...3200,
                isFullColour: false, watts: 150, dayRate: 35),
        Fixture(id: "fresnel650", name: "650 W Fresnel", note: "The classic tungsten spot: warm, hard, focusable.",
                shape: .spot, width: 0.12, height: 0.12, lumens: 9000, beam: 10...55, kelvin: 3200...3200,
                isFullColour: false, watts: 650, dayRate: 25),
        Fixture(id: "fresnel2k", name: "2 kW Fresnel", note: "Warm and strong. A lamp through a window or a stage key.",
                shape: .spot, width: 0.25, height: 0.25, lumens: 40000, beam: 12...55, kelvin: 3200...3200,
                isFullColour: false, watts: 2000, dayRate: 60),
        Fixture(id: "daylight1200", name: "1.2 kW Daylight", note: "Blue-white punch that stands up to a sunny window.",
                shape: .spot, width: 0.2, height: 0.2, lumens: 70000, beam: 8...50, kelvin: 5600...5600,
                isFullColour: false, watts: 1200, dayRate: 160),
        Fixture(id: "daylight4k", name: "4 kW Daylight", note: "Fakes the sun through a window or a moon over a street.",
                shape: .spot, width: 0.32, height: 0.32, lumens: 320_000, beam: 10...55, kelvin: 5600...5600,
                isFullColour: false, watts: 4000, dayRate: 420),
        Fixture(id: "panel", name: "1×1 LED panel", note: "Small soft source. Dial any white from candle to skylight.",
                shape: .panel, width: 0.3, height: 0.3, lumens: 6000, beam: 110...110, kelvin: 2700...6500,
                isFullColour: false, watts: 100, dayRate: 45),
        Fixture(id: "softbox", name: "Softbox 1.2 m", note: "Big, gentle window-like light that wraps round a face.",
                shape: .panel, width: 1.2, height: 1.2, lumens: 26000, beam: 120...120, kelvin: 2700...6500,
                isFullColour: false, watts: 600, dayRate: 120),
        Fixture(id: "book", name: "Book light 2.4 m", note: "Bounced, then diffused. The softest key on the truck.",
                shape: .panel, width: 2.4, height: 2.4, lumens: 42000, beam: 130...130, kelvin: 2700...6500,
                isFullColour: false, watts: 1200, dayRate: 260),
        Fixture(id: "tube", name: "LED tube 1.2 m", note: "A glowing line in any colour. Hides behind furniture.",
                shape: .tube, width: 1.2, height: 0.045, lumens: 3200, beam: 150...150, kelvin: 2000...10000,
                isFullColour: true, watts: 60, dayRate: 40),
        Fixture(id: "lantern", name: "Paper lantern", note: "Glows in every direction. Hang it over a table.",
                shape: .lantern, width: 0.55, height: 0.55, lumens: 5000, beam: 360...360, kelvin: 2700...6500,
                isFullColour: false, watts: 150, dayRate: 20),
    ]

    public static func named(_ id: String) -> Fixture { all.first { $0.id == id } ?? all[0] }
}

/// Cloth in a frame, held in front of a lamp.
public enum Diffusion: String, Codable, CaseIterable, Sendable {
    case none, quarter, half, full

    /// Stops of light lost.
    public var loss: Double {
        switch self {
        case .none: 0
        case .quarter: 0.7
        case .half: 1.2
        case .full: 2
        }
    }

    /// Edge of the frame in metres.
    public var frameSize: Double {
        switch self {
        case .none: 0
        case .quarter: 0.6
        case .half: 1.0
        case .full: 1.2
        }
    }

    public var name: String {
        switch self {
        case .none: "Bare"
        case .quarter: "¼ grid cloth"
        case .half: "½ grid cloth"
        case .full: "Full grid cloth"
        }
    }
}

/// One lamp, placed and set.
public struct FilmLight: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var fixture: String
    public var position: SIMD3<Float>
    public var yaw: Float
    public var pitch: Float
    public var dimmer: Double
    public var kelvin: Double
    /// Green (positive) to magenta (negative) in stops.
    public var tint: Double
    /// Hue in degrees and strength of a colour gel or RGB setting.
    public var hue: Double
    public var saturation: Double
    public var beam: Double
    public var diffusion: Diffusion
    /// Honeycomb that keeps soft light from spilling sideways.
    public var hasGrid: Bool
    public var isOn: Bool
    /// Where the stand meets the floor when it no longer stands upright. Nil means straight below.
    public var foot: SIMD3<Float>?

    public init(
        id: String, name: String, fixture: String, position: SIMD3<Float>, target: SIMD3<Float>,
        dimmer: Double = 1, kelvin: Double? = nil, tint: Double = 0, hue: Double = 0, saturation: Double = 0,
        beam: Double? = nil, diffusion: Diffusion = .none, hasGrid: Bool = false, isOn: Bool = true
    ) {
        let kind = Fixture.named(fixture)
        self.id = id
        self.name = name
        self.fixture = fixture
        self.position = position
        let d = target - position
        yaw = atan2(-d.x, -d.z)
        pitch = atan2(d.y, (d.x * d.x + d.z * d.z).squareRoot())
        self.dimmer = dimmer
        self.kelvin = min(max(kelvin ?? 5600, kind.kelvin.lowerBound), kind.kelvin.upperBound)
        self.tint = tint
        self.hue = hue
        self.saturation = saturation
        self.beam = beam ?? (kind.beam.lowerBound + kind.beam.upperBound) / 2
        self.diffusion = diffusion
        self.hasGrid = hasGrid
        self.isOn = isOn
    }

    public var kind: Fixture { .named(fixture) }

    /// How far a stand that falls has taken the lamp with it.
    public var lean: simd_quatf? {
        guard let foot else { return nil }
        let way = position - foot, long = simd_length(way)
        return long > 1e-3 ? simd_quatf(from: SIMD3(0, 1, 0), to: way / long) : nil
    }

    public var direction: SIMD3<Float> {
        let upright = SIMD3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
        return lean.map { $0.act(upright) } ?? upright
    }

    public var orientation: simd_quatf {
        let upright = simd_quatf(angle: yaw, axis: SIMD3(0, 1, 0)) * simd_quatf(angle: pitch, axis: SIMD3(1, 0, 0))
        return lean.map { $0 * upright } ?? upright
    }

    public mutating func aim(at target: SIMD3<Float>) {
        let d = target - position
        yaw = atan2(-d.x, -d.z)
        pitch = atan2(d.y, (d.x * d.x + d.z * d.z).squareRoot())
    }

    public var isSoftened: Bool { diffusion != .none && kind.shape == .spot }

    /// Size of what the subject actually sees glowing.
    public var faceSize: SIMD2<Double> {
        isSoftened ? SIMD2(repeating: diffusion.frameSize) : SIMD2(kind.width, kind.height)
    }

    /// Where the glowing face is: a diffusion frame stands in front of its lamp.
    public var facePosition: SIMD3<Float> {
        isSoftened ? position + direction * Float(diffusion.frameSize * 0.5) : position
    }

    /// Brightness on the axis, in candela.
    public var candela: Double {
        guard isOn else { return 0 }
        let output = kind.lumens * dimmer * pow(2, -diffusion.loss)
        switch kind.shape {
        case .spot where !isSoftened:
            // Focusing the lamp squeezes the same light into a tighter cone; the housing wastes some of it.
            let half = beam / 2 * .pi / 180
            return output * 0.42 / (2 * .pi * (1 - cos(half)))
        case .lantern:
            return output / (4 * .pi)
        default:
            return output / .pi
        }
    }

    public var colour: RGB {
        let white = ColorScience.lampColor(kelvin: kelvin, tint: tint)
        guard saturation > 0 else { return white }
        let gel = ColorScience.rgb(hue: hue, saturation: 1, value: 1)
        let mixed = white * simd_mix(RGB(repeating: 1), gel, RGB(repeating: saturation))
        // A gel only removes light, but a colour lamp is driven back up to a useful level.
        return mixed / max(ColorScience.luminance(mixed), 0.08) * 0.8
    }

    /// Illuminance the lamp would give at a distance on its axis with nothing in the way, in lux.
    public func illuminance(at distance: Double) -> Double {
        let area = faceSize.x * faceSize.y
        return candela / (distance * distance + area / .pi)
    }
}

/// Frames and boards the grip department sets.
public struct GripPiece: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case flag, bounce, silk

        public var name: String {
            switch self {
            case .flag: "Black flag"
            case .bounce: "White bounce"
            case .silk: "Overhead silk"
            }
        }

        public var note: String {
            switch self {
            case .flag: "Cuts light off a wall or a lens. Close to a face it deepens the shadow side."
            case .bounce: "Returns light into the shadows, softly and for free."
            case .silk: "Stretched above actors to turn hard sun into soft light."
            }
        }
    }

    public var id: String
    public var kind: Kind
    public var position: SIMD3<Float>
    public var yaw: Float
    public var pitch: Float
    public var width: Float
    public var height: Float

    public init(id: String, kind: Kind, position: SIMD3<Float>, target: SIMD3<Float>, width: Float = 1.2, height: Float = 1.2) {
        self.id = id
        self.kind = kind
        self.position = position
        let d = target - position
        yaw = atan2(-d.x, -d.z)
        pitch = atan2(d.y, (d.x * d.x + d.z * d.z).squareRoot())
        self.width = width
        self.height = height
    }

    /// The cloth is in the way of a look from here to there.
    public func stands(between a: SIMD3<Float>, and b: SIMD3<Float>) -> Bool {
        let back = orientation.inverse, from = back.act(a - position), to = back.act(b - position)
        guard from.z * to.z < 0 else { return false }
        let at = from + (to - from) * (from.z / (from.z - to.z))
        return abs(at.x) < width / 2 && abs(at.y) < height / 2
    }

    public var orientation: simd_quatf {
        simd_quatf(angle: yaw, axis: SIMD3(0, 1, 0)) * simd_quatf(angle: pitch, axis: SIMD3(1, 0, 0))
    }

    public var normal: SIMD3<Float> { orientation.act(SIMD3(0, 0, -1)) }
}
