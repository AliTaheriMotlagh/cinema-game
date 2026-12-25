import FilmScience
import Foundation
import Observation
import QuartzCore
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

    /// Holds the camera instead of the edit: a player operating a shot, or a lesson that wants its own angle.
    @ObservationIgnored var hand: ((Double, People) -> CameraState)?
    /// Changes the camera of a finished shot on its way to the screen: accidents that were printed.
    @ObservationIgnored var touch: ((CameraState, Shot, Double) -> CameraState)?
    @ObservationIgnored var onEnd: (() -> Void)?

    @ObservationIgnored private let game: Game
    @ObservationIgnored private(set) var film: FilmProject
    @ObservationIgnored private let only: Int?
    @ObservationIgnored private(set) var soundtrack: Audio?
    @ObservationIgnored private var wallStart = 0.0
    @ObservationIgnored private var openScene = -1
    @ObservationIgnored private var lastShot = ""
    @ObservationIgnored private var follow: Task<Void, Never>?
    @ObservationIgnored private var stageTime = 0.0

    init(game: Game, film: FilmProject, only: Int? = nil) {
        self.game = game
        self.film = film
        self.only = only
        // A clean picture. Whoever plays the film may switch measuring tools on again.
        game.stage.monitor = Monitor()
    }

    var duration: Double { only.map { film.scenes[$0].performance?.duration ?? 1 } ?? film.length }

    /// Takes in changes made while editing.
    func update(_ film: FilmProject) { self.film = film }

    /// Mixes the soundtrack for what is on the bench now.
    func prepare(hasMusic: Bool? = nil) async {
        isPreparing = true
        defer { isPreparing = false }
        guard let plan = try? await Soundtrack.plan(film, company: game.company, only: only, hasMusic: hasMusic) else { return }
        let done = await Soundtrack.mix(plan)
        guard !Task.isCancelled else { return }
        soundtrack = done.audio
        report = done.report
        LaunchPlan.log(String(format: "mix %.0f s, %.1f LUFS, peak %.1f dB, voices over music %.1f dB", done.audio.duration, done.report.loudness, done.report.peak, done.report.voiceOverMusic ?? 0))
    }

    func play(from: Double? = nil) {
        if let from { time = from }
        if time >= duration - 0.05 { time = 0 }
        openScene = -1
        isPlaying = true
        wallStart = CACurrentMediaTime() - time
        if let soundtrack { game.sound.start(soundtrack, from: time) }
        // The stage draws; this keeps the time and swaps sets.
        follow?.cancel()
        follow = Task { [weak self] in
            while !Task.isCancelled, let self, self.isPlaying {
                self.advance()
                try? await Task.sleep(for: .milliseconds(12))
            }
        }
        advance()
    }

    func pause() {
        isPlaying = false
        follow?.cancel()
        game.sound.stopProgramme()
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

    func stop() {
        follow?.cancel()
        isPlaying = false
        game.sound.stopProgramme()
        game.stage.pilot = nil
        game.stage.clock = nil
    }

    private func now() -> Double {
        let wall = CACurrentMediaTime() - wallStart
        guard let heard = game.sound.programmeTime else { return wall }
        // The sound card reports in blocks, so follow it gently and jump only when far out.
        let off = heard - wall
        wallStart -= abs(off) > 0.12 ? off : off * 0.08
        return CACurrentMediaTime() - wallStart
    }

    private func advance() {
        time = max(0, now())
        let isOver = time >= duration
        if isOver { time = duration }
        show()
        if isOver {
            isPlaying = false
            game.sound.stopProgramme()
            onEnd?()
        }
    }

    /// Puts the moment on the stage.
    private func show() {
        if let only {
            stageTime = time
            openIfNeeded(only)
            if let cut = film.scenes[only].cut(at: time) { moment = .scene(index: only, time: time, shot: cut.shot, isCut: false) }
        } else {
            moment = film.moment(at: time)
            if case let .scene(index, t, _, _) = moment { stageTime = t; openIfNeeded(index) }
        }
        game.stage.clock = { [weak self] in self?.liveStageTime ?? 0 }
    }

    private var liveStageTime: Double {
        guard isPlaying else { return stageTime }
        if only != nil { return min(max(0, now()), duration) }
        guard case let .scene(index, _, _, _) = moment else { return stageTime }
        let range = film.scenes[index].range
        return min(max(now() - film.start(ofScene: index) + range.lowerBound, range.lowerBound), range.upperBound)
    }

    private func openIfNeeded(_ index: Int) {
        guard openScene != index else { return }
        openScene = index
        lastShot = ""
        let work = film.scenes[index], stage = game.stage
        let (insets, monitor, tick, allowsCamera) = (stage.insets, stage.monitor, stage.onTick, stage.allowsCamera)
        stage.open(Setup(state: work.state, grade: film.grade), performance: work.performance)
        stage.hidesGear = true
        stage.insets = insets
        stage.monitor = monitor
        stage.onTick = tick
        stage.allowsCamera = hand != nil && allowsCamera
        stage.pilot = { [weak self] t, people in
            guard let self, index < film.scenes.count else { return (work.state.camera, false) }
            if let hand { return (hand(t, people), false) }
            let live = film.scenes[index]
            guard let cut = live.cut(at: t), let shot = live.shot(cut.shot) else { return (work.state.camera, false) }
            let isCut = shot.id != lastShot
            lastShot = shot.id
            let camera = shot.take.camera(at: t)
            return (touch?(camera, shot, t) ?? camera, isCut)
        }
    }
}

extension Game {
    /// A scene with its first cast: acted, voiced and lit, for lessons that need something to happen.
    func rehearsal(of scene: String, reading: Reading? = nil) async throws -> (film: FilmProject, index: Int) {
        let story = Story.all.first { $0.scenes.contains { $0.id == scene } } ?? Story.all[0]
        var film = FilmProject(story: story) { try? self.content.manifest($0) }
        guard let index = film.scenes.firstIndex(where: { $0.scene == scene }) else { throw CocoaError(.fileNoSuchFile) }
        film.scenes[index].reading = reading
        film.scenes[index].performance = try await company.rehearse(film.scenes[index])
        try company.call(film.scenes[index]).light(&film.scenes[index], meter: stage.meter)
        film.scenes[index].isLitByPlayer = true
        return (film, index)
    }
}
