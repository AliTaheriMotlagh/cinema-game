import Foundation
import SoundLab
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
        var music: ScoreSettings?
        /// Some films keep their music for the credits.
        var scoresPictures = true
        var mix: MixSettings
    }

    /// With `hasMusic` left open, the film's own rule decides.
    @MainActor
    static func plan(_ film: FilmProject, company: Company, only: Int? = nil, hasMusic: Bool? = nil) async throws -> Plan {
        var scenes: [Plan.Scene] = []
        for (i, work) in film.scenes.enumerated() where only == nil || only == i {
            let call = try company.call(work), voices = await company.record(work, manifest: call.manifest)
            let lines = work.performance?.lines ?? []
            scenes.append(.init(
                start: only == nil ? film.start(ofScene: i) : 0, range: only == nil ? work.range : 0 ... (work.performance?.duration ?? 1), set: work.state.set,
                isNight: !(6.5 ... 18.5).contains(work.state.atmosphere.hour), voices: lines.compactMap { item in voices[item.line.index].map { (item.line.time, $0.audio) } }, steps: call.foley(work)
            ))
        }
        let scores = hasMusic ?? (film.rule != .noMusic)
        let total = only == nil ? film.length : scenes.first.map(\.range.upperBound) ?? 1
        return Plan(scenes: scenes, duration: total, pictures: only == nil ? 0 ... (FilmProject.titleLength + film.picturesLength) : 0 ... total, music: scores || hasMusic == nil ? film.music : nil, scoresPictures: scores, mix: film.mix)
    }

    nonisolated static func reel(_ plan: Plan) -> Reel {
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
        if let music = plan.music {
            if plan.scoresPictures { reel.place(Score.render(music, seconds: plan.pictures.upperBound), on: .music, at: 0) }
            // The credits get the theme back, a little brighter.
            let left = plan.duration - plan.pictures.upperBound
            if left > 4 {
                var end = music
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

    /// The four stems of a reel, for a mixing desk whose faders move while it plays.
    static func stems(_ plan: Plan) async -> [Audio] {
        await Task.detached(priority: .userInitiated) {
            let reel = reel(plan)
            return Reel.Stem.allCases.map(reel.stem)
        }.value
    }
}
