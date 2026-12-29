import Foundation
import SoundLab
import StudioCore

/// Builds a film's soundtrack from its scenes. What lies where is decided in StudioCore; here the recordings are fetched.
enum Soundtrack {
    /// Everything needed, gathered on the main actor, then mixed anywhere. With `hasMusic` left open, the film's own rule
    /// decides. One scene alone is its whole performance, or only what the editor has left of it.
    @MainActor
    static func plan(_ film: FilmProject, company: Company, only: Int? = nil, isCut: Bool = false, hasMusic: Bool? = nil) async throws -> FilmSound {
        var scenes: [FilmSound.Scene] = []
        for (i, work) in film.scenes.enumerated() where only == nil || only == i {
            let call = try company.call(work), said = await company.record(work, manifest: call.manifest)
            let voices = (work.performance?.lines ?? []).compactMap { item -> FilmSound.Voice? in
                let edit = work.lineWork(item.line.index)
                // A line that was recorded again takes the place of the one from the set.
                guard !edit.isOut, let audio = edit.take.flatMap({ company.tape.take($0)?.audio }) ?? said[item.line.index]?.audio else { return nil }
                return .init(line: item.line.index, time: item.line.time + edit.shift, audio: audio, gain: edit.gain)
            }
            scenes.append(.init(start: only == nil ? film.start(ofScene: i) : 0, work: only == nil || isCut ? work : work.uncut, voices: voices, steps: call.foley(work)))
        }
        let scores = hasMusic ?? (film.rule != .noMusic)
        let total = only == nil ? film.length : scenes.first?.work.length ?? 1
        return FilmSound(scenes: scenes, duration: total, pictures: only == nil ? FilmProject.titleLength + film.picturesLength : total, music: scores || hasMusic == nil ? film.music : nil, scoresPictures: scores, mix: film.mix)
    }

    static func mix(_ plan: FilmSound) async -> (audio: Audio, report: Reel.Report) {
        await Task.detached(priority: .userInitiated) { plan.reel(kit: .shared).mix(plan.mix) }.value
    }

    /// The four stems of a scene, for a mixing desk whose faders move while it plays.
    static func stems(_ plan: FilmSound) async -> [Audio] {
        await Task.detached(priority: .userInitiated) { Reel.Stem.allCases.map { plan.track($0, kit: .shared) } }.value
    }
}
