import FilmScience
import Foundation
import simd
import StageModel

/// What the camera does while they play. Every move is a function of the clock of the scene, so it is the same one on the set, in slow motion and in
/// the film that somebody takes home.
extension InsideScene {
    /// From when until when one sees the same picture.
    public func piece(_ version: Version, at time: Double) -> ClosedRange<Double> {
        let range = work.range, now = picture(version, at: time)
        let edges: [Double] = switch version[.cuts] {
        case "never": []
        case "fast": Array(stride(from: 0, through: range.upperBound, by: 0.9))
        case "speaker", "listener": (work.performance?.lines ?? []).map { $0.line.time - 0.25 }
        default: work.cuts.map(\.time)
        }
        let inside = edges.filter { $0 > range.lowerBound && $0 < range.upperBound }.sorted()
        let from = inside.last { $0 <= time && picture(version, at: $0 - 0.01) != now } ?? range.lowerBound
        let to = inside.first { $0 > time && picture(version, at: $0 + 0.01) != now } ?? range.upperBound
        return min(from, time) ... max(to, time)
    }

    /// The moves for which somebody lays rails. For the others nobody but the operator does anything.
    static let rails: Set<String> = ["push", "pull", "vertigo", "circle"]

    /// The camera of a version on its way. `marks` is where everybody was when they last stood still, so that no rail runs after somebody who only
    /// leans over.
    func moved(_ camera: CameraState, _ version: Version, at time: Double, people: People, marks: People? = nil) -> CameraState {
        guard version[.move] != Version.film else { return camera }
        let piece = piece(version, at: time)
        return shaken(rolled(camera, version, at: time, in: piece, people: people, marks: marks), version, at: time, in: piece)
    }

    /// What the grip does. `piece` is from when until when one sees this picture.
    func rolled(_ camera: CameraState, _ version: Version, at time: Double, in piece: ClosedRange<Double>, people: People, marks: People?) -> CameraState {
        let way = version[.move]
        guard Self.rails.contains(way) else { return camera }
        // The rails lead to the one whom the picture was about when it began, or to whatever is sharp when nobody is there.
        let about = subject(version, at: min(piece.lowerBound + 0.02, piece.upperBound)), since = time - piece.lowerBound, long = piece.upperBound - piece.lowerBound
        let seen = people[about].flatMap { face in CameraGeometry(camera).project(face.eyes).flatMap { (0.02 ... 0.98).contains($0.frame.x) && (0.02 ... 0.98).contains($0.frame.y) ? (face.eyes, $0.frame) : nil } }
        let (goal, eyes) = seen ?? (camera.position + camera.forward * Float(camera.focusDistance), SIMD2(0.5, 0.5))
        var c = camera
        /// Along the line from the lens to the eyes nothing stands in the way, as long as nobody rolls backwards.
        func roll(to share: Double, isZoomed: Bool = false) {
            let back = camera.position - goal, far = Double(simd_length(back)), share = min(1, max(share, 0.5 / max(far, 0.5), isZoomed ? 15 / camera.focalLength : 0))
            c.position = goal + back * Float(share)
            if isZoomed { c.focalLength = camera.focalLength * share }
            // Nearer by, a face at the edge would fall out of the picture.
            Operator.compose(&c, on: goal, at: isZoomed ? eyes : simd_mix(SIMD2(0.5, 0.42), eyes, SIMD2(repeating: share)))
        }
        switch way {
        // As fast as it takes to get there within one picture, and never faster than somebody walks slowly.
        case "push": roll(to: 1 - 0.45 * since / max(6, long))
        case "pull": roll(to: 0.55 + 0.45 * since / max(6, long))
        case "vertigo": roll(to: 1 - 0.55 * Self.tide(since), isZoomed: true)
        default:
            let still = seen == nil ? goal : marks?[about]?.eyes ?? goal, other = (marks ?? people).first { $0.key != about }?.value, swing = Float(sin(2 * .pi * since / 15))
            let turn = swing * arc(swing < 0 ? -1 : 1, camera.position, still, past: other)
            c.position = goal + simd_quatf(angle: turn, axis: SIMD3(0, 1, 0)).act(camera.position - goal)
            Operator.compose(&c, on: goal, at: eyes)
        }
        c.roll = camera.roll
        c.focusDistance = Operator.focusDistance(c, to: goal)
        return c
    }

    /// What the operator does: the camera on a shoulder, and the one that is torn round. Without a `piece` nobody sees this picture.
    func shaken(_ camera: CameraState, _ version: Version, at time: Double, in piece: ClosedRange<Double>?) -> CameraState {
        var c = camera
        switch version[.move] {
        case "hand":
            let sway = CameraSupport.handheld.sway(at: time)
            c.position += c.orientation.act(sway.offset * 2.2)
            (c.yaw, c.pitch, c.roll) = (c.yaw + sway.turn.x * 2.2, c.pitch + sway.turn.y * 2.2, c.roll + sway.turn.z * 2.2)
        case "whip":
            guard let piece else { break }
            // It leaves faster and faster and comes to rest slower and slower, always round the same way.
            let since = time - piece.lowerBound, left = piece.upperBound - time
            if piece.upperBound < work.range.upperBound, left < 0.16 { c.yaw += Self.whip * Float(pow(1 - left / 0.16, 2)) }
            if piece.lowerBound > work.range.lowerBound, since < 0.24 { c.yaw -= Self.whip * Float(pow(1 - since / 0.24, 2)) }
        default: break
        }
        return c
    }

    /// The camera tears round so fast that no hand can follow it slowly.
    func isWhipping(_ version: Version, at time: Double) -> Bool {
        guard version[.move] == "whip" else { return false }
        let piece = piece(version, at: time)
        return piece.upperBound - time < 0.2 || time - piece.lowerBound < 0.5
    }

    /// How far a camera turns away in a whip pan, in radians.
    private static let whip: Float = 0.9

    /// There in three seconds, a moment of rest, and back again, because nobody can stay without any ground for long.
    private static func tide(_ since: Double) -> Double {
        let (go, stay) = (3.0, 1.4), at = max(0, since - 0.4).truncatingRemainder(dividingBy: 2 * (go + stay))
        return Ease.smoother(at < go ? at / go : at < go + stay ? 1 : max(0, 1 - (at - go - stay) / go))
    }

    /// How far a camera can go round somebody on one side, in radians, before a wall, a table or somebody else is in its way.
    private func arc(_ side: Float, _ from: SIMD3<Float>, _ eyes: SIMD3<Float>, past other: Landmarks?) -> Float {
        var out: Float = 0
        for turn in stride(from: Float(0.1), through: 0.6, by: 0.1) {
            let place = eyes + simd_quatf(angle: turn * side, axis: SIMD3(0, 1, 0)).act(from - eyes)
            guard simd_distance(fitted(place), place) < 0.05, !props.block(place, eyes), passes(place, eyes), hides(other, from: place, eyes) == 0 else { break }
            out = turn
        }
        return out
    }
}
