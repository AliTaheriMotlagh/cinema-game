import AVFoundation
import Observation
import SoundLab
import StudioCore

/// The lines of a player's own film in their own voice, or a friend's. One small file for each line, and none of them ever
/// leaves the device.
@Observable
final class VoiceTape {
    enum State: Equatable {
        case idle
        /// The line that is being spoken.
        case rolling(String)
        /// The player has said no to the microphone.
        case refused
    }

    private(set) var state = State.idle
    /// Changes whenever a line was recorded or thrown away, so that whoever shows a line looks again.
    private(set) var edition = 0
    /// How loud it is right now, 0 to 1.
    private(set) var level = 0.0

    @ObservationIgnored private var ready: [String: VoiceBooth.Recording] = [:]
    #if !os(tvOS)
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var watch: Task<Void, Never>?
    #endif

    /// An Apple TV has nothing to speak into.
    static let isPossible: Bool = {
        #if os(tvOS)
        false
        #else
        true
        #endif
    }()

    private static let folder = Vault.standard().folder.appending(path: "Voices", directoryHint: .isDirectory)

    /// A name that stays the same for as long as the words do.
    static func key(_ text: String, by character: String, in scene: String) -> String {
        let print = text.utf8.reduce(UInt64(0xCBF2_9CE4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 }
        return "\(scene)-\(character)-\(String(print, radix: 36))"
    }

    private static func file(_ key: String) -> URL { folder.appending(path: "\(key).m4a") }
    private static let fresh = folder.appending(path: "take.m4a")

    func has(_ key: String) -> Bool {
        _ = edition
        return FileManager.default.fileExists(atPath: Self.file(key).path)
    }

    func recording(of text: String, by character: String, in scene: String) -> VoiceBooth.Recording? { take(Self.key(text, by: character, in: scene)) }

    func take(_ key: String) -> VoiceBooth.Recording? {
        if let done = ready[key] { return done }
        guard let file = try? AVAudioFile(forReading: Self.file(key)), let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil, let channels = buffer.floatChannelData else { return nil }
        let samples = Array(UnsafeBufferPointer(start: channels[0], count: Int(buffer.frameLength)))
        // A dubbed line was cleaned before it was put on the shelf, and it sits on the lips to a hundredth of a second.
        let take = key.hasPrefix(DubBooth.name) ? VoiceBooth.Recording(finished: samples) : VoiceBooth.cleaned(samples, rate: file.processingFormat.sampleRate)
        ready[key] = take
        return take
    }

    /// A take as the microphone heard it: nothing cut, nothing made louder. It is gone from the disk afterwards.
    func hand(over key: String) -> (samples: [Float], rate: Double)? {
        defer { erase(key) }
        guard let file = try? AVAudioFile(forReading: Self.file(key)), let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil, let channels = buffer.floatChannelData else { return nil }
        return (Array(UnsafeBufferPointer(start: channels[0], count: Int(buffer.frameLength))), file.processingFormat.sampleRate)
    }

    func erase(_ key: String) {
        try? FileManager.default.removeItem(at: Self.file(key))
        ready[key] = nil
        edition += 1
    }

    /// Puts a finished recording on the shelf.
    func store(_ audio: Audio, as key: String) -> Bool {
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatAppleLossless, AVSampleRateKey: Audio.rate, AVNumberOfChannelsKey: 1, AVEncoderBitDepthHintKey: 24]
        guard let format = AVAudioFormat(standardFormatWithSampleRate: Audio.rate, channels: 1), let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(max(audio.count, 1))), let channels = buffer.floatChannelData else { return false }
        buffer.frameLength = AVAudioFrameCount(audio.count)
        for i in 0 ..< audio.count { channels[0][i] = (audio.left[i] + audio.right[i]) / 2 }
        do {
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            // The file is whole only once its writer is gone.
            do { try AVAudioFile(forWriting: Self.file(key), settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false).write(from: buffer) }
        } catch { return false }
        ready[key] = nil
        edition += 1
        return true
    }

    /// Seconds that the tape has been rolling.
    var position: Double {
        #if os(tvOS)
        0
        #else
        recorder?.currentTime ?? 0
        #endif
    }

    /// Every line of some scenes, when their film is thrown away.
    func erase(scenes: [String]) {
        for file in (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? [] where scenes.contains(where: { file.lastPathComponent.hasPrefix("\($0)-") }) {
            try? FileManager.default.removeItem(at: file)
        }
        ready = ready.filter { line in !scenes.contains { line.key.hasPrefix("\($0)-") } }
        edition += 1
    }

    /// The line that was there before stays until a new one is really on the tape. A slip of the finger is not a line.
    private func keep(_ key: String) {
        defer { edition += 1 }
        guard let new = try? AVAudioFile(forReading: Self.fresh), Double(new.length) > new.processingFormat.sampleRate * 0.3 else { return }
        try? FileManager.default.removeItem(at: Self.file(key))
        try? FileManager.default.moveItem(at: Self.fresh, to: Self.file(key))
        ready[key] = nil
    }

    /// Asks for the microphone the first time, then rolls until somebody stops it. Half a minute is a long line.
    func roll(_ key: String, sound: SoundStage) async {
        #if !os(tvOS)
        guard state != .rolling(key) else { return }
        cut(sound: sound)
        guard await AVAudioApplication.requestRecordPermission() else { state = .refused; return }
        sound.listens(true)
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48000.0, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 96000]
        guard let new = try? AVAudioRecorder(url: Self.fresh, settings: settings) else { sound.listens(false); return }
        new.isMeteringEnabled = true
        guard new.record(forDuration: 30) else { sound.listens(false); return }
        recorder = new
        state = .rolling(key)
        watch = Task {
            while !Task.isCancelled, new.isRecording {
                new.updateMeters()
                level = min(max(Double(new.averagePower(forChannel: 0)) / 50 + 1, 0), 1)
                try? await Task.sleep(for: .milliseconds(60))
            }
            if !Task.isCancelled { cut(sound: sound) }
        }
        #endif
    }

    func cut(sound: SoundStage) {
        #if !os(tvOS)
        watch?.cancel()
        guard let recorder, case let .rolling(key) = state else { return }
        recorder.stop()
        self.recorder = nil
        state = .idle
        level = 0
        keep(key)
        sound.listens(false)
        #endif
    }
}
