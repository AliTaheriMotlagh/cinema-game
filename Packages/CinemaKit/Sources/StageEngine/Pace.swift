import Foundation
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
/// The graphics of a phone choose their own speed: just fast enough for what there is to do, to stay cool. Whatever they draw,
/// they are busy for about 70 % of the time, and for nearly all of it in the first seconds after somebody wants more pictures.
/// So the time that a picture takes says nothing. A device is too slow when its pictures keep coming late although it never
/// rests between them, and that for longer than it needs to get going.
public struct Fineness: Hashable, Sendable {
    public private(set) var share = 1.0
    public static let least = 0.6
    /// Seconds for which the graphics have to be behind before the pictures get coarser.
    public static let patience = 5.0
    /// What a picture took lately, and how long after the last one it was ready, in seconds.
    private var taken = 0.0, gap = 0.0
    private var late = 0.0, calm = 0.0
    /// Seconds in time until finer pictures are tried again. A try that fails makes them more.
    private var pause = 15.0
    private var isTried = false

    public init() {}

    /// - Parameters:
    ///   - picture: what the graphics needed for the last picture, in seconds.
    ///   - since: how long after the one before it was ready.
    ///   - rate: how many pictures there are to be in a second.
    public mutating func follow(_ picture: Double, since: Double, rate: Int) {
        guard rate > 0, picture > 0, since > 0 else { return }
        // Nobody wanted a picture for a while, so none was late.
        guard since < 0.4 else { (taken, gap, late) = (0, 0, 0); return }
        let blend = gap == 0 ? 1 : 1 - exp(-since / 0.5), whole = 1 / Double(rate)
        taken += (picture - taken) * blend
        gap += (since - gap) * blend
        if gap > whole * 1.1, taken > gap * 0.93 {
            (late, calm) = (late + since, 0)
            guard late > Self.patience, share > Self.least else { return }
            if isTried { pause = min(pause * 2, 240) }
            // Twice as many dots take twice as long.
            let fitting = share * (whole * 0.95 / taken).squareRoot()
            change(to: min(share - 0.1, fitting), isTried: false)
        } else {
            late = max(0, late - since)
            calm += since
            guard share < 1, calm > pause else { return }
            change(to: share + 0.1, isTried: true)
        }
    }

    private mutating func change(to new: Double, isTried: Bool) {
        share = min(1, max(Self.least, (new * 10 + 0.001).rounded(.down) / 10))
        (taken, gap, late, calm, self.isTried) = (0, 0, 0, 0, isTried)
    }

    mutating func startOver() { self = Fineness() }
}
