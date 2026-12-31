import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// The ring of a lens. Far away a finger's breadth is metres, and near by it is a hand, so the marks on it stand on a scale of its own.
public enum FocusScale {
    public static let near = 0.5, far = 12.0

    /// How far round the ring a distance stands, from 0 to 1.
    public static func share(of metres: Double) -> Double { log(min(far, max(near, metres)) / near) / log(far / near) }
    public static func metres(at share: Double) -> Double { near * pow(far / near, min(1, max(0, share))) }

    /// Metres from the first sharp thing to the last one. Nil where everything behind is sharp as well.
    static func depth(_ camera: CameraState, at metres: Double) -> Double? {
        let limits = Optics.depthOfField(focalLength: camera.focalLength, stop: camera.exposure.tStop, focus: metres, acceptableBlur: camera.format.acceptableBlur)
        return limits.far.isFinite ? limits.far - limits.near : nil
    }

    /// The same light through a wide open iris: what comes in too much is taken away behind the lens.
    static func opened(_ exposure: ExposureSettings, to stop: Double) -> ExposureSettings {
        var out = exposure
        guard stop < exposure.tStop else { return out }
        out.exposureIndex *= pow(stop / exposure.tStop, 2)
        out.tStop = stop
        return out
    }
}

/// One take on the ring, looked at ten times a second.
struct FocusWatch: Sendable {
    private(set) var sharp: [Double] = []
    private(set) var chase: [Double] = []
    /// Seconds without a break in which the eyes were soft, the longest of them.
    private(set) var worst = 0.0
    /// How often the ring turned back.
    private(set) var turns = 0
    private var soft = 0.0
    private var due = 0.0
    private var last: Double?
    private var way = 0.0

    /// 1 where nobody sees that it is soft, and 0 where everybody does.
    static func right(_ softness: Double) -> Double { Composition.falloff(softness, inside: 0 ... 1.4, softness: 4) }

    mutating func look(_ softness: Double, ring: Double, isWalking: Bool, at time: Double) {
        guard time >= due else { return }
        due = time + 0.1
        let right = Self.right(softness)
        if isWalking { chase.append(right) } else { sharp.append(right) }
        soft = right < 0.5 ? soft + 0.1 : 0
        worst = max(worst, soft)
        // A hand that trembles is no hand that looks for something.
        guard let before = last else { last = ring; return }
        guard abs(ring - before) > 0.012 else { return }
        let now = ring > before ? 1.0 : -1
        if way != 0, now != way { turns += 1 }
        (way, last) = (now, ring)
    }

    private var seconds: Double { Double(sharp.count + chase.count) * 0.1 }

    /// `knew` is whether somebody knew before the take how little would be sharp. Nil when nobody asked.
    func notes(knew: Bool?) -> [SheetNote] {
        let still = TakeSheet.mean(sharp), search = Double(turns) / max(seconds, 1) * 10
        var out = [
            SheetNote(
                "Sharp eyes", still, say("\(still * 100, digits: 0)% while they stayed in place"), weight: 3,
                good: "The eyes were there, all the way. You looked at them and not at the ring.", bad: "I saw an ear, and then the wall behind it. Stay with the eyes, nobody looks at an ear."
            ),
            SheetNote(
                "The longest soft moment", TakeSheet.near(worst, 0, within: 0.5, gone: 4), worst < 0.05 ? "Not a moment".said : say("\(worst, digits: 1) seconds"), weight: 1.5,
                good: "Nobody in the cinema will rub their eyes.", bad: "For a while everything was soft. When you have lost them, go to the next mark on the ring, and do not search."
            ),
            SheetNote(
                "A quiet ring", TakeSheet.near(search, 0, within: 1.6, gone: 8), turns == 1 ? "Turned back once".said : say("Turned back \(turns) times"), weight: 1,
                good: "Your hand was calm, and nobody saw the ring turn.", bad: "You were looking for it, forwards and back. Everybody sees that before they see that it was soft."
            ),
        ]
        if chase.count > 5 {
            let share = TakeSheet.mean(chase)
            out.append(SheetNote(
                "Sharp while they walked", share, say("\(share * 100, digits: 0)% while they walked"), weight: 2.5,
                good: "You turned while they walked. That is all there is to it, and hardly anybody can do it.", bad: "You turned when they had arrived. Begin with their first step, and be there with their last."
            ))
        }
        if let knew {
            out.append(SheetNote(
                "How much is sharp", knew ? 1 : 0, knew ? "Known before the take".said : "Guessed".said, weight: 0.75,
                good: "You knew how little you had.", bad: "Ask yourself before every take how much is sharp: the lens, the iris, the distance."
            ))
        }
        return out
    }
}
