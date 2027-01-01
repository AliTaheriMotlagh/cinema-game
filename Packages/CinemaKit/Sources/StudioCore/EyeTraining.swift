import FilmScience
import Foundation
import simd
import StageModel

/// Practice without an end: the film, and beside it the same moment with one thing changed. What is it? Whoever sees that at once can also ask for it on a
/// set. Every round of questions has a number, and the same number always asks the same.
public struct EyeTraining: Hashable, Sendable {
    /// One of the questions.
    public struct Question: Hashable, Sendable {
        public let scene: String
        /// The moment, as a share of the scene.
        public let share: Double
        /// What has been changed.
        public let answer: Variation
        /// Four things that it could be.
        public let ways: [Variation]
        /// The version with this one change.
        public var version: Version { var out = Version(); out[answer.station] = answer.way; return out }
    }

    public static let length = 5
    /// What is written down about it in the player's progress.
    public static let record = "eye.change"
    /// What can be seen in a picture that stands still.
    static let stations: [Variation.Station] = [.light, .camera, .lens, .hour, .print]

    public let seed: UInt64
    /// Each question comes from another scene of a real film.
    public let scenes: [String]

    public init(seed: UInt64) {
        self.seed = seed
        var dice = Dice(seed: seed &* 31 &+ 7)
        scenes = Array(Story.films.flatMap(\.scenes).map(\.id).shuffled(using: &dice).prefix(Self.length))
    }

    /// Out of a hundred.
    public static func score(right: Int, of count: Int = length) -> Int { count == 0 ? 0 : Int((Double(right) / Double(count) * 100).rounded()) }

    /// A question about a scene. The first ones are about different things, and towards the end one has to tell two kinds of light from each other.
    public func question(_ i: Int, in scene: InsideScene, troupe: Troupe) -> Question? {
        var dice = Dice(seed: seed &* 131 &+ UInt64(i) &* 17 &+ 3)
        let id = scene.work.script.id, shares = (2 ... 8).map { Double($0) / 10 }.shuffled(using: &dice)
        // What belongs to the two pictures: which of them they are, and whether anybody can see it.
        struct Seen { var way: Variation; var side: Beside.Side }
        // There are many kinds of light, of places for a camera and of prints, but only two lenses: nothing to tell apart at the end.
        let isLast = i == Self.length - 1, stations = Self.stations.shuffled(using: &dice)
        for station in isLast ? stations.filter({ $0 != .lens && $0 != .hour }) + [.lens, .hour] : stations {
            for share in shares {
                guard let film = Beside.side(scene, troupe, Keepsake(version: Version()), at: share), Self.hasFace(film, scene) else { continue }
                /// The ways of a station that somebody can see here, each with its picture.
                func seen(_ station: Variation.Station) -> [Seen] {
                    scene.variations(station).dropFirst().filter { $0.way != Variation.hand }.compactMap { way in
                        var version = Version()
                        version[station] = way.way
                        // Where another hour comes along with a lamp, two things have been changed.
                        guard scene.settled(version).changed == [station], let side = Beside.side(scene, troupe, Keepsake(version: version), at: share), Self.hasFace(side, scene), Self.differ(film, side, station, scene) else { return nil }
                        return Seen(way: way, side: side)
                    }
                }
                let here = seen(station).shuffled(using: &dice)
                for one in here {
                    let alike = here.filter { $0.way != one.way && Self.differ($0.side, one.side, station, scene) }.map(\.way)
                    let others = Self.stations.filter { $0 != station }.flatMap { seen($0).map(\.way) }.filter { !Self.isMixedUp($0, one.way) }.shuffled(using: &dice)
                    // Two at most from any other station, or the question gives itself away.
                    var wrong = Array(alike.prefix(i < 2 ? 1 : i < 4 ? 2 : 3))
                    for other in others where wrong.count < 3 && wrong.count(where: { $0.station == other.station }) < 2 { wrong.append(other) }
                    wrong += alike.filter { !wrong.contains($0) }.prefix(3 - wrong.count)
                    guard wrong.count == 3, !isLast || !alike.isEmpty else { continue }
                    return Question(scene: id, share: share, answer: one.way, ways: (wrong + [one.way]).shuffled(using: &dice))
                }
            }
        }
        return nil
    }

    /// Two answers of which both could be right: by night the lamps hang elsewhere as well, and from near a face is as large as through a long lens.
    public static func isMixedUp(_ a: Variation, _ b: Variation) -> Bool {
        func has(_ one: Variation.Station, _ other: Variation.Station) -> Bool { [a.station, b.station].contains(one) && [a.station, b.station].contains(other) }
        if has(.hour, .light) || has(.hour, .print) { return true }
        return has(.camera, .lens) && [a, b].contains { $0.station == .camera && !["low", "high", "tilted"].contains($0.way) }
    }

    /// Somebody can be seen in it, and large enough.
    private static func hasFace(_ side: Beside.Side, _ scene: InsideScene) -> Bool {
        let lens = CameraGeometry(side.setup.camera)
        return side.people.values.contains { one in
            guard let eyes = lens.project(one.eyes)?.frame, let top = lens.project(one.headTop)?.frame, let chin = lens.project(one.chin)?.frame else { return false }
            return (0.05 ... 0.95).contains(eyes.x) && (0.03 ... 0.95).contains(eyes.y) && abs(chin.y - top.y) > 0.05 && !scene.isCovered(side.setup.camera.position, one.eyes)
        }
    }

    /// Whether somebody sees the difference, when only this has been changed.
    static func differ(_ a: Beside.Side, _ b: Beside.Side, _ station: Variation.Station, _ scene: InsideScene) -> Bool {
        let (one, other) = (a.setup.camera, b.setup.camera)
        switch station {
        case .light:
            return a.people.contains { id, body in
                guard let was = main(a.setup.state.lights, on: body), let now = main(b.setup.state.lights, on: b.people[id] ?? body) else { return false }
                return simd_dot(was, now) < 0.76
            }
        case .camera:
            if abs(one.roll - other.roll) > 0.1 { return true }
            return simd_dot(one.forward, other.forward) < 0.966 || simd_distance(one.position, other.position) > 0.9
        case .lens: return max(one.focalLength / other.focalLength, other.focalLength / one.focalLength) > 1.5
        case .hour:
            let (was, now) = (a.setup.state.atmosphere, b.setup.state.atmosphere)
            return abs(was.hour - now.hour) > 2.4 || abs(was.haze - now.haze) > 0.4 || abs(was.wetness - now.wetness) > 0.6
        case .print: return a.setup.grade != b.setup.grade
        case .move, .acting, .cuts: return false
        }
    }

    /// Where the strongest lamp on a face hangs, seen from the face.
    private static func main(_ lights: [FilmLight], on face: Landmarks) -> SIMD3<Float>? {
        lights.compactMap { lamp -> (way: SIMD3<Float>, lux: Double)? in
            let gap = lamp.facePosition - face.eyes, far = simd_length(gap)
            guard far > 0.05, simd_dot(lamp.direction, -gap / far) > Float(cos(min(170, lamp.beam) * 0.5 * .pi / 180)) else { return nil }
            return (gap / far, lamp.illuminance(at: Double(far)))
        }.max { $0.lux < $1.lux }?.way
    }
}
