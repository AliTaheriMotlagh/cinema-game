import AVFoundation
import os
import SoundLab
import simd
import SystemCalls

/// Plays the sounds SoundLab makes or reads.
final class SoundStage {
    private let kit = SoundKit.shared
    private var engine = AVAudioEngine()
    private var spots: [AVAudioPlayerNode] = []
    private var next = 0
    private var bed = AVAudioPlayerNode()
    /// One for each track of a film.
    private var programme: [AVAudioPlayerNode] = []
    private var band = AVAudioPlayerNode()
    /// Whoever speaks to the player. Nobody talks over themselves.
    private var mouth = AVAudioPlayerNode()
    private var stems: [AVAudioPlayerNode] = []
    private let format = AVAudioFormat(standardFormatWithSampleRate: Audio.rate, channels: 2)!
    /// The set round somebody who walks about on it: every sound comes from where it is made.
    private var space = AVAudioEnvironmentNode()
    private let dry = AVAudioFormat(standardFormatWithSampleRate: Audio.rate, channels: 1)!
    private var noises: [AVAudioPlayerNode] = []
    private var nextNoise = 0
    private var mouths: [(node: AVAudioPlayerNode, person: String)] = []
    /// How loud the voices on a set are. 1 for everybody who has no fader in their hands.
    private var voices: Float = 1
    private var beds: [String: AVAudioPCMBuffer] = [:]
    private var programmeStart = 0.0
    private var playing: Programme?
    private var lastHeard = 0.0
    private var isPrepared = false
    private var bedTask: Task<Void, Never>?
    private var bandTask: Task<Void, Never>?
    private var isShowing: Bool?
    /// The microphone is open. Whoever closes it opens the loudspeakers again.
    private var isListening = false
    /// Everything meets here, and what is too loud together is turned down before it can crackle.
    private var desk = AVAudioMixerNode()
    private var limiter = SoundStage.newLimiter()
    private var bedLevel: Float = 0.8
    /// What goes round and round, so that it can begin again when the player is back.
    private var bedPlace: (set: String, isNight: Bool, gain: Float)?
    private var looped: (audios: [Audio], gains: [Float])?
    private var isBandOn = false
    /// The player wants neither the tune nor the rain behind it. Voices, films and whatever belongs to a task are heard all the same.
    var isBackdropOff = false {
        didSet {
            guard isBackdropOff != oldValue else { return }
            if isBackdropOff {
                theme(isOn: false)
                leaveBed()
            } else if let bedPlace { ambience(set: bedPlace.set, isNight: bedPlace.isNight, gain: bedPlace.gain) }
        }
    }

    /// The game lies behind another one, and the sound belongs to whoever is in front.
    private var isResting = false
    private var watchers: [any NSObjectProtocol] = []

    private static func newLimiter() -> AVAudioUnitEffect {
        AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_PeakLimiter, componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
    }

    /// A film or a mix is heard whatever the switch on the side of the phone says, as in any player.
    /// The music and the room behind a menu are only manners: they keep quiet when the phone is, and leave other people's music alone.
    private func behave(isShow: Bool) {
        #if !os(macOS)
        guard !isListening, isShowing != isShow else { return }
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
        isListening = isOn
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
        guard !isResting else { return false }
        behave(isShow: isShow ?? isShowing ?? false)
        if !isPrepared, !withoutException({ self.build() }) {
            // Half a desk is worse than none. The next sound tries again with a new one.
            tearDown()
            return false
        }
        if !engine.isRunning { _ = withoutException { try? self.engine.start() } }
        return engine.isRunning
    }

    /// Plugs everything together. The system answers a wrong plug with an exception, for instance while a telephone call has
    /// the loudspeaker, and an exception that nobody catches ends the game.
    private func build() {
        spots = (0 ..< 8).map { _ in AVAudioPlayerNode() }
        stems = (0 ..< Self.stemCount).map { _ in AVAudioPlayerNode() }
        programme = (0 ..< Self.stemCount).map { _ in AVAudioPlayerNode() }
        engine.attach(desk)
        engine.attach(limiter)
        engine.connect(desk, to: limiter, format: format)
        engine.connect(limiter, to: engine.mainMixerNode, format: format)
        for node in spots + stems + programme + [bed, band, mouth] {
            engine.attach(node)
            engine.connect(node, to: desk, format: format)
        }
        buildSpace()
        isPrepared = true
        if LaunchPlan.current.isHushed { engine.mainMixerNode.outputVolume = 0 }
        if LaunchPlan.current.isTaped { Self.tape(limiter) }
        listenToTheSystem()
    }

    private static let stemCount = 4

    /// Headphones pulled out or a call taken: the engine stops, and whatever was playing carries on from there.
    private func listenToTheSystem() {
        func on(_ name: Notification.Name, of object: AnyObject?, _ work: @escaping @MainActor @Sendable (SoundStage, Bool) -> Void) {
            watchers.append(NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] note in
                #if os(macOS)
                let isOver = true
                #else
                let kind = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
                let isOver = kind != .began
                #endif
                MainActor.assumeIsolated { if let self { work(self, isOver) } }
            })
        }
        on(.AVAudioEngineConfigurationChange, of: engine) { stage, _ in stage.resume() }
        #if !os(macOS)
        on(AVAudioSession.interruptionNotification, of: AVAudioSession.sharedInstance()) { stage, isOver in if isOver { stage.resume() } }
        // The system has started its sound again from nothing, and every node of ours is dead.
        on(AVAudioSession.mediaServicesWereResetNotification, of: nil) { stage, _ in
            stage.tearDown()
            stage.resume()
        }
        #endif
    }

    /// Throws the whole desk away. The next sound builds a new one.
    private func tearDown() {
        for watcher in watchers { NotificationCenter.default.removeObserver(watcher) }
        watchers = []
        engine = AVAudioEngine()
        (bed, band, mouth) = (AVAudioPlayerNode(), AVAudioPlayerNode(), AVAudioPlayerNode())
        (space, desk, limiter) = (AVAudioEnvironmentNode(), AVAudioMixerNode(), Self.newLimiter())
        (spots, stems, programme, noises, mouths) = ([], [], [], [], [])
        isPrepared = false
        isShowing = nil
    }

    // MARK: Away and back

    /// Another app is in front. The sound card is theirs now, and so is the memory.
    func rest() {
        guard !isResting else { return }
        // A tune that has come to its end does not play again.
        let (bedPlace, looped, isBandOn) = (bedPlace, looped, isBandOn && isPrepared && band.isPlaying)
        silence()
        (self.bedPlace, self.looped, self.isBandOn) = (bedPlace, looped, isBandOn)
        isResting = true
        beds = [:]
        if isPrepared { engine.stop() }
        #if !os(macOS)
        isShowing = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    func wake() {
        guard isResting else { return }
        isResting = false
        beginAgain()
        if isBandOn { theme(isOn: true) }
    }

    /// Whatever goes round and round begins again.
    private func beginAgain() {
        if let bedPlace { ambience(set: bedPlace.set, isNight: bedPlace.isNight, gain: bedPlace.gain) }
        if let looped {
            loop(looped.audios)
            for (i, gain) in looped.gains.enumerated() { setStem(i, gain: gain) }
        }
    }

    private func buffer(_ audio: Audio, from: Int = 0) -> AVAudioPCMBuffer? {
        let count = audio.count - from
        guard count > 0, let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)), let channels = b.floatChannelData else { return nil }
        b.frameLength = AVAudioFrameCount(count)
        audio.left.withUnsafeBufferPointer { channels[0].update(from: $0.baseAddress! + from, count: count) }
        audio.right.withUnsafeBufferPointer { channels[1].update(from: $0.baseAddress! + from, count: count) }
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
        startPlayer(node)
    }

    func play(_ effect: SoundKit.Effect, gain: Float = 1) { play(kit.effect(effect), gain: gain) }

    /// Somebody speaks to the player, and the game's own tune steps back. Whoever asked to hear it hears it, whatever
    /// the switch on the side of the phone says.
    func speak(_ audio: Audio, isWished: Bool) {
        guard prepare(isShow: isWished || isShowing == true), let b = buffer(audio) else { return }
        mouth.stop()
        mouth.scheduleBuffer(b)
        startPlayer(mouth)
        if band.isPlaying { band.volume = Self.bandLevel * 0.3 }
    }

    func hush() {
        guard isPrepared else { return }
        mouth.stop()
        if band.isPlaying { band.volume = Self.bandLevel }
    }

    /// The game's own tune, once, behind the first screen. Turned off, it takes its time to leave.
    func theme(isOn: Bool) {
        guard !isOn || !isBackdropOff else { return }
        isBandOn = isOn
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
                await leave(band, in: .milliseconds(800))
            }
        }
    }

    private static let bandLevel: Float = 0.75

    private func strikeUp(_ tune: AVAudioPCMBuffer) {
        band.stop()
        band.volume = Self.bandLevel
        band.scheduleBuffer(tune)
        startPlayer(band)
    }

    /// The sound of a place, looping quietly. Unless a film is on, it keeps quiet when the phone does.
    func ambience(set: String?, isNight: Bool = false, gain: Float = 0.8) {
        bedPlace = set.map { ($0, isNight, gain) }
        guard let set, !isBackdropOff else { return leaveBed() }
        bedTask?.cancel()
        let key = "\(set)\(isNight)"
        bedTask = Task {
            if beds[key] == nil {
                let audio = await Task.detached(priority: .utility) { [kit] in kit.bed(set: set, isNight: isNight) }.value
                beds = [key: buffer(audio)].compactMapValues { $0 }
            }
            guard !Task.isCancelled, let b = beds[key], prepare(isShow: playing != nil || looped != nil) else { return }
            loop(b, on: bed, gain: gain)
        }
    }

    /// Rain does not break off. It goes in a third of a second.
    private func leaveBed() {
        bedTask?.cancel()
        guard isPrepared, bed.isPlaying else { return }
        bedTask = Task { await leave(bed, in: .milliseconds(320)) }
    }

    /// Turns a player down to nothing and stops it. It goes by the clock, because a busy phone would make every step a long one.
    private func leave(_ node: AVAudioPlayerNode, in time: Duration) async {
        let level = node.volume, began = ContinuousClock.now
        while true {
            let rest = 1 - (ContinuousClock.now - began) / time
            guard rest > 0 else { break }
            node.volume = level * Float(rest * rest)
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled, isPrepared else { return }
        }
        node.stop()
    }

    private func loop(_ buffer: AVAudioPCMBuffer, on node: AVAudioPlayerNode, gain: Float) {
        node.stop()
        bedLevel = gain
        node.volume = gain
        node.scheduleBuffer(buffer, at: nil, options: .loops)
        startPlayer(node)
    }

    // MARK: Programmes: the sound of a film, which also keeps the time

    /// One finished track, or several with a fader each.
    struct Programme {
        var tracks: [Audio]
        var gains: [Float]

        init(_ audio: Audio) { (tracks, gains) = ([audio], [1]) }
        init(tracks: [Audio], gains: [Float]) { (self.tracks, self.gains) = (tracks, gains) }
    }

    func start(_ film: Programme, from time: Double = 0) {
        stopProgramme()
        guard prepare(isShow: true) else { return }
        programmeStart = time
        playing = film
        lastHeard = time
        let from = Int(time * Audio.rate)
        var ready: [AVAudioPlayerNode] = []
        for (i, node) in programme.enumerated() {
            guard film.tracks.indices.contains(i), let part = buffer(film.tracks[i], from: from) else { continue }
            node.volume = film.gains.indices.contains(i) ? film.gains[i] : 1
            node.scheduleBuffer(part)
            ready.append(node)
        }
        if ready.count == 1 { startPlayer(ready[0]) } else if !ready.isEmpty { startTogether(ready) }
    }

    /// Moves the fader of a track while the film runs.
    func setTrack(_ index: Int, gain: Float) {
        if programme.indices.contains(index) { programme[index].volume = gain }
        if playing?.gains.indices.contains(index) == true { playing?.gains[index] = gain }
    }

    /// Seconds into the programme as the player hears it, by the sound card's clock. Nil when nothing plays.
    var programmeTime: Double? {
        guard isPrepared, engine.isRunning, let first = programme.first(where: \.isPlaying), let node = first.lastRenderTime, node.isSampleTimeValid, let t = first.playerTime(forNodeTime: node) else { return nil }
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
        if isPrepared { programme.forEach { $0.stop() } }
    }

    private func resume() {
        guard !isResting else { return }
        if let film = playing { start(film, from: lastHeard) }
        beginAgain()
    }

    // MARK: Live mixing: four looping stems with faders

    func loop(_ audios: [Audio]) {
        looped = (audios, audios.map { _ in 1 })
        guard prepare(isShow: true) else { return }
        stems.forEach { $0.stop() }
        for (node, audio) in zip(stems, audios) {
            guard let b = buffer(audio) else { continue }
            node.scheduleBuffer(b, at: nil, options: .loops)
        }
        for (node, _) in zip(stems, audios) { startPlayer(node) }
    }

    func setStem(_ index: Int, gain: Float) {
        if stems.indices.contains(index) { stems[index].volume = gain }
        if looped?.gains.indices.contains(index) == true { looped?.gains[index] = gain }
    }

    func stopStems() {
        looped = nil
        if isPrepared { stems.forEach { $0.stop() } }
    }

    func silence() {
        bedTask?.cancel()
        bandTask?.cancel()
        (bedPlace, looped, isBandOn) = (nil, nil, false)
        playing = nil
        guard isPrepared else { return }
        ([bed, band, mouth] + programme + stems + spots + noises + mouths.map(\.node)).forEach { $0.stop() }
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
        node.installTap(onBus: 0, bufferSize: 4096, format: format) { @Sendable buffer, _ in
            try? file.write(from: buffer)
            guard let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            var sum: Float = 0
            for i in 0 ..< Int(buffer.frameLength) { sum += channel[i] * channel[i] }
            let level = sum / Float(buffer.frameLength)
            meter.withLock { $0 = max($0 ?? 0, level) }
        }
        print("tape", url.path)
    }

    /// The loudest moment on the tape since somebody asked last. Nil when nothing was written down.
    private nonisolated static let meter = OSAllocatedUnfairLock<Float?>(initialState: nil)

    /// How loud it was at most since the last time somebody asked, in decibels below full. Nil when nothing was written down.
    static func heard() -> Double? {
        let loudest = meter.withLock { now in defer { now = nil }; return now }
        return loudest.map { 10 * log10(max(1e-12, Double($0))) }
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
        startPlayer(node)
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
        node.volume = voices
        node.position = AVAudio3DPoint(x: place.x, y: place.y, z: place.z)
        node.scheduleBuffer(b)
        startPlayer(node)
    }

    /// A hand on the fader of a recorder, in decibels: whoever wears its headphones hears what it does. Nil when nobody has one in their hands.
    func mix(_ decibels: Double?) {
        // Seven decibels under what the needle says is as loud as it is without headphones.
        let wanted = decibels.map { Float(pow(10, min(9, max(-30, $0 - 7)) / 20)) } ?? 1
        guard isPrepared, abs(wanted - voices) > 0.004 else { return }
        voices = wanted
        for one in mouths { one.node.volume = wanted }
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
