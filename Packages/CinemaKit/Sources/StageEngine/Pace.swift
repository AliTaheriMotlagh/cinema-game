import simd
import StageModel

/// How warm a device is, and what it lives on. Nobody sees that in a picture, but everybody holds it in their hands.
public struct Climate: Hashable, Sendable {
    /// In the words of the system: nominal, fair, serious, critical.
    public enum Heat: Int, Comparable, CaseIterable, Sendable {
        case cool, warm, hot, burning

        public static func < (a: Heat, b: Heat) -> Bool { a.rawValue < b.rawValue }
    }

    public var heat: Heat
    /// The battery is to last as long as it can.
    public var isSaving: Bool
    /// A fan or a large case carries the warmth away. Whatever has neither lies in a hand, or under a television.
    public var isCooled: Bool
    /// The most pictures a second that its screen can show.
    public var screenRate: Int

    public init(heat: Heat = .cool, isSaving: Bool = false, isCooled: Bool = false, screenRate: Int = 60) {
        self.heat = heat
        self.isSaving = isSaving
        self.isCooled = isCooled
        self.screenRate = max(screenRate, 1)
    }
}

/// How much goes on in front of the player's eyes.
public enum Bustle: Int, Comparable, CaseIterable, Sendable {
    /// Nobody can see the picture.
    case hidden
    /// A page lies over most of it.
    case behind
    /// The camera stands still or follows a film, and people breathe and speak.
    case calm
    /// Somebody walks about, or has a hand on the camera.
    case lively

    public static func < (a: Bustle, b: Bustle) -> Bool { a.rawValue < b.rawValue }
}

/// How often there is a new picture and how finely it is drawn. A picture nobody needs is only warmth.
public struct Pace: Hashable, Sendable {
    /// Pictures a second. None at all leaves the last one standing.
    public var rate: Int
    /// The share of the best number of lines that a picture is worked out with. It does not change with the bustle, because a
    /// picture with a new number of lines starts without any memory of the last one.
    public var share: Double
    /// The most lines that are handed to the screen, which stretches them over its glass for nothing.
    public var screenLines: Int
    /// Lamps may be brighter than white.
    public var goesPastWhite: Bool

    /// - Parameter isSmooth: the player would rather have smooth movement than a cool device.
    public init(_ bustle: Bustle, in climate: Climate, isSmooth: Bool = false) {
        let isWarm = climate.heat >= .warm || climate.isSaving, isHot = climate.heat >= .hot, isBurning = climate.heat == .burning
        var wanted: Int
        switch bustle {
        case .hidden: wanted = 0
        case .behind: wanted = isHot ? 10 : 15
        case .calm: wanted = isHot ? 20 : 30
        case .lively: wanted = isWarm ? 30 : climate.isCooled || isSmooth ? 60 : 40
        }
        if isBurning { wanted = min(wanted, 20) }
        rate = Self.even(wanted, on: climate.screenRate)
        share = climate.isCooled ? (isHot ? 0.6 : isWarm ? 0.7 : 0.8) : isBurning ? 0.44 : isHot ? 0.48 : isWarm ? 0.54 : 0.62
        screenLines = climate.isCooled ? (isWarm ? 1080 : 1440) : isWarm ? 800 : 960
        goesPastWhite = !isWarm
    }

    /// A screen shows every picture equally long only if their number goes into its own.
    static func even(_ wanted: Int, on screenRate: Int) -> Int {
        guard wanted > 0 else { return 0 }
        guard wanted < screenRate else { return screenRate }
        return (1 ... wanted).last { screenRate.isMultiple(of: $0) } ?? 1
    }
}

public extension CameraState {
    /// Whether whoever looks through it went somewhere or turned since the last picture. Somebody who only breathes sways a
    /// little, and that needs no more pictures than a tripod.
    func hasMoved(since last: CameraState, in seconds: Double) -> Bool {
        let time = Float(max(seconds, 0.001)), gone = simd_distance(position, last.position) / time
        let turned = max(abs(remainder(yaw - last.yaw, 2 * Float.pi)), abs(pitch - last.pitch)) / time
        return gone > 0.08 || turned > 0.04 || focalLength != last.focalLength
    }
}

/// Finds out how finely a device can draw at a pace without falling behind.
///
/// The graphics run slower when they have little to do, to stay cool, and then every picture takes them longer. So a
/// picture that takes half its time is no reason to draw more, and only one that nearly takes all of it is a reason to
/// draw less.
struct Fineness: Hashable, Sendable {
    private(set) var share = 1.0
    static let least = 0.6
    private var patience = 0

    /// - Parameters:
    ///   - taken: what the graphics needed for the last picture, in seconds.
    ///   - rate: how many pictures there are to be in a second.
    mutating func follow(taken: Double, rate: Int) {
        guard rate > 0, taken > 0 else { return }
        let whole = 1 / Double(rate), use = taken / whole
        if use > 0.86 {
            patience = min(patience, 0) - 1
            // One slow picture is an accident. Three are a habit.
            guard patience <= -3 else { return }
            share = max(Self.least, share - 0.1)
            patience = 0
        } else if use < 0.42 {
            patience = max(patience, 0) + 1
            guard patience >= 90, share < 1 else { return }
            share = min(1, share + 0.1)
            patience = 0
        } else {
            patience = 0
        }
    }

    mutating func startOver() { (share, patience) = (1, 0) }
}
