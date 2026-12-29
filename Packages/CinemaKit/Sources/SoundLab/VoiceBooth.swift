import Dispatch
import Foundation

/// One line to record.
public struct VoiceRequest: Hashable, Sendable {
    public var text: String
    public var timbre: Timbre
    public var delivery: Delivery
    /// Seconds the line has to last, when a film was cut to it already or lips have to fit. Nil takes the time it takes.
    public var lasts: Double?

    public init(_ text: String, as timbre: Timbre, _ delivery: Delivery = Delivery(), lasts: Double? = nil) {
        (self.text, self.timbre, self.delivery, self.lasts) = (text, timbre, delivery, lasts)
    }
}

/// Records dialogue with the voices of the game. Nothing leaves the device, and every device has the same voices.
///
/// A voice takes a tenth of a second to think about its line, so the booth has a queue of its own and the picture runs on.
public actor VoiceBooth {
    public struct Recording: Sendable {
        public var audio: Audio
        public var words: [(range: Range<String.Index>, start: Double, end: Double)] = []
        /// The form of the mouth from sound to sound, by the names that StageModel gives them.
        public var mouth: [(shape: String, start: Double, end: Double)] = []
    }

    private let queue = DispatchSerialQueue(label: "voices", qos: .userInitiated)
    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private let speaker: Speaker
    private var ready: [VoiceRequest: Recording] = [:]
    private var order: [VoiceRequest] = []

    /// - Parameter folder: Content/voices.
    public init(folder: URL) { speaker = Speaker(folder: folder) }

    /// Records a line, or returns nil when there is nothing in it to say.
    public func record(_ request: VoiceRequest) -> Recording? {
        if let done = ready[request] { return done }
        var way = request.delivery
        guard var said = speaker.say(request.text, as: request.timbre, way) else { return nil }
        if let time = request.lasts {
            // Pauses give way less than words do, so the second try is closer than the first.
            for _ in 0 ..< 3 {
                let now = Self.spoken(said)
                guard abs(now.upperBound - now.lowerBound - time) > 0.03, time > 0.1 else { break }
                way.pace = min(max(way.pace * (now.upperBound - now.lowerBound) / time, 0.5), 2.2)
                guard let again = speaker.say(request.text, as: request.timbre, way) else { break }
                said = again
            }
        }
        let take = Self.finished(said, force: request.delivery.force)
        ready[request] = take
        order.append(request)
        // An evening of changed minds is a lot of tape.
        if order.count > 120 { ready[order.removeFirst()] = nil }
        return take
    }

    /// Lets go of every take. Whoever asks for one again gets the same one, a moment later.
    public func rest() { (ready, order) = ([:], []) }

    /// Lays somebody's take over the words they were given. Nothing of it is kept.
    public func follow(_ samples: [Float], rate: Double, saying text: String) -> Heard? { speaker.follow(Ear.listen(to: samples, rate: rate), saying: text) }

    /// A line from the microphone has no lips yet. The words are known, so the ear can find them.
    public func lips(for take: Recording, saying text: String) -> Recording {
        guard take.mouth.isEmpty, let heard = speaker.follow(Ear.listen(to: take.audio), saying: text), heard.nearness < 1 else { return take }
        var out = take
        out.words = heard.words
        out.mouth = heard.sounds.compactMap { $0.end > $0.start ? ($0.sound.mouth, $0.start, $0.end) : nil }
        return out
    }

    private static let run = (before: 0.02, after: 0.12)

    /// From just before the first sound to just after the last one.
    private static func spoken(_ said: Utterance) -> ClosedRange<Double> {
        let phones = said.sounds.filter(\.sound.isPhone), from = max(0, (phones.first?.start ?? 0) - run.before)
        return from ... max(from + 0.05, min(said.duration, (phones.last?.end ?? said.duration) + run.after))
    }

    /// Cuts the silence at both ends and evens the level, but not quite: whoever shouts stays louder than whoever whispers.
    private static func finished(_ said: Utterance, force: Double) -> Recording {
        let range = spoken(said), from = Int(range.lowerBound * said.rate), to = min(said.samples.count, Int(range.upperBound * said.rate))
        var samples = Array(said.samples[from ..< max(from, to)])
        let fade = min(Int(said.rate * 0.012), samples.count / 2)
        for i in 0 ..< fade {
            let g = Float(i) / Float(fade)
            samples[i] *= g
            samples[samples.count - 1 - i] *= g
        }
        let audio = levelled(resampled(samples, from: said.rate), offset: min(max(force * 0.4, -5), 3)), end = range.upperBound - range.lowerBound
        func shift(_ time: Double) -> Double { min(max(0, time - range.lowerBound), end) }
        return Recording(
            audio: audio, words: said.words.map { ($0.range, shift($0.start), shift($0.end)) },
            mouth: said.sounds.compactMap { item in
                let start = shift(item.start), stop = shift(item.end)
                return stop > start ? (item.sound.mouth, start, stop) : nil
            }
        )
    }

    /// A line that somebody spoke into the microphone, cleaned up like the others.
    public static func cleaned(_ samples: [Float], rate: Double) -> Recording? {
        guard let first = samples.firstIndex(where: { abs($0) > 0.01 }), let last = samples.lastIndex(where: { abs($0) > 0.01 }), last > first else { return nil }
        let from = max(0, first - Int(rate * run.before)), to = min(samples.count - 1, last + Int(rate * run.after))
        var out = resampled(Array(samples[from ... to]), from: rate)
        var rumble = Biquad.highPass(75)
        rumble.process(&out)
        return Recording(audio: levelled(out))
    }

    private static func levelled(_ samples: [Float], offset: Double = 0) -> Audio {
        let audio = Audio(mono: samples), loud = Loudness.integrated(audio)
        return audio.scaled(loud > -60 ? Decibel.gain(min(max(-23 - loud, -24), 24) + offset) : 1)
    }

    /// Brings a take to 48 kHz.
    private static func resampled(_ samples: [Float], from rate: Double) -> [Float] {
        guard rate != Audio.rate, !samples.isEmpty else { return samples }
        let step = rate / Audio.rate, count = Int(Double(samples.count - 1) / step)
        return (0 ..< count).map { i in
            let x = Double(i) * step, k = Int(x), f = Float(x - Double(k))
            return samples[k] + (samples[min(k + 1, samples.count - 1)] - samples[k]) * f
        }
    }
}
