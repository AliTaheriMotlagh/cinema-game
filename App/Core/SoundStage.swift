import AVFoundation
import SoundLab

/// Plays sounds made by SoundLab.
final class SoundStage {
    private let engine = AVAudioEngine()
    private var spots: [AVAudioPlayerNode] = []
    private var next = 0
    private let bed = AVAudioPlayerNode()
    private let programme = AVAudioPlayerNode()
    private var stems: [AVAudioPlayerNode] = []
    private let format = AVAudioFormat(standardFormatWithSampleRate: Audio.rate, channels: 2)!
    private var beds: [String: AVAudioPCMBuffer] = [:]
    private var programmeStart = 0.0
    private var playing: Audio?
    private var lastHeard = 0.0
    private var isPrepared = false
    private var bedTask: Task<Void, Never>?

    private func prepare() -> Bool {
        if !isPrepared {
            #if !os(macOS)
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try? AVAudioSession.sharedInstance().setActive(true)
            #endif
            spots = (0 ..< 8).map { _ in AVAudioPlayerNode() }
            stems = (0 ..< 4).map { _ in AVAudioPlayerNode() }
            for node in spots + stems + [bed, programme] {
                engine.attach(node)
                engine.connect(node, to: engine.mainMixerNode, format: format)
            }
            isPrepared = true
            // Headphones pulled out or a call taken: the engine stops, and whatever was playing carries on from there.
            _ = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.resume() }
            }
        }
        if !engine.isRunning { try? engine.start() }
        return engine.isRunning
    }

    private func buffer(_ audio: Audio) -> AVAudioPCMBuffer? {
        guard !audio.left.isEmpty, let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(audio.count)), let channels = b.floatChannelData else { return nil }
        b.frameLength = AVAudioFrameCount(audio.count)
        audio.left.withUnsafeBufferPointer { channels[0].update(from: $0.baseAddress!, count: audio.count) }
        audio.right.withUnsafeBufferPointer { channels[1].update(from: $0.baseAddress!, count: audio.count) }
        return b
    }

    /// A single sound, now.
    func play(_ audio: Audio, gain: Float = 1) {
        guard prepare(), let b = buffer(audio) else { return }
        let node = spots[next]
        next = (next + 1) % spots.count
        node.stop()
        node.volume = gain
        node.scheduleBuffer(b)
        node.play()
    }

    /// The sound of a place, looping quietly.
    func ambience(set: String?, isNight: Bool = false, gain: Float = 0.8) {
        bedTask?.cancel()
        guard let set else {
            if isPrepared { bed.stop() }
            return
        }
        let key = "\(set)\(isNight)"
        bedTask = Task {
            if beds[key] == nil {
                let audio = await Task.detached(priority: .utility) { Ambience.bed(set: set, isNight: isNight, seconds: 14) }.value
                beds = [key: buffer(audio)].compactMapValues { $0 }
            }
            guard !Task.isCancelled, let b = beds[key], prepare() else { return }
            loop(b, on: bed, gain: gain)
        }
    }

    private func loop(_ buffer: AVAudioPCMBuffer, on node: AVAudioPlayerNode, gain: Float) {
        node.stop()
        node.volume = gain
        node.scheduleBuffer(buffer, at: nil, options: .loops)
        node.play()
    }

    // MARK: Programmes: a finished soundtrack that also keeps the time

    func start(_ audio: Audio, from time: Double = 0) {
        stopProgramme()
        guard prepare(), let whole = buffer(audio) else { return }
        programmeStart = time
        playing = audio
        lastHeard = time
        let from = AVAudioFramePosition(time * Audio.rate)
        guard from < AVAudioFramePosition(whole.frameLength), let part = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: whole.frameLength - AVAudioFrameCount(from)) else { return }
        part.frameLength = part.frameCapacity
        for c in 0 ..< 2 { part.floatChannelData![c].update(from: whole.floatChannelData![c] + Int(from), count: Int(part.frameLength)) }
        programme.scheduleBuffer(part)
        programme.play()
    }

    /// Seconds into the programme as the player hears it, by the sound card's clock. Nil when nothing plays.
    var programmeTime: Double? {
        guard isPrepared, engine.isRunning, programme.isPlaying, let node = programme.lastRenderTime, node.isSampleTimeValid, let t = programme.playerTime(forNodeTime: node) else { return nil }
        lastHeard = programmeStart + max(0, Double(t.sampleTime) / t.sampleRate - latency)
        return lastHeard
    }

    /// Time between the sound card and the ear: small for a speaker, large for wireless headphones.
    private var latency: Double {
        #if os(macOS)
        engine.outputNode.presentationLatency
        #else
        AVAudioSession.sharedInstance().outputLatency
        #endif
    }

    func stopProgramme() {
        playing = nil
        if isPrepared { programme.stop() }
    }

    private func resume() {
        guard let audio = playing else { return }
        start(audio, from: lastHeard)
    }

    // MARK: Live mixing: four looping stems with faders

    func loop(_ audios: [Audio]) {
        guard prepare() else { return }
        stopStems()
        for (node, audio) in zip(stems, audios) {
            guard let b = buffer(audio) else { continue }
            node.scheduleBuffer(b, at: nil, options: .loops)
        }
        for (node, _) in zip(stems, audios) { node.play() }
    }

    func setStem(_ index: Int, gain: Float) { if stems.indices.contains(index) { stems[index].volume = gain } }
    func stopStems() { if isPrepared { stems.forEach { $0.stop() } } }

    func silence() {
        bedTask?.cancel()
        playing = nil
        guard isPrepared else { return }
        ([bed, programme] + stems + spots).forEach { $0.stop() }
    }
}
