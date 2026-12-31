import Foundation
import Observation
import SoundLab
import StageModel
import StudioCore
import SwiftUI
import Wording

/// What somebody has touched on the timeline.
enum Pick: Hashable {
    /// A piece of the picture, or the place where one was taken out.
    case clip(Int), seam(Int)
    /// A line by its number, a noise by its name, everybody's steps, or the air of the place.
    case line(Int), noise(String), steps, room
    case music
}

/// One scene in the cutting room: its picture, its four tracks, and what changes when somebody works on them. A fader is heard
/// at once. Only the track that was changed is made again, and the scene plays on meanwhile.
@Observable
final class SceneDesk {
    let player: FilmPlayer
    /// How loud every track is, for drawing it and for its needle.
    private(set) var levels: [Reel.Stem: LevelMap] = [:]
    private(set) var report: Reel.Report?
    private(set) var isMixing = false
    /// The moments of the performance at which somebody puts a foot down.
    private(set) var steps: [Double] = []
    /// How long the noises last that lie under the scene.
    private(set) var lengths: [String: Double] = [:]
    /// Somebody is speaking into the microphone. What is made meanwhile waits.
    @ObservationIgnored var isQuiet = false
    /// Only this track is heard, for as long as somebody listens to it. The film does not know of it.
    var solo: Reel.Stem? { didSet { listen() } }

    @ObservationIgnored private let game: Game
    @ObservationIgnored private let scene: Int
    /// Whoever writes the music has to hear it, whatever the film has promised.
    @ObservationIgnored private var hearsMusic: Bool
    @ObservationIgnored private var film: FilmProject
    @ObservationIgnored private var made: [Reel.Stem: (key: AnyHashable, audio: Audio)] = [:]
    /// How far the music steps back, and from which voices.
    @ObservationIgnored private var stepsBack: [Double] = []
    @ObservationIgnored private var work: Task<Void, Never>?
    /// What brings the scene to the loudness of the finished film.
    @ObservationIgnored private var lift: Float = 1
    @ObservationIgnored private var isAsked = false

    init(game: Game, film: FilmProject, scene: Int, hearsMusic: Bool = false) {
        self.game = game
        self.film = film
        self.scene = scene
        self.hearsMusic = hearsMusic
        player = FilmPlayer(game: game, film: film, only: scene, isCut: true)
        player.seek(0)
        // Round the picture of a cutting room there is nothing.
        game.stage.monitor.outsideDim = 0
        player.onEnd = { [weak self] in self?.player.seek(0) }
        update(film, isNew: true)
    }

    private var scenes: SceneWork { film.scenes[scene] }

    /// What a track is made of. As long as that stays the same, so does the track.
    private func key(_ stem: Reel.Stem) -> AnyHashable {
        let work = scenes, cut: [AnyHashable] = [work.start, work.end ?? -1, work.outs ?? [], work.performance?.duration ?? 0]
        switch stem {
        case .voices: return cut + [work.sound?.lines ?? [:], game.company.tape.edition, work.tongue ?? .english] as [AnyHashable]
        case .room: return cut + [work.sound?.room ?? "", work.sound?.roomGain ?? 0] as [AnyHashable]
        case .foley: return cut + [work.sound?.effects ?? [], work.sound?.hasSteps ?? true, work.sound?.stepsGain ?? 0] as [AnyHashable]
        case .music: return cut + [work.cue ?? MusicCue(start: -1, end: -1), film.music, film.rule ?? .oneLens, hearsMusic] as [AnyHashable]
        }
    }

    func listenForMusic(_ hears: Bool) {
        guard hears != hearsMusic else { return }
        hearsMusic = hears
        update(film)
    }

    /// Takes in what somebody has changed. The picture follows at once, the faders too, and a track as soon as it is made.
    func update(_ film: FilmProject, isNew: Bool = false) {
        let old = self.film
        self.film = film
        player.update(film)
        if !isNew, !player.isPlaying { player.glance(at: player.time) }
        if old.mix != film.mix { listen() }
        guard isNew || old.mix != film.mix || Reel.Stem.allCases.contains(where: { made[$0]?.key != key($0) }) else { return }
        work?.cancel()
        work = Task { await mix(after: isNew ? 0 : 160) }
    }

    private func mix(after rest: Int) async {
        // A hand that still moves would only have to wait for what it is about to change.
        try? await Task.sleep(for: .milliseconds(rest))
        guard !Task.isCancelled else { return }
        isMixing = true
        defer { isMixing = false }
        let stale = Reel.Stem.allCases.filter { made[$0]?.key != key($0) }, keys = Dictionary(uniqueKeysWithValues: stale.map { ($0, key($0)) })
        if !stale.isEmpty {
            guard let plan = try? await Soundtrack.plan(film, company: game.company, only: scene, isCut: true, hasMusic: hearsMusic ? true : nil), !Task.isCancelled else { return }
            steps = plan.scenes.first?.steps.map(\.time) ?? []
            for stem in stale {
                let track = await Task.detached(priority: .userInitiated) { () -> (Audio, LevelMap) in
                    let audio = plan.track(stem, kit: .shared)
                    return (audio, LevelMap(audio))
                }.value
                guard !Task.isCancelled else { return }
                made[stem] = keys[stem].map { ($0, track.0) }
                levels[stem] = track.1
            }
        }
        let noises = Set((scenes.sound?.effects ?? []).map(\.sound)).subtracting(lengths.keys)
        if !noises.isEmpty {
            let new = await Task.detached(priority: .userInitiated) { Dictionary(uniqueKeysWithValues: noises.map { ($0, SoundKit.shared.thing($0).duration) }) }.value
            lengths.merge(new) { $1 }
        }
        let stems = made.mapValues(\.audio), mix = film.mix
        let done = await Task.detached(priority: .userInitiated) { () -> (music: Audio, report: Reel.Report) in
            let voices = (stems[.voices] ?? Audio(seconds: 0)).scaled(mix.gain(.voices))
            return (Reel.stepBack(stems[.music] ?? Audio(seconds: 0), under: voices, by: mix.duck).music, Reel.mix(stems, mix).report)
        }.value
        guard !Task.isCancelled else { return }
        report = done.report
        lift = Decibel.gain(done.report.lift)
        let back = [mix.duck, Double(mix.gain(.voices))]
        // Where only a fader has moved, the sound that is running already has the right words in it.
        guard !stale.isEmpty || back != stepsBack || player.tracks == nil else {
            listen()
            if isAsked { isAsked = false; player.play() }
            return
        }
        stepsBack = back
        player.tracks = SoundStage.Programme(tracks: Reel.Stem.allCases.map { $0 == .music ? done.music : stems[$0] ?? Audio(seconds: 0) }, gains: gains)
        LaunchPlan.log("desk \(stale.map(\.rawValue).joined(separator: " ")) made")
        // The new tracks take over where the old ones are.
        if !isQuiet, player.isPlaying || isAsked { player.play(from: player.time) }
        isAsked = false
    }

    private var gains: [Float] { Reel.Stem.allCases.map { solo != nil && solo != $0 ? 0 : film.mix.gain($0) * lift } }

    private func listen() {
        player.tracks?.gains = gains
        guard player.isPlaying else { return }
        for (i, gain) in gains.enumerated() { game.sound.setTrack(i, gain: gain) }
    }

    /// How far the needle of a track stands just now, in dB.
    func needle(_ stem: Reel.Stem) -> Double {
        guard player.isPlaying, let map = levels[stem], solo == nil || solo == stem else { return -100 }
        return map.needle(at: player.time) + Decibel.level(Double(film.mix.gain(stem) * lift))
    }

    // MARK: The keys under the picture

    var isPlaying: Bool { player.isPlaying }

    func toggle() {
        if player.isPlaying { player.pause(); return }
        // Before the first mix is done there is nothing to hear, and a scene without its sound would teach nothing.
        if player.tracks == nil { isAsked.toggle(); return }
        player.play()
    }

    func play(from time: Double) {
        guard player.tracks != nil else { player.glance(at: time); isAsked = true; return }
        player.play(from: time)
    }

    /// Plays what somebody has just changed, as soon as it can be heard.
    func play(_ film: FilmProject, from time: Double) {
        update(film)
        if made.count == Reel.Stem.allCases.count, Reel.Stem.allCases.allSatisfy({ made[$0]?.key == key($0) }) { play(from: time); return }
        player.glance(at: time)
        isAsked = true
    }

    /// Shows a moment of a film that has changed under the hand.
    func show(_ film: FilmProject, at time: Double) {
        player.update(film)
        player.glance(at: time)
    }

    func close() {
        work?.cancel()
        player.stop()
    }
}

extension SceneWork {
    /// An angle by the name of who is in it.
    func title(of shot: Shot, names: [String: String]) -> String {
        guard let angle = shot.angle else { return shot.name.said }
        let who = angle.favours.flatMap { names[$0] } ?? ""
        // Whoever has looked up at somebody wants to find that again.
        if shot.id.hasPrefix(InsideScene.mine), shot.name != angle.name { return who.isEmpty ? shot.name.said : say("\(shot.name.said), \(who)") }
        return switch angle {
        case .master: say("Wide")
        case .insert: say("Profile")
        case .overA, .overB: say("Over, \(who)")
        case .closeA, .closeB: say("Close, \(who)")
        }
    }
}
