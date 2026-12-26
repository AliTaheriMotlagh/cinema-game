import Accelerate
import Foundation

/// How somebody said a line that everybody knows: when each word and each sound of it was heard, and what the voice did.
public struct Heard: Sendable {
    public var text: String
    public var listening: Listening
    public var words: [(range: Range<String.Index>, start: Double, end: Double)] = []
    /// The same list of sounds as in any other take of the line, marks included.
    public var sounds: [(sound: Sound, start: Double, end: Double)] = []
    /// How much more somebody made of each word than a plain reading does: higher, louder, longer. The words of one line add up to nothing.
    public var leans: [Double] = []
    /// 1 for these words, 0 for something else altogether.
    public var likeness = 0.0
    /// How far the take is from the script, against how far it is from the script backwards.
    public var nearness = 1.0

    /// Seconds from the first sound to the last.
    public var duration: Double { Double(listening.span.count) / Listening.pace }
    /// The middle of the voice in Hz, or 0 for a whisper.
    public var pitch: Double { listening.manner.pitch }
    /// The word that somebody leaned on.
    public var strongest: Int? { leans.indices.max { leans[$0] < leans[$1] } }
}

/// How somebody speaks, whatever they say.
public struct Manner: Codable, Hashable, Sendable {
    /// Hz, or 0 for a whisper.
    public var pitch = 0.0
    /// Semitones between the low and the high places of the melody.
    public var swing = 0.0
    /// Decibels, where it is loud.
    public var force = 0.0
    /// Decibels between the hard and the round part of the voice.
    public var edge = 0.0
    /// Seconds from the first sound to the last, and how many of them are silent.
    public var duration = 0.0
    public var rests = 0.0
    /// How much of the speech has a voice in it, 0 to 1.
    public var voicing = 0.0

    public init(pitch: Double = 0, swing: Double = 0, force: Double = 0, edge: Double = 0, duration: Double = 0, rests: Double = 0, voicing: Double = 0) {
        (self.pitch, self.swing, self.force, self.edge, self.duration, self.rests, self.voicing) = (pitch, swing, force, edge, duration, rests, voicing)
    }
}

public extension Listening {
    var manner: Manner {
        guard !isEmpty else { return Manner() }
        let spoken = speech.flatMap { Array($0) }, voiced = spoken.filter { pitch[$0] > 0 }, heights = voiced.map { 12 * log2(pitch[$0]) }
        // A little of every whisper looks like a voice. It has no height for all that.
        guard voiced.count * 4 > spoken.count else {
            return Manner(force: Double(Ear.percentile(spoken.map { level[$0] }, 0.8)), edge: Double(Ear.percentile(spoken.map { edge[$0] }, 0.5)), duration: Double(span.count) / Self.pace, rests: Double(span.count - spoken.count) / Self.pace, voicing: Double(voiced.count) / Double(max(spoken.count, 1)))
        }
        return Manner(
            pitch: Double(Ear.percentile(voiced.map { pitch[$0] }, 0.5)), swing: Double(Ear.percentile(heights, 0.9) - Ear.percentile(heights, 0.1)),
            force: Double(Ear.percentile(spoken.map { level[$0] }, 0.8)), edge: Double(Ear.percentile((voiced.isEmpty ? spoken : voiced).map { edge[$0] }, 0.5)),
            duration: Double(span.count) / Self.pace, rests: Double(span.count - spoken.count) / Self.pace, voicing: Double(voiced.count) / Double(max(spoken.count, 1))
        )
    }
}

public extension Speaker {
    /// Lays a take over the script: which moment belongs to which word. No recogniser is needed, because the words are
    /// known, and so it works for Persian and without a connection.
    ///
    /// - Returns: Nil when nobody speaks in it.
    func follow(_ listening: Listening, saying text: String) -> Heard? {
        guard !listening.isEmpty else { return nil }
        // Somebody of about the same height reads along.
        let pitch = Ear.percentile(listening.span.compactMap { listening.pitch[$0] > 0 ? listening.pitch[$0] : nil }, 0.5)
        guard let model = reader(text, isLow: pitch > 0 && pitch < 165) else { return nil }
        var out = Heard(text: text, listening: listening)
        let path = Self.path(listening, model.listening)
        // The same sounds backwards are as near as any other words are. How much nearer do the right ones come?
        let away = Self.path(listening, model.backwards).distance
        out.nearness = away > 0 ? path.distance / away : 1
        out.likeness = min(max((0.97 - out.nearness) / 0.17, 0), 1)
        let map = path.moments, frames = Double(listening.span.lowerBound), end = Double(listening.span.upperBound) / Listening.pace
        func place(_ time: Double) -> Double {
            let at = time * Listening.pace - Double(model.listening.span.lowerBound), k = Int(at.rounded(.down))
            guard k >= 0 else { return frames / Listening.pace }
            guard k + 1 < map.count else { return end }
            let here: Double = map[k], next: Double = map[k + 1], moment: Double = frames + here + (next - here) * (at - Double(k))
            return moment / Listening.pace
        }
        out.sounds = model.said.sounds.map { ($0.sound, place($0.start), place($0.end)) }
        out.words = model.said.words.map { ($0.range, place($0.start), place($0.end)) }
        let mine = Self.weights(listening, out.words.map { ($0.start, $0.end) }), plain = Self.weights(model.listening, model.said.words.map { ($0.start, $0.end) })
        let more: [Double] = zip(mine, plain).map { my, its in
            let height: Double = (my.height - its.height) / 3.2, force: Double = (my.force - its.force) / 4
            let length: Double = log2(max(my.length, 0.04) / max(its.length, 0.04)) / 0.6
            return Self.held(height) + Self.held(force) + Self.held(length)
        }
        let mean: Double = more.reduce(0, +) / Double(max(more.count, 1))
        out.leans = more.map { $0 - mean }
        return out
    }

    /// One wild measurement does not speak for a whole word.
    private static func held(_ x: Double) -> Double { min(max(x, -1.5), 1.5) }

    /// How high, how loud and how long each word is.
    private static func weights(_ x: Listening, _ words: [(start: Double, end: Double)]) -> [(height: Double, force: Double, length: Double)] {
        let middle = x.manner.pitch
        return words.map { word in
            let from = min(max(Int(word.start * Listening.pace), 0), x.count - 1), to = min(max(Int(word.end * Listening.pace), from + 1), x.count)
            let heights = (from ..< to).compactMap { x.pitch[$0] > 0 && middle > 0 ? 12 * log2(x.pitch[$0] / Float(middle)) : nil }
            return (Double(Ear.percentile(heights, 0.85)), Double(Ear.percentile(Array(x.level[from ..< to]), 0.85)), word.end - word.start)
        }
    }

    /// The same line, said plainly, and already listened to. It is asked for again with every take.
    private func reader(_ text: String, isLow: Bool) -> Model? {
        let key = "\(isLow) \(text)"
        if let known = models.value(key) { return known }
        guard let said = say(text, as: .named(isLow ? "frank" : "guide")) else { return nil }
        let listening = Ear.listen(to: said.samples, rate: said.rate), model = Model(said: said, listening: listening, backwards: listening.backwards)
        models.keep(model, key)
        return model
    }

    /// The cheapest way to lay one voice over another, moment by moment (dynamic time warping).
    private static func path(_ take: Listening, _ model: Listening) -> (moments: [Double], distance: Double) {
        let rows = take.span, columns = model.span, n = rows.count, m = columns.count
        guard n > 3, m > 3 else { return ([], 0) }
        func part(_ x: Listening, _ span: Range<Int>) -> Grid { Grid(columns: Ear.size, values: Array(x.shape.values[span.lowerBound * Ear.size ..< span.upperBound * Ear.size])) }
        let a = part(take, rows), b = part(model, columns), both = a.times(b.turned)
        func lengths(_ x: Grid) -> [Float] { (0 ..< x.rows).map { x.row($0).reduce(0) { $0 + $1 * $1 } } }
        let la = lengths(a), lb = lengths(b), size = Float(Ear.size)
        let speaks = rows.map(take.isSpeech), spoken = columns.map(model.isSpeech), rest: Float = 0.55
        func cost(_ i: Int, _ j: Int) -> Float {
            // Silence belongs to nobody, and costs little wherever it is.
            guard speaks[i], spoken[j] else { return speaks[i] == spoken[j] ? 0.1 : rest }
            let square: Float = la[i] + lb[j] - 2 * both[i, j], far: Float = (max(0, square) / size).squareRoot()
            let swings = take.pitch[rows.lowerBound + i] > 0, shouldSwing = model.pitch[columns.lowerBound + j] > 0
            return swings == shouldSwing ? far : far + 0.25
        }
        // Everybody is allowed to take their time, but not to stand still.
        let slope = Float(m) / Float(n), reach = max(Float(m) * 0.45, 60), never = Float.greatestFiniteMagnitude / 4, stay: Float = 0.22
        var last = [Float](repeating: never, count: m), came = [UInt8](repeating: 0, count: n * m)
        for i in 0 ..< n {
            var now = [Float](repeating: never, count: m)
            let middle = Float(i) * slope
            for j in max(0, Int(middle - reach)) ..< min(m, Int(middle + reach) + 1) {
                let here = cost(i, j)
                if i == 0, j == 0 { now[0] = here; continue }
                var best = never, step: UInt8 = 0
                let down: Float = speaks[i] ? here + stay : here, along: Float = spoken[j] ? here + stay : here
                if i > 0, j > 0 { let sum: Float = last[j - 1] + 2 * here; if sum < best { (best, step) = (sum, 1) } }
                if i > 0 { let sum: Float = last[j] + down; if sum < best { (best, step) = (sum, 2) } }
                if j > 0 { let sum: Float = now[j - 1] + along; if sum < best { (best, step) = (sum, 3) } }
                now[j] = best
                came[i * m + j] = step
            }
            last = now
        }
        guard last[m - 1] < never else { return ([], 0) }
        var sums = [Double](repeating: 0, count: m), counts = [Double](repeating: 0, count: m), i = n - 1, j = m - 1, far: Float = 0, steps: Float = 0
        while true {
            sums[j] += Double(i)
            counts[j] += 1
            if speaks[i], spoken[j] { far += cost(i, j); steps += 1 }
            switch came[i * m + j] {
            case 1: i -= 1; j -= 1
            case 2: i -= 1
            case 3: j -= 1
            default:
                return (zip(sums, counts).map { $0 / max($1, 1) }, Double(far / max(steps, 1)))
            }
        }
    }
}

/// A line as it is said when nobody means anything by it.
struct Model: Sendable {
    var said: Utterance
    var listening: Listening
    var backwards: Listening
}

/// The last few of them.
final class Models: @unchecked Sendable {
    private let lock = NSLock()
    private var known: [String: Model] = [:], order: [String] = []

    func value(_ key: String) -> Model? { lock.withLock { known[key] } }
    func keep(_ model: Model, _ key: String) {
        lock.withLock {
            if known.updateValue(model, forKey: key) == nil { order.append(key) }
            if order.count > 12 { known[order.removeFirst()] = nil }
        }
    }
}
