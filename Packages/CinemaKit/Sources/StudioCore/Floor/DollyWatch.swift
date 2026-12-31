import Foundation
import simd
import StageModel
import Wording

/// A quarter of a ton on wheels. The hands are ahead of it and it comes after them, so it has to be stopped before it is there.
public struct DollyMass: Sendable {
    /// Metres from the first mark, and metres a second.
    public private(set) var along = 0.0
    public private(set) var speed = 0.0
    /// It has run into the wedge at the end of the rails.
    public private(set) var hasBumped = false

    /// How fast it follows, and how much two arms can do to it, in metres a second for every second.
    static let haste = 3.0, strength = 1.8

    public init(along: Double = 0) { self.along = along }

    public mutating func step(_ dt: Double, hands: Double, way: ClosedRange<Double>) {
        let pull = Self.haste * Self.haste * (hands - along) - 2 * Self.haste * speed
        speed += min(Self.strength, max(-Self.strength, pull)) * dt
        along += speed * dt
        guard !way.contains(along) else { return }
        if along > way.upperBound, speed > 0.05 { hasBumped = true }
        (along, speed) = (min(way.upperBound, max(way.lowerBound, along)), 0)
    }

    /// Where the hands have to be so that it goes this way: a place, how fast it is there, and how that changes.
    static func hands(for place: Double, _ speed: Double, _ change: Double) -> Double { place + (2 * haste * speed + change) / (haste * haste) }
}

/// One push, looked at thirty times a second.
struct DollyWatch: Sendable {
    /// Metres between the two marks.
    let length: Double
    /// When the word was said with which it begins, when the hands began, when the last word came, and when it stood.
    private(set) var cue: Double?
    private(set) var began: Double?
    private(set) var end: Double?
    private(set) var arrived: Double?
    private(set) var last = 0.0
    private(set) var hasBumped = false
    private var speeds: [Double] = []
    private var jolts: [Double] = []
    private var before = 0.0
    private var due = 0.0

    init(length: Double) { self.length = length }

    mutating func hear(from: Bool, to: Bool, at time: Double) {
        if from, cue == nil { cue = time }
        if to, end == nil { end = time }
    }

    mutating func look(_ dolly: DollyMass, at time: Double) {
        last = dolly.along
        hasBumped = hasBumped || dolly.hasBumped
        if began == nil, dolly.along > 0.04 { began = time }
        let gap = abs(dolly.along - length)
        if arrived == nil, gap < 0.12, abs(dolly.speed) < 0.06 { arrived = time }
        guard time >= due else { return }
        if due > 0, began != nil {
            jolts.append(abs(dolly.speed - before) / 0.1)
            if dolly.along > length * 0.2, dolly.along < length * 0.8 { speeds.append(dolly.speed) }
        }
        (due, before) = (time + 0.1, dolly.speed)
    }

    /// How uneven the middle of the way was: 0 is a ruler.
    private var wobble: Double {
        guard speeds.count > 2 else { return 1 }
        let mean = TakeSheet.mean(speeds)
        guard mean > 0.02 else { return 1 }
        return TakeSheet.mean(speeds.map { ($0 - mean) * ($0 - mean) }).squareRoot() / mean
    }

    /// The hardest jolt, without the one that a single moment makes.
    private var jolt: Double { jolts.sorted().dropLast(2).last ?? 0 }

    /// `knew` is whether somebody knew what comes under the rails. Nil when nobody asked.
    func notes(knew: Bool?) -> [SheetNote] {
        // Nobody gets a quarter of a ton moving in no time at all.
        let late = began.flatMap { start in cue.map { start - $0 - 0.4 } }, off = last - length, wait = arrived.flatMap { there in end.map { there - $0 } }
        var out = [
            SheetNote(
                "On the word|the dolly", late.map { TakeSheet.near($0, 0, within: 0.6, gone: 3.2) } ?? 0,
                late.map { abs($0) < 0.5 ? "With the word".said : $0 > 0 ? say("\($0, digits: 1) seconds late") : say("\(-$0, digits: 1) seconds early") } ?? "It never began".said, weight: 2,
                good: "You began with the word. So it was the word that moved the camera, and not you.", bad: "The camera moves because somebody has said something. Listen for it, and lean into the bar with the first syllable."
            ),
            SheetNote(
                "An even push", TakeSheet.near(wobble, 0, within: 0.22, gone: 0.9), wobble < 0.22 ? "Like on a string".said : "Faster and slower".said, weight: 2.5,
                good: "As even as a clock. Nobody will notice that they have come nearer.", bad: "Faster, slower, faster. The audience feels every one of your steps. One long breath, from mark to mark."
            ),
            SheetNote(
                "On the mark|the dolly", hasBumped ? 0 : TakeSheet.near(off, 0, within: 0.05, gone: 0.45), hasBumped ? "Against the wedge".said : say("\(abs(off) * 100, digits: 0) cm beside it"), weight: 2.5,
                good: "On the mark, to the finger. Mina can close her eyes.", bad: off > 0 ? "Past the mark. She weighs a quarter of a ton, so stop her before you are there." : "Short of the mark. The picture that I wanted was one step further on."
            ),
            SheetNote(
                "A soft stop", TakeSheet.near(jolt, 0, within: 0.45, gone: 1.7), jolt < 0.45 ? "No jolt".said : "A jolt in the picture".said, weight: 1.5,
                good: "Nobody could say when it began and when it stopped.", bad: "I nearly fell off. Begin with your weight, and stop with your weight, and never with your arms."
            ),
        ]
        if end != nil {
            out.append(SheetNote(
                "There in time", wait.map { TakeSheet.near($0, -0.4, within: 1.2, gone: 4.5) } ?? 0,
                wait.map { (-1.6 ... 0.8).contains($0) ? "With the last word".said : $0 > 0 ? say("\($0, digits: 1) seconds late") : say("\(-$0, digits: 1) seconds early") } ?? "It never arrived".said, weight: 1.5,
                good: "You were there when it mattered.", bad: (wait ?? 1) > 0 ? "The word was said, and we were still on our way." : "We were there long before the word. Then it is only a camera that stands."
            ))
        }
        if let knew {
            out.append(SheetNote(
                "The rails", knew ? 1 : 0, knew ? "Level|the rails".said : "Not level".said, weight: 0.75,
                good: "The rails were level. That is half of a good push.", bad: "First level, then straight. On a slope it rolls by itself, with a camera and somebody on it."
            ))
        }
        return out
    }
}
