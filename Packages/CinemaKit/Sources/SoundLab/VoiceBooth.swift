@preconcurrency import AVFoundation
import Dispatch
import Foundation

/// One line to record.
public struct VoiceRequest: Hashable, Sendable {
    public var id: Int
    public var text: String
    public var isFemale: Bool
    /// Picks between the installed voices, so each part keeps its own.
    public var part: Int
    /// 1 is normal speed.
    public var pace: Double
    /// 1 is normal pitch.
    public var pitch: Double

    /// The language the line is written in, by its letters.
    public var language: String { text.unicodeScalars.contains { (0x600 ... 0x6FF).contains($0.value) } ? "fa" : "en" }

    public init(id: Int, text: String, isFemale: Bool, part: Int, pace: Double = 1, pitch: Double = 1) {
        self.id = id
        self.text = text
        self.isFemale = isFemale
        self.part = part
        self.pace = pace
        self.pitch = pitch
    }
}

/// Records dialogue with the voices on the device. Nothing leaves the phone.
///
/// Waking the voices can hold up whoever asks for seconds, so the booth has a queue of its own and the picture runs on.
public actor VoiceBooth {
    public struct Recording: Sendable {
        public var audio: Audio
        public var words: [(range: Range<String.Index>, start: Double, end: Double)]
    }

    private let queue = DispatchSerialQueue(label: "voices", qos: .userInitiated)
    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private var ready: [VoiceRequest: Recording] = [:]
    private var cast: [String: [AVSpeechSynthesisVoice]] = [:]
    /// The first line of all may wait for the device to load its voices.
    private var patience: Double

    public init(patience: Double = 20) { self.patience = patience }

    /// Whether any voice on this device speaks a language. English always does.
    public static func speaks(_ language: String) -> Bool { language == "en" || AVSpeechSynthesisVoice.speechVoices().contains { $0.language.hasPrefix(language) } }

    /// Best voices for a language on this device, one list for each gender: premium first, then by name.
    static func voices(_ language: String, isFemale: Bool) -> [AVSpeechSynthesisVoice] {
        let odd: Set = ["Albert", "Bad News", "Bahh", "Bells", "Boing", "Bubbles", "Cellos", "Good News", "Jester", "Junior", "Organ", "Superstar", "Trinoids", "Whisper", "Wobble", "Zarvox", "Fred", "Ralph", "Kathy"]
        let all = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(language) && !odd.contains($0.name) && !$0.identifier.contains("eloquence") }
        let match = all.filter { $0.gender == (isFemale ? .female : .male) }
        return (match.isEmpty ? all : match).sorted { ($0.quality.rawValue, $1.name) > ($1.quality.rawValue, $0.name) }
    }

    /// Records a line, or returns nil when the device cannot speak it.
    public func record(_ request: VoiceRequest) async -> Recording? {
        if let done = ready[request] { return done }
        let key = "\(request.language)\(request.isFemale)", voices = cast[key] ?? Self.voices(request.language, isFemale: request.isFemale)
        cast[key] = voices
        // An English voice would only spell Persian.
        guard !voices.isEmpty || request.language == "en" else { return nil }
        let utterance = AVSpeechUtterance(string: request.text)
        utterance.voice = voices.isEmpty ? AVSpeechSynthesisVoice(language: "en-US") : voices[request.part % voices.count]
        utterance.rate = min(max(AVSpeechUtteranceDefaultSpeechRate * Float(0.94 * request.pace), 0.3), 0.62)
        utterance.pitchMultiplier = Float(min(max(request.pitch, 0.6), 1.5))
        let taker = Taker()
        let result = await taker.take(utterance, patience: patience)
        patience = 8
        guard let result else { return nil }
        let recording = Self.trimmed(result.samples, rate: result.rate, words: result.words, text: request.text)
        ready[request] = recording
        return recording
    }

    /// A line that somebody spoke into the microphone, cleaned up like the others.
    public static func cleaned(_ samples: [Float], rate: Double) -> Recording? { trimmed(samples, rate: rate, words: [], text: "") }

    /// Cuts the silence, evens the level and brings the take to 48 kHz.
    private static func trimmed(_ samples: [Float], rate: Double, words: [(NSRange, Double)], text: String) -> Recording? {
        guard let first = samples.firstIndex(where: { abs($0) > 0.01 }), let last = samples.lastIndex(where: { abs($0) > 0.01 }), last > first else { return nil }
        let from = max(0, first - Int(rate * 0.02)), to = min(samples.count - 1, last + Int(rate * 0.12))
        let step = rate / Audio.rate, count = Int(Double(to - from) / step)
        var out = [Float](repeating: 0, count: count)
        for i in 0 ..< count {
            let x = Double(from) + Double(i) * step, k = Int(x), f = Float(x - Double(k))
            out[i] = samples[k] + (samples[min(k + 1, samples.count - 1)] - samples[k]) * f
        }
        var rumble = Biquad.highPass(75)
        rumble.process(&out)
        let audio = Audio(mono: out), loud = Loudness.integrated(audio)
        let level = loud > -60 ? Decibel.gain(min(max(-23 - loud, -24), 24)) : 1
        let offset = Double(from) / rate, end = Double(count) / Audio.rate
        var timed: [(range: Range<String.Index>, start: Double, end: Double)] = []
        for (i, word) in words.enumerated() {
            guard let range = Range(word.0, in: text) else { continue }
            let start = min(max(0, word.1 - offset), end), stop = i + 1 < words.count ? min(max(start, words[i + 1].1 - offset), end) : end
            timed.append((range, start, stop))
        }
        return Recording(audio: audio.scaled(level), words: timed)
    }
}

/// Collects one utterance from the synthesizer's callbacks.
private final class Taker: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    private let synthesizer = AVSpeechSynthesizer()
    private let lock = NSLock()
    private var samples: [Float] = []
    private var rate = 22050.0
    private var words: [(NSRange, Double)] = []
    private var continuation: CheckedContinuation<(samples: [Float], rate: Double, words: [(NSRange, Double)])?, Never>?

    func take(_ utterance: AVSpeechUtterance, patience: Double, isolation: isolated (any Actor)? = #isolation) async -> (samples: [Float], rate: Double, words: [(NSRange, Double)])? {
        synthesizer.delegate = self
        return await withCheckedContinuation { done in
            continuation = done
            synthesizer.write(utterance) { @Sendable [self] buffer in
                guard let pcm = buffer as? AVAudioPCMBuffer, pcm.frameLength > 0 else {
                    finish()
                    return
                }
                collect(pcm)
            }
            // A voice that never answers must not stop the film.
            Task.detached { [self] in
                try? await Task.sleep(for: .seconds(patience))
                finish()
            }
        }
    }

    private func collect(_ pcm: AVAudioPCMBuffer) {
        let n = Int(pcm.frameLength)
        lock.withLock {
            rate = pcm.format.sampleRate
            if let f = pcm.floatChannelData { samples += UnsafeBufferPointer(start: f[0], count: n) }
            else if let s = pcm.int16ChannelData { samples += UnsafeBufferPointer(start: s[0], count: n).map { Float($0) / 32768 } }
            else if let s = pcm.int32ChannelData { samples += UnsafeBufferPointer(start: s[0], count: n).map { Float($0) / 2_147_483_648 } }
        }
    }

    private func finish() {
        lock.lock()
        let waiting = continuation
        continuation = nil
        let result = samples.isEmpty ? nil : (samples: samples, rate: rate, words: words)
        lock.unlock()
        waiting?.resume(returning: result)
    }

    func speechSynthesizer(_: AVSpeechSynthesizer, willSpeakRangeOfSpeechString range: NSRange, utterance _: AVSpeechUtterance) {
        // While writing, each word is announced as its samples arrive.
        lock.withLock { words.append((range, Double(samples.count) / rate)) }
    }

    func speechSynthesizer(_: AVSpeechSynthesizer, didFinish _: AVSpeechUtterance) { finish() }
}
