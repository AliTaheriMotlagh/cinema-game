import FilmScience
import Foundation
import simd
import StageModel

/// The scene itself, played round somebody who walks about in it. Nobody in it knows that they are watched, and when it is
/// over it begins again.
public struct LivingScene: Sendable {
    /// What somebody hears of it.
    enum Sound: Hashable {
        /// A line begins, or goes on from a moment in the middle of it.
        case voice(part: String, beat: Int, from: Double)
        case hush(String)
        /// It is over, and everybody goes back to where they began.
        case again
    }

    public let actors: [ActorState]
    /// What they do. Whoever plays it smaller says the same words at the same moment.
    var play: Performance
    /// The piece of the play that the film shows.
    let range: ClosedRange<Double>
    /// The clock of the play.
    public private(set) var time: Double
    public var isRunning = true
    /// At a third of its speed one sees what a face does.
    public var isSlow = false
    /// How often it has been played to its end.
    public private(set) var rounds = 0
    /// Time has jumped in the last step, and nothing carries over from the picture before.
    private(set) var hasJumped = false
    private var jumps = true
    private var rested = 0.0
    private var voices: [String: Int] = [:]
    private let words: [(part: String, line: ActorTrack.Line)]

    /// Seconds for which everybody stands still at the end.
    private static let rest = 1.2

    init(actors: [ActorState], play: Performance, range: ClosedRange<Double>) {
        (self.actors, self.play, self.range, time) = (actors, play, range, range.lowerBound)
        words = play.lines.map { ($0.actor, $0.line) }
    }

    /// How much of it is over, from 0 to 1.
    public var share: Double { (time - range.lowerBound) / max(range.upperBound - range.lowerBound, 0.1) }
    public var length: Double { range.upperBound - range.lowerBound }

    /// Goes to a moment, by its share of the whole.
    mutating func go(to share: Double) {
        time = range.lowerBound + min(1, max(0, share)) * length
        (rested, jumps) = (0, true)
    }

    /// Whoever says something at this moment, and what.
    public var lines: [(part: String, line: ActorTrack.Line)] { words.filter { $0.line.time <= time && time < $0.line.time + $0.line.duration } }

    /// Goes on for a moment. `isHeld` keeps everybody still for as long as somebody else speaks.
    mutating func step(_ dt: Float, isHeld: Bool = false) -> [Sound] {
        var out: [Sound] = []
        let isRunning = isRunning && !isHeld
        if isRunning {
            if time < range.upperBound { time = min(range.upperBound, time + Double(dt) * (isSlow ? 1.0 / 3 : 1)) } else { rested += Double(dt) }
            if rested > Self.rest {
                go(to: 0)
                rounds += 1
                out.append(.again)
            }
        }
        (hasJumped, jumps) = (jumps, false)
        // Nobody can speak at a third of the speed, or while time stands still.
        var now: [String: Int] = [:]
        if isRunning, !isSlow { for one in lines { now[one.part] = one.line.index } }
        for part in voices.keys.sorted() where now[part] != voices[part] || hasJumped { out.append(.hush(part)) }
        for one in lines where now[one.part] == one.line.index && (voices[one.part] != one.line.index || hasJumped) { out.append(.voice(part: one.part, beat: one.line.index, from: time - one.line.time)) }
        voices = now
        return out
    }
}
