import FilmScience
import Foundation

/// A film stock or finished look: what a colourist loads before touching the wheels.
public struct FilmLook: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let note: String
    /// Log-space tints.
    public let shadow: RGB
    public let highlight: RGB
    public let blackLevel: Double
    public let saturation: Double
    public let contrast: Double
    /// Pushes warm and cool colours apart.
    public let separation: Double
    /// Extra glow of highlights through the red layer.
    public let halation: Double
    public let grain: Double
    public let grainSize: Double
    /// 0 clips like a sensor, 1 rolls off like film.
    public let shoulder: Double
    /// What white has become after the whole print has lain in a dye.
    public private(set) var dye = RGB.one
    /// 1 where only two strips of film saw the scene, one of them red and one of them green.
    public private(set) var twoStrip = 0.0
    /// The one colour that somebody has put on a dyed print by hand. It lands on whatever is deep red.
    public private(set) var paint = RGB.zero

    public static let all: [FilmLook] = [
        FilmLook(id: "neutral", name: "Neutral", note: "The scene as the camera saw it.",
                 shadow: .zero, highlight: .zero, blackLevel: 0, saturation: 1.18, contrast: 1.12, separation: 0,
                 halation: 0, grain: 0.12, grainSize: 1.3, shoulder: 0.25),
        FilmLook(id: "ember", name: "Ember 500", note: "Tungsten film pushed for night work. Warm lights, inky blues, visible grain.",
                 shadow: RGB(-0.012, -0.002, 0.018), highlight: RGB(0.018, 0.004, -0.016), blackLevel: 0.012,
                 saturation: 1.24, contrast: 1.18, separation: 0.12, halation: 0.05, grain: 0.5, grainSize: 1.7, shoulder: 0.8),
        FilmLook(id: "meadow", name: "Meadow 250", note: "Fine-grained daylight film. Clean skin, gentle greens.",
                 shadow: RGB(-0.004, 0.004, 0.004), highlight: RGB(0.012, 0.007, -0.006), blackLevel: 0.008,
                 saturation: 1.14, contrast: 1.12, separation: 0.05, halation: 0.03, grain: 0.35, grainSize: 1.4, shoulder: 0.8),
        FilmLook(id: "harbour", name: "Harbour", note: "Cool shadows against warm skin: the modern thriller.",
                 shadow: RGB(-0.030, 0.004, 0.026), highlight: RGB(0.022, 0.006, -0.018), blackLevel: 0,
                 saturation: 1.1, contrast: 1.2, separation: 0.3, halation: 0.02, grain: 0.25, grainSize: 1.3, shoulder: 0.6),
        FilmLook(id: "silverline", name: "Silverline", note: "Silver left in the print. Harsh contrast, colour drained away.",
                 shadow: RGB(-0.006, 0, 0.006), highlight: RGB(0.004, 0.002, 0), blackLevel: 0,
                 saturation: 0.45, contrast: 1.42, separation: 0, halation: 0.02, grain: 0.8, grainSize: 1.6, shoulder: 0.4),
        FilmLook(id: "postcard", name: "Postcard ’74", note: "A faded release print. Milky blacks and amber light.",
                 shadow: RGB(0.018, 0.002, -0.006), highlight: RGB(0.022, 0.008, -0.030), blackLevel: 0.045,
                 saturation: 0.98, contrast: 0.98, separation: 0.05, halation: 0.09, grain: 0.7, grainSize: 1.8, shoulder: 0.9),
        FilmLook(id: "nitrate", name: "Nitrate", note: "Black and white with deep blacks and glowing highlights.",
                 shadow: .zero, highlight: .zero, blackLevel: 0.004, saturation: 0, contrast: 1.32, separation: 0,
                 halation: 0.05, grain: 0.85, grainSize: 1.7, shoulder: 0.9),
        FilmLook(id: "amber", name: "Amber bath", note: "Black and white in a bath of yellow dye, for rooms where a lamp burns.",
                 shadow: .zero, highlight: .zero, blackLevel: 0.004, saturation: 0, contrast: 1.26, separation: 0,
                 halation: 0.05, grain: 0.85, grainSize: 1.7, shoulder: 0.9, dye: RGB(1, 0.8, 0.48)),
        FilmLook(id: "moon", name: "Blue bath", note: "Black and white in a bath of blue dye. Everybody knew that it was night.",
                 shadow: .zero, highlight: .zero, blackLevel: 0.004, saturation: 0, contrast: 1.26, separation: 0,
                 halation: 0.05, grain: 0.85, grainSize: 1.7, shoulder: 0.9, dye: RGB(0.36, 0.62, 1)),
        FilmLook(id: "cloak", name: "Blue bath, one red", note: "A blue print, and one red cloth on it that somebody has coloured on every single picture.",
                 shadow: .zero, highlight: .zero, blackLevel: 0.004, saturation: 0, contrast: 1.26, separation: 0,
                 halation: 0.05, grain: 0.85, grainSize: 1.7, shoulder: 0.9, dye: RGB(0.36, 0.62, 1), paint: RGB(1, 0.17, 0.09)),
        FilmLook(id: "sepia", name: "Brown bath", note: "Black and white in brown. It looks like an old photograph, and that is why it fits a story from long ago.",
                 shadow: .zero, highlight: .zero, blackLevel: 0.004, saturation: 0, contrast: 1.28, separation: 0,
                 halation: 0.05, grain: 0.85, grainSize: 1.7, shoulder: 0.9, dye: RGB(1, 0.86, 0.7)),
        FilmLook(id: "twostrip", name: "Two strips", note: "The colour of the twenties: one strip for red and one for green. A true blue is missing.",
                 shadow: .zero, highlight: RGB(0.008, 0.002, -0.004), blackLevel: 0.006, saturation: 1.2, contrast: 1.2, separation: 0,
                 halation: 0.04, grain: 0.7, grainSize: 1.7, shoulder: 0.9, twoStrip: 1),
        FilmLook(id: "threestrip", name: "Three strips", note: "The colour of the late thirties: red, green and blue on a strip each. Nothing in it is shy.",
                 shadow: RGB(0, -0.002, 0.004), highlight: RGB(0.010, 0.004, -0.008), blackLevel: 0.004, saturation: 1.52, contrast: 1.22, separation: 0.1,
                 halation: 0.04, grain: 0.45, grainSize: 1.5, shoulder: 0.9),
    ]

    public static func named(_ id: String) -> FilmLook { all.first { $0.id == id } ?? all[0] }
}

/// What the on-set monitor shows. Never recorded.
public struct Monitor: Hashable, Sendable {
    public enum View: Int32, CaseIterable, Sendable {
        case graded, log, falseColour, blackAndWhite, matte

        public var name: String {
            switch self {
            case .graded: "Look"
            case .log: "Log"
            case .falseColour: "False colour"
            case .blackAndWhite: "B&W"
            case .matte: "Matte"
            }
        }
    }

    public var view: View = .graded
    public var zebra: Double?
    public var peaking = false
    /// Shows anamorphic images as the sensor records them.
    public var isSqueezed = false
    /// Brightness of the look-around area outside the recorded frame.
    public var outsideDim: Double = 0.35
    public var fade: Double = 1

    public init() {}
}

/// Green-screen settings for the visual effects department.
public struct KeySettings: Codable, Hashable, Sendable {
    public var strength: Double = 1
    public var tolerance: Double = 0.18
    public var softness: Double = 0.25
    public var spill: Double = 0
    public var plateExposure: Double = 0
    public var plateBlur: Double = 0
    public var plateScale: Double = 1
    public var blackLift: Double = 0
    public var grainMatch: Double = 0

    public init() {}
}
