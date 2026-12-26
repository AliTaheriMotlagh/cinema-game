import AVFoundation
import SoundLab
import simd

/// Plays the sounds SoundLab makes or reads.
final class SoundStage {
    private let kit = SoundKit.shared
    private let engine = AVAudioEngine()
    private var spots: [AVAudioPlayerNode] = []
    private var next = 0
    private let bed = AVAudioPlayerNode()
    private let programme = AVAudioPlayerNode()
    private let band = AVAudioPlayerNode()
    /// Whoever speaks to the player. Nobody talks over themselves.
    private let mouth = AVAudioPlayerNode()
    private var stems: [AVAudioPlayerNode] = []
    private let format = AVAudioFormat(standardFormatWithSampleRate: Audio.rate, channels: 2)!
    /// The set round somebody who walks about on it: every sound comes from where it is made.
    private let space = AVAudioEnvironmentNode()
    private let dry = AVAudioFormat(standardFormatWithSampleRate: Audio.rate, channels: 1)!
    private var noises: [AVAudioPlayerNode] = []
    private var nextNoise = 0
    private var mouths: [(node: AVAudioPlayerNode, person: String)] = []
    private var beds: [String: AVAudioPCMBuffer] = [:]
    private var programmeStart = 0.0
    private var playing: Audio?
    private var lastHeard = 0.0
    private var isPrepared = false
    private var bedTask: Task<Void, Never>?
    private var bandTask: Task<Void, Never>?
    private var isShowing: Bool?
    /// Everything meets here, and what is too loud together is turned down before it can crackle.
    private let desk = AVAudioMixerNode()
    private let limiter = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_PeakLimiter, componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
    private var bedLevel: Float = 0.8

    /// A film or a mix is heard whatever the switch on the side of the phone says, as in any player.
    /// The music and the room behind a menu are only manners: they keep quiet when the phone is, and leave other people's music alone.
    private func behave(isShow: Bool) {
        #if !os(macOS)
        guard isShowing != isShow else { return }
        isShowing = isShow
        let session = AVAudioSession.sharedInstance()
        if isShow { try? session.setCategory(.playback, mode: .moviePlayback) } else { try? session.setCategory(.ambient, mode: .default) }
        try? session.setActive(true)
        #endif
    }

    /// Makes room for the microphone, and takes the room back.
    func listens(_ isOn: Bool) {
        silence()
        #if !os(macOS) && !os(tvOS)
        // The engine was built for a session that only plays.
        engine.stop()
        isShowing = nil
        let session = AVAudioSession.sharedInstance()
        if isOn {
            #if os(iOS)
            try? session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            #else
            try? session.setCategory(.playAndRecord, mode: .default)
            #endif
            try? session.setActive(true)
        }
        #endif
    }

    private func prepare(isShow: Bool? = nil) -> Bool {
        behave(isShow: isShow ?? isShowing ?? false)
        if !isPrepared {
            spots = (0 ..< 8).map { _ in AVAudioPlayerNode() }
            stems = (0 ..< 4).map { _ in AVAudioPlayerNode() }
            engine.attach(desk)
            engine.attach(limiter)
            engine.connect(desk, to: limiter, format: format)
            engine.connect(limiter, to: engine.mainMixerNode, format: format)
            for node in spots + stems + [bed, programme, band, mouth] {
                engine.attach(node)
                engine.connect(node, to: desk, format: format)
            }
            buildSpace()
            isPrepared = true
            if LaunchPlan.current.isHushed { engine.mainMixerNode.outputVolume = 0 }
            if LaunchPlan.current.isTaped { Self.tape(limiter) }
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

    func play(_ effect: SoundKit.Effect, gain: Float = 1) { play(kit.effect(effect), gain: gain) }

    /// Somebody speaks to the player, and the game's own tune steps back. Whoever asked to hear it hears it, whatever
    /// the switch on the side of the phone says.
    func speak(_ audio: Audio, isWished: Bool) {
        guard prepare(isShow: isWished || isShowing == true), let b = buffer(audio) else { return }
        mouth.stop()
        mouth.scheduleBuffer(b)
        mouth.play()
        if band.isPlaying { band.volume = Self.bandLevel * 0.3 }
    }

    func hush() {
        guard isPrepared else { return }
        mouth.stop()
        if band.isPlaying { band.volume = Self.bandLevel }
    }

    /// The game's own tune, once, behind the first screen. Turned off, it takes its time to leave.
    func theme(isOn: Bool) {
        bandTask?.cancel()
        bandTask = Task {
            if isOn {
                #if !os(macOS)
                guard !AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint else { return }
                #endif
                guard !band.isPlaying else { band.volume = Self.bandLevel; return }
                let kit = kit
                let audio = await Task.detached(priority: .utility) { kit.theme() }.value
                guard !Task.isCancelled, prepare(isShow: false), let whole = buffer(audio) else { return }
                strikeUp(whole)
            } else {
                guard isPrepared, band.isPlaying else { return }
                for step in stride(from: 1.0, to: 0, by: -0.05) {
                    band.volume = Self.bandLevel * Float(step * step)
                    try? await Task.sleep(for: .milliseconds(60))
                    guard !Task.isCancelled else { return }
                }
                band.stop()
            }
        }
    }

    private static let bandLevel: Float = 0.75

    private func strikeUp(_ tune: AVAudioPCMBuffer) {
        band.stop()
        band.volume = Self.bandLevel
        band.scheduleBuffer(tune)
        band.play()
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
                let audio = await Task.detached(priority: .utility) { [kit] in kit.bed(set: set, isNight: isNight) }.value
                beds = [key: buffer(audio)].compactMapValues { $0 }
            }
            guard !Task.isCancelled, let b = beds[key], prepare() else { return }
            loop(b, on: bed, gain: gain)
        }
    }

    private func loop(_ buffer: AVAudioPCMBuffer, on node: AVAudioPlayerNode, gain: Float) {
        node.stop()
        bedLevel = gain
        node.volume = gain
        node.scheduleBuffer(buffer, at: nil, options: .loops)
        node.play()
    }

    // MARK: Programmes: a finished soundtrack that also keeps the time

    func start(_ audio: Audio, from time: Double = 0) {
        stopProgramme()
        guard prepare(isShow: true), let whole = buffer(audio) else { return }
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
        guard prepare(isShow: true) else { return }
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
        bandTask?.cancel()
        playing = nil
        guard isPrepared else { return }
        ([bed, programme, band, mouth] + stems + spots + noises + mouths.map(\.node)).forEach { $0.stop() }
    }

    // MARK: The set round somebody who walks about on it

    private func buildSpace() {
        engine.attach(space)
        engine.connect(space, to: desk, format: format)
        // Near is as loud as recorded, and the far end of a studio is still heard.
        space.distanceAttenuationParameters.distanceAttenuationModel = .inverse
        space.distanceAttenuationParameters.referenceDistance = 2
        space.distanceAttenuationParameters.rolloffFactor = 0.85
        space.reverbParameters.enable = true
        space.reverbParameters.loadFactoryReverbPreset(.mediumHall)
        space.reverbParameters.level = -14
        noises = (0 ..< 8).map { _ in AVAudioPlayerNode() }
        mouths = (0 ..< 5).map { _ in (AVAudioPlayerNode(), "") }
        for node in noises + mouths.map(\.node) {
            engine.attach(node)
            engine.connect(node, to: space, format: dry)
            node.renderingAlgorithm = .auto
            node.reverbBlend = 0.16
        }
    }

    /// What stands round the player: a studio, the walls of an alley, or nothing at all.
    enum Surroundings { case studio, walls, open }

    func stand(in place: Surroundings) {
        guard prepare() else { return }
        switch place {
        case .studio: space.reverbParameters.loadFactoryReverbPreset(.mediumHall); space.reverbParameters.level = -14
        case .walls: space.reverbParameters.loadFactoryReverbPreset(.mediumChamber); space.reverbParameters.level = -17
        case .open: space.reverbParameters.loadFactoryReverbPreset(.smallRoom); space.reverbParameters.level = -34
        }
    }

    /// The room steps back while somebody speaks, and when the red lamp burns, somebody turns the air conditioning off.
    func breathe(_ dt: Float, isQuiet: Bool) {
        guard isPrepared, bed.isPlaying else { return }
        let isSpoken = mouths.contains { $0.node.isPlaying }, goal = bedLevel * (isQuiet ? 0.35 : 1) * (isSpoken ? 0.6 : 1)
        // Down quickly, and up again slowly, so that nobody hears it happen.
        bed.volume += (goal - bed.volume) * min(1, dt * (goal < bed.volume ? 5 : 1.2))
    }

    /// Writes down what is heard. The sound card's own thread calls this, so it belongs to nobody.
    private nonisolated static func tape(_ node: AVAudioNode) {
        let format = node.outputFormat(forBus: 0), url = FileManager.default.temporaryDirectory.appending(path: "heard.wav")
        guard let file = try? AVAudioFile(forWriting: url, settings: format.settings, commonFormat: format.commonFormat, interleaved: format.isInterleaved) else { return }
        nonisolated(unsafe) let sink = file
        node.installTap(onBus: 0, bufferSize: 4096, format: format) { @Sendable buffer, _ in try? sink.write(from: buffer) }
        print("tape", url.path)
    }

    /// Where the ears are, and which way they look: radians as for a camera.
    func listen(at place: SIMD3<Float>, yaw: Float) {
        guard isPrepared else { return }
        space.listenerPosition = AVAudio3DPoint(x: place.x, y: place.y, z: place.z)
        space.listenerVectorOrientation = AVAudioMake3DVectorOrientation(AVAudioMake3DVector(-sin(yaw), 0, -cos(yaw)), AVAudioMake3DVector(0, 1, 0))
    }

    private func single(_ audio: Audio) -> AVAudioPCMBuffer? {
        guard !audio.left.isEmpty, let b = AVAudioPCMBuffer(pcmFormat: dry, frameCapacity: AVAudioFrameCount(audio.count)), let channel = b.floatChannelData else { return nil }
        b.frameLength = AVAudioFrameCount(audio.count)
        for i in 0 ..< audio.count { channel[0][i] = (audio.left[i] + audio.right[i]) * 0.5 }
        return b
    }

    /// A sound from a place on the set.
    func play(_ audio: Audio, at place: SIMD3<Float>, gain: Float = 1) {
        guard prepare(), let b = single(audio) else { return }
        let node = noises[nextNoise]
        nextNoise = (nextNoise + 1) % noises.count
        node.stop()
        node.volume = gain
        node.position = AVAudio3DPoint(x: place.x, y: place.y, z: place.z)
        // From far away the bright part of a sound does not arrive.
        let ears = space.listenerPosition, away = simd_distance(place, SIMD3(ears.x, ears.y, ears.z))
        node.obstruction = -min(14, max(0, (away - 4) * 1.4))
        node.scheduleBuffer(b)
        node.play()
    }

    /// Somebody on the set says something. Nobody talks over themselves.
    func speak(_ audio: Audio, by person: String, at place: SIMD3<Float>) {
        // The words are what a set is about: they stand well above the steps and the stands.
        guard prepare(), let b = single(audio.scaled(1.6)) else { return }
        let i = mouths.firstIndex { $0.person == person } ?? mouths.firstIndex { !$0.node.isPlaying } ?? 0
        let (node, _) = mouths.remove(at: i)
        // Whoever spoke last stands at the end, so the first one is the one to interrupt.
        mouths.append((node, person))
        node.stop()
        node.position = AVAudio3DPoint(x: place.x, y: place.y, z: place.z)
        node.scheduleBuffer(b)
        node.play()
    }

    /// The voice goes along with whoever speaks while they walk.
    func move(_ person: String, to place: SIMD3<Float>) {
        guard isPrepared, let node = mouths.first(where: { $0.person == person })?.node, node.isPlaying else { return }
        node.position = AVAudio3DPoint(x: place.x, y: place.y, z: place.z)
    }

    /// Somebody stops in the middle of a word.
    func hush(_ person: String) {
        guard isPrepared else { return }
        mouths.first { $0.person == person }?.node.stop()
    }
}
