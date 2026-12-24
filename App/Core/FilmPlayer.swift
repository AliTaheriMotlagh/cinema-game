import FilmScience
import Foundation
import Observation
import SoundLab
import StageModel
import StudioCore

/// Builds a film's soundtrack from its scenes.
enum Soundtrack {
    /// Everything needed, gathered on the main actor, then mixed anywhere.
    struct Plan: Sendable {
        struct Scene: Sendable {
            var start: Double
            var range: ClosedRange<Double>
            var set: String
            var isNight: Bool
            var voices: [(time: Double, audio: Audio)]
            var steps: [(time: Double, seed: UInt64)]
        }

        var scenes: [Scene]
        var duration: Double
        var pictures: ClosedRange<Double>
        var music: ScoreSettings
        var mix: MixSettings
    }

    @MainActor
    static func plan(_ film: FilmProject, company: Company, only: Int? = nil) async throws -> Plan {
        var scenes: [Plan.Scene] = []
        for (i, work) in film.scenes.enumerated() where only == nil || only == i {
            let call = try company.call(work), voices = await company.record(work, manifest: call.manifest)
            let lines = work.performance?.lines ?? []
            scenes.append(.init(
                start: only == nil ? film.start(ofScene: i) : 0, range: only == nil ? work.range : 0 ... (work.performance?.duration ?? 1), set: work.state.set,
                isNight: !(6.5 ... 18.5).contains(work.state.atmosphere.hour), voices: lines.compactMap { item in voices[item.line.index].map { (item.line.time, $0.audio) } }, steps: call.foley(work)))
        }
        let total = only == nil ? film.length : scenes.first.map { $0.range.upperBound } ?? 1
        return Plan(scenes: scenes, duration: total, pictures: only == nil ? 0 ... (FilmProject.titleLength + film.picturesLength) : 0 ... total, music: film.music, mix: film.mix)
    }

    nonisolated static func reel(_ plan: Plan, hasMusic: Bool = true) -> Reel {
        var reel = Reel(duration: plan.duration)
        for scene in plan.scenes {
            let length = scene.range.upperBound - scene.range.lowerBound, room = Room.of(set: scene.set)
            func place(_ audio: Audio, on stem: Reel.Stem, at time: Double, gain: Double = 0) {
                guard scene.range.contains(time) else { return }
                reel.place(audio, on: stem, at: scene.start + time - scene.range.lowerBound, gain: gain)
            }
            var bed = Ambience.bed(set: scene.set, isNight: scene.isNight, seconds: 16).looped(to: length + 0.8)
            fade(&bed, 0.4)
            reel.place(bed, on: .room, at: max(0, scene.start - 0.4))
            for voice in scene.voices { place(room.apply(voice.audio, tail: 0.6), on: .voices, at: voice.time) }
            let surface = Foley.Surface.of(set: scene.set)
            for step in scene.steps { place(room.apply(Foley.footstep(surface, seed: step.seed), tail: 0.5), on: .foley, at: step.time) }
        }
        if hasMusic {
            reel.place(Score.render(plan.music, seconds: plan.pictures.upperBound), on: .music, at: 0)
            // The credits get the theme back, a little brighter.
            let left = plan.duration - plan.pictures.upperBound
            if left > 4 {
                var end = plan.music
                end.tension *= 0.3
                end.density = min(1, end.density + 0.25)
                reel.place(Score.render(end, seconds: left), on: .music, at: plan.pictures.upperBound, gain: 7)
            }
        }
        return reel
    }

    private nonisolated static func fade(_ audio: inout Audio, _ seconds: Double) {
        let n = min(audio.count / 2, Int(seconds * Audio.rate))
        for i in 0 ..< n {
            let g = Float(i) / Float(n), j = audio.count - 1 - i
            audio.left[i] *= g
            audio.right[i] *= g
            audio.left[j] *= g
            audio.right[j] *= g
        }
    }

    static func mix(_ plan: Plan) async -> (audio: Audio, report: Reel.Report) {
        await Task.detached(priority: .userInitiated) { reel(plan).mix(plan.mix) }.value
    }
}

/// Plays a film, or one scene of it, on the stage in time with its sound.
@Observable
final class FilmPlayer {
    private(set) var isPlaying = false
    private(set) var time = 0.0
    private(set) var isPreparing = false
    private(set) var report: Reel.Report?
    private(set) var moment: FilmProject.Moment = .title(0)

    @ObservationIgnored private let game: Game
    @ObservationIgnored private var film: FilmProject
    @ObservationIgnored private var only: Int?
    @ObservationIgnored private(set) var soundtrack: Audio?
    @ObservationIgnored private var wallStart = 0.0
    @ObservationIgnored private var openScene = -1
    @ObservationIgnored private var lastShot = ""
    @ObservationIgnored private var follow: Task<Void, Never>?

    init(game: Game, film: FilmProject, only: Int? = nil) {
        self.game = game
        self.film = film
        self.only = only
    }

    var duration: Double { only.map { film.scenes[$0].performance?.duration ?? 1 } ?? film.length }

    /// Takes in changes made while editing.
    func update(_ film: FilmProject) { self.film = film }

    func prepare() async {
        isPreparing = true
        defer { isPreparing = false }
        guard let plan = try? await Soundtrack.plan(film, company: game.company, only: only) else { return }
        let done = await Soundtrack.mix(plan)
        soundtrack = done.audio
        report = done.report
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
                try? await Task.sleep(for: .milliseconds(8))
            }
        }
        advance()
    }

    func pause() {
        isPlaying = false
        follow?.cancel()
        game.sound.stopProgramme()
        game.stage.clock = { [time = stageTime] in time }
    }

    func seek(_ t: Double) {
        let was = isPlaying
        pause()
        time = min(max(t, 0), duration)
        openScene = -1
        show()
        if was { play() }
    }

    private var stageTime = 0.0

    private func now() -> Double {
        let wall = CACurrentMediaTime() - wallStart
        guard let heard = game.sound.programmeTime else { return wall }
        // Follow the sound card, but glide rather than jump.
        if abs(heard - wall) > 0.05 { wallStart = CACurrentMediaTime() - heard }
        return heard
    }

    private func advance() {
        time = now()
        if time >= duration {
            time = duration
            isPlaying = false
            game.sound.stopProgramme()
        }
        show()
    }

    /// Puts the moment on the stage.
    private func show() {
        let stage = game.stage
        if let only {
            let work = film.scenes[only]
            stageTime = time
            openIfNeeded(only)
            if let cut = work.cut(at: time) { moment = .scene(index: only, time: time, shot: cut.shot, isCut: false) }
        } else {
            moment = film.moment(at: time)
            if case let .scene(index, t, _, _) = moment { stageTime = t; openIfNeeded(index) }
        }
        stage.clock = { [weak self] in self?.liveStageTime ?? 0 }
    }

    private var liveStageTime: Double {
        guard isPlaying, case let .scene(index, _, _, _) = moment else { return stageTime }
        let t = now()
        return only == nil ? min(t - film.start(ofScene: index) + film.scenes[index].range.lowerBound, film.scenes[index].range.upperBound) : t
    }

    private func openIfNeeded(_ index: Int) {
        guard openScene != index else { return }
        openScene = index
        lastShot = ""
        let work = film.scenes[index]
        let insets = game.stage.insets
        game.stage.open(Setup(state: work.state, grade: film.grade), performance: work.performance)
        game.stage.hidesGear = true
        game.stage.allowsCamera = false
        game.stage.insets = insets
        game.stage.pilot = { [weak self] t, _ in
            guard let self, index < self.film.scenes.count else { return (work.state.camera, false) }
            let live = self.film.scenes[index]
            guard let cut = live.cut(at: t), let shot = live.shot(cut.shot) else { return (work.state.camera, false) }
            let isCut = shot.id != self.lastShot
            self.lastShot = shot.id
            return (shot.take.camera(at: t), isCut)
        }
    }

    func stop() {
        follow?.cancel()
        isPlaying = false
        game.sound.stopProgramme()
        game.stage.pilot = nil
        game.stage.clock = nil
    }
}
