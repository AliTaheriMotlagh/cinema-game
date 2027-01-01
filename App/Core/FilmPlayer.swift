import FilmScience
import Foundation
import Observation
import SoundLab
import StageModel
import StudioCore

/// Plays a film, or one scene of it, on the stage in time with its sound.
@Observable
final class FilmPlayer {
    private(set) var isPlaying = false
    private(set) var time = 0.0
    private(set) var isPreparing = false
    private(set) var report: Reel.Report?
    private(set) var moment: FilmProject.Moment = .title(0)
    /// The shot on the screen. It changes only at a cut, so whoever shows it is not asked again for every picture.
    private(set) var shot = ""

    /// Holds the camera instead of the edit: a player operating a shot, or a lesson that wants its own angle.
    @ObservationIgnored var hand: ((Double, People) -> CameraState)?
    /// Changes the camera of a finished shot on its way to the screen: accidents that were printed.
    @ObservationIgnored var touch: ((CameraState, Shot, Double) -> CameraState)?
    @ObservationIgnored var onEnd: (() -> Void)?

    @ObservationIgnored private let game: Game
    @ObservationIgnored private(set) var film: FilmProject
    @ObservationIgnored private let only: Int?
    /// One scene as it was cut, and not the whole performance: what the editor took out is not there.
    @ObservationIgnored private let isCut: Bool
    /// Tracks with a fader each, for somebody who is still at work on them. They take the place of the finished soundtrack.
    @ObservationIgnored var tracks: SoundStage.Programme?
    @ObservationIgnored private(set) var soundtrack: Audio?
    @ObservationIgnored private let head: Playhead
    @ObservationIgnored private var openScene = -1
    @ObservationIgnored private var lastShot = ""
    @ObservationIgnored private var lastTime = 0.0
    @ObservationIgnored private var follow: Task<Void, Never>?
    @ObservationIgnored private var stageTime = 0.0

    init(game: Game, film: FilmProject, only: Int? = nil, isCut: Bool = false) {
        self.game = game
        self.film = film
        self.only = only
        self.isCut = isCut
        head = Playhead(sound: game.sound)
        // A clean picture. Whoever plays the film may switch measuring tools on again.
        game.stage.monitor = Monitor()
    }

    var duration: Double { only.map { isCut ? film.scenes[$0].length : film.scenes[$0].performance?.duration ?? 1 } ?? film.length }

    /// Takes in changes made while editing.
    func update(_ film: FilmProject) { self.film = film }

    /// Hangs another print of the film on the projector while it runs.
    func project(_ film: FilmProject) {
        self.film = film
        game.stage.setup.grade = film.shown
    }

    /// Mixes the soundtrack for what is on the bench now.
    func prepare(hasMusic: Bool? = nil) async {
        isPreparing = true
        defer { isPreparing = false }
        guard let plan = try? await Soundtrack.plan(film, company: game.company, only: only, isCut: isCut, hasMusic: hasMusic) else { return }
        let done = await Soundtrack.mix(plan)
        guard !Task.isCancelled else { return }
        soundtrack = done.audio
        report = done.report
        LaunchPlan.log(String(format: "mix %.0f s, %.1f LUFS, peak %.1f dB, voices over music %.1f dB", done.audio.duration, done.report.loudness, done.report.peak, done.report.voiceOverMusic ?? 0))
    }

    /// - Parameter isSilent: The picture alone, for somebody who is speaking into a microphone.
    func play(from: Double? = nil, isSilent: Bool = false) {
        if let from { time = from }
        if time >= duration - 0.05 { time = 0 }
        let isShowing = isPlaying
        openScene = -1
        isPlaying = true
        game.player = self
        // The set first, then the sound: a scene that takes a moment to come must not lose its first lines.
        show()
        head.start(isSilent ? nil : tracks ?? soundtrack.map(SoundStage.Programme.init), from: time, isShowing: isShowing)
        // The stage draws; this keeps the time and swaps sets.
        follow?.cancel()
        follow = Task { [weak self] in
            while !Task.isCancelled, let self, self.isPlaying {
                self.advance()
                try? await Task.sleep(for: .milliseconds(12))
            }
        }
    }

    func pause() {
        isPlaying = false
        follow?.cancel()
        head.stop()
    }

    func seek(_ t: Double) {
        let was = isPlaying
        pause()
        time = min(max(t, 0), duration)
        openScene = -1
        show()
        if was { play() }
    }

    /// Draws the present moment again after the film changed under it.
    func refresh() {
        openScene = -1
        show()
    }

    /// Goes to a moment on a set that stands already. Fast enough for a hand that pulls a timeline along.
    func glance(at t: Double) {
        if isPlaying { pause() }
        time = min(max(t, 0), duration)
        show()
    }

    /// Leaves the stage. When the next film stands on it already, its camera and its clock stay as they are.
    func stop() {
        pause()
        guard game.stage.film === self else { return }
        game.stage.pilot = nil
        game.stage.clock = nil
    }

    private func advance() {
        // The next film has come on while this screen was still going away.
        if let film = game.stage.film, film !== self { pause(); return }
        time = head.tick()
        let isOver = time >= duration
        if isOver { time = duration }
        show()
        if isOver {
            isPlaying = false
            head.stop()
            onEnd?()
        }
    }

    /// Puts the moment on the stage.
    private func show() {
        if let only {
            stageTime = isCut ? film.scenes[only].stageTime(at: time) : time
            openIfNeeded(only)
            if let cut = film.scenes[only].cut(at: stageTime) {
                moment = .scene(index: only, time: stageTime, shot: cut.shot, isCut: false)
                if shot != cut.shot { shot = cut.shot }
            }
        } else {
            moment = film.moment(at: time)
            if case let .scene(index, t, _, _) = moment { stageTime = t; openIfNeeded(index) }
        }
        game.stage.clock = { [weak self] in self?.liveStageTime ?? 0 }
        // Also while the titles run and no scene stands there yet, or the film would take the stage for that of the one before, and stop.
        game.stage.film = self
    }

    private var liveStageTime: Double {
        guard isPlaying else { return stageTime }
        let now = head.picture()
        if let only { return isCut ? film.scenes[only].stageTime(at: now) : min(now, duration) }
        guard case let .scene(index, _, _, _) = moment else { return stageTime }
        return film.scenes[index].stageTime(at: now - film.start(ofScene: index))
    }

    private func openIfNeeded(_ index: Int) {
        guard openScene != index else { return }
        openScene = index
        lastShot = ""
        let work = film.scenes[index], stage = game.stage
        let (insets, monitor, tick, allowsCamera) = (stage.insets, stage.monitor, stage.onTick, stage.allowsCamera)
        stage.open(Setup(state: work.state, grade: film.shown), performance: work.performance)
        stage.film = self
        stage.hidesGear = true
        stage.insets = insets
        stage.monitor = monitor
        stage.onTick = tick
        stage.allowsCamera = hand != nil && allowsCamera
        stage.pilot = { [weak self] t, people in
            guard let self, index < film.scenes.count else { return (work.state.camera, false) }
            if let hand {
                game.stage.touch()
                return (hand(t, people), false)
            }
            let live = film.scenes[index]
            guard let cut = live.cut(at: t), let shot = live.shot(cut.shot) else { return (work.state.camera, false) }
            // Another shot, or the same one after a piece was taken out.
            let isCut = shot.id != lastShot || t - lastTime > 0.25 || t < lastTime
            (lastShot, lastTime) = (shot.id, t)
            let camera = shot.take.camera(at: t)
            return (touch?(camera, shot, t) ?? camera, isCut)
        }
    }
}

extension Game {
    /// A scene with its first cast: acted, voiced and lit, for lessons that need something to happen.
    func rehearsal(of scene: String, reading: Reading? = nil) async throws -> (film: FilmProject, index: Int) {
        let story = Story.of(scene)
        var film = FilmProject(story: story) { try? self.content.manifest($0) }
        guard let index = film.scenes.firstIndex(where: { $0.scene == scene }) else { throw CocoaError(.fileNoSuchFile) }
        film.scenes[index].reading = reading
        film.scenes[index].performance = try await company.rehearse(film.scenes[index])
        await whenPresent()
        try company.call(film.scenes[index]).light(&film.scenes[index], meter: stage.meter)
        film.scenes[index].isLitByPlayer = true
        return (film, index)
    }
}
