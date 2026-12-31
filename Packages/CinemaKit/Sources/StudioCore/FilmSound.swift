import Foundation
import SoundLab
import StageModel

/// Everything that is heard in a film, or in one scene of it: decisions and recordings, from which the tracks are made.
public struct FilmSound: Sendable {
    public struct Voice: Sendable {
        /// The number of the line in the performance.
        public var line: Int
        /// The moment of the performance at which it begins.
        public var time: Double
        public var audio: Audio
        public var gain: Double

        public init(line: Int, time: Double, audio: Audio, gain: Double = 0) {
            self.line = line
            self.time = time
            self.audio = audio
            self.gain = gain
        }
    }

    public struct Scene: Sendable {
        /// Seconds of the film before it.
        public var start: Double
        public var work: SceneWork
        public var voices: [Voice]
        public var steps: [(time: Double, seed: UInt64)]

        public init(start: Double, work: SceneWork, voices: [Voice], steps: [(time: Double, seed: UInt64)]) {
            self.start = start
            self.work = work
            self.voices = voices
            self.steps = steps
        }
    }

    public var scenes: [Scene]
    public var duration: Double
    /// Seconds from the beginning to the last picture. After it come the credits.
    public var pictures: Double
    public var music: ScoreSettings?
    /// Some films keep their music for the credits.
    public var scoresPictures: Bool
    public var mix: MixSettings

    public init(scenes: [Scene], duration: Double, pictures: Double, music: ScoreSettings?, scoresPictures: Bool = true, mix: MixSettings) {
        self.scenes = scenes
        self.duration = duration
        self.pictures = pictures
        self.music = music
        self.scoresPictures = scoresPictures
        self.mix = mix
    }

    public func reel(kit: SoundKit) -> Reel {
        var reel = Reel(duration: duration)
        for stem in Reel.Stem.allCases { lay(stem, on: &reel, kit: kit) }
        return reel
    }

    /// One track, from the first second to the last.
    public func track(_ stem: Reel.Stem, kit: SoundKit) -> Audio {
        var reel = Reel(duration: duration)
        lay(stem, on: &reel, kit: kit)
        return reel.stem(stem)
    }

    private func lay(_ stem: Reel.Stem, on reel: inout Reel, kit: SoundKit) {
        switch stem {
        case .voices: for scene in scenes { speak(scene, on: &reel) }
        case .room: for scene in scenes { air(scene, on: &reel, kit: kit) }
        case .foley: for scene in scenes { noises(scene, on: &reel, kit: kit) }
        case .music: score(on: &reel, kit: kit)
        }
    }

    private func speak(_ scene: Scene, on reel: inout Reel) {
        let work = scene.work, room = Room.of(set: work.state.set)
        for voice in scene.voices {
            let parts = work.parts(of: voice.audio.duration, from: voice.time)
            for part in parts {
                let isWhole = part.source.upperBound - part.source.lowerBound > voice.audio.duration - 0.01
                let dry = isWhole ? voice.audio : voice.audio.part(part.source)
                reel.place(room.apply(dry, tail: 0.6), on: .voices, at: scene.start + part.time, gain: voice.gain)
            }
        }
    }

    private func air(_ scene: Scene, on reel: inout Reel, kit: SoundKit) {
        let work = scene.work, length = work.length, isNight = !(6.5 ... 18.5).contains(work.state.atmosphere.hour)
        let recorded = work.sound?.room.map { kit.room($0, seconds: 14) } ?? kit.bed(set: work.state.set, isNight: isNight)
        var bed = recorded.looped(to: length + 0.8)
        bed.fade(in: 0.4, out: 0.4)
        reel.place(bed, on: .room, at: max(0, scene.start - 0.4), gain: work.sound?.roomGain ?? 0)
    }

    private func noises(_ scene: Scene, on reel: inout Reel, kit: SoundKit) {
        let work = scene.work, room = Room.of(set: work.state.set), range = work.range
        if work.sound?.hasSteps ?? true {
            let surface = Foley.Surface.of(set: work.state.set), gain = work.sound?.stepsGain ?? 0
            for step in scene.steps where range.contains(step.time) && !work.isOut(step.time) {
                reel.place(room.apply(kit.footstep(surface, seed: step.seed), tail: 0.5), on: .foley, at: scene.start + work.filmTime(of: step.time), gain: gain)
            }
        }
        for noise in work.sound?.effects ?? [] where range.contains(noise.time) {
            let audio = kit.thing(noise.sound)
            reel.place(SoundThing.named(noise.sound).isInside ? room.apply(audio, tail: 0.5) : audio, on: .foley, at: scene.start + work.filmTime(of: noise.time), gain: noise.gain)
        }
    }

    private func score(on reel: inout Reel, kit: SoundKit) {
        guard let music else { return }
        if scoresPictures {
            let cued = scenes.filter { $0.work.cue != nil }
            if cued.count < scenes.count || scenes.isEmpty { reel.place(gated(kit.score(music, seconds: pictures), against: cued), on: .music, at: 0) }
            for scene in cued {
                guard let cue = scene.work.cue, !cue.isOff else { continue }
                let from = scene.work.filmTime(of: cue.start), to = scene.work.filmTime(of: cue.end)
                guard to - from > 0.2 else { continue }
                var piece = kit.score(cue.piece ?? music, seconds: to - from)
                if piece.duration > to - from { piece = piece.part(0 ... to - from) }
                piece.fade(in: min(cue.fadeIn, (to - from) / 2), out: min(cue.fadeOut, (to - from) / 2))
                reel.place(piece, on: .music, at: scene.start + from, gain: cue.gain)
            }
        }
        // The credits get the theme back, a little brighter.
        let left = duration - pictures
        if left > 4 {
            var end = music
            end.tension *= 0.3
            end.density = min(1, end.density + 0.25)
            reel.place(kit.score(end, seconds: left), on: .music, at: pictures, gain: 7)
        }
    }

    /// The music of the film is silent where a scene has music of its own, or none.
    private func gated(_ audio: Audio, against scenes: [Scene]) -> Audio {
        guard !scenes.isEmpty else { return audio }
        var out = audio
        let ramp = FilmProject.gapLength
        for scene in scenes {
            let from = scene.start - ramp, to = scene.start + scene.work.length + ramp
            for i in max(0, Int((from - ramp) * Audio.rate)) ..< max(0, min(out.count, Int((to + ramp) * Audio.rate))) {
                let t = Double(i) / Audio.rate
                let open = t < from ? (from - t) / ramp : t > to ? (t - to) / ramp : 0
                let g = Float(min(max(open, 0), 1))
                out.left[i] *= g
                out.right[i] *= g
            }
        }
        return out
    }
}

/// What a mix is like, in words that somebody understands who has never seen a meter.
public struct MixAdvice: Hashable, Sendable, Identifiable {
    public var id: String
    public var isGood: Bool
    public var text: String

    public static func of(_ report: Reel.Report, isSilent: Bool = false) -> [MixAdvice] {
        // A silent film has a piano in the room, and nothing that anybody could cover.
        if isSilent { return [report.music > -80 ? .init(id: "music", isGood: true, text: "The music carries the film.") : .init(id: "music", isGood: false, text: "A silent film was never shown in silence. Give it music.")] }
        var out: [MixAdvice] = []
        if let over = report.voiceOverMusic {
            out.append(over < 8 ? .init(id: "music", isGood: false, text: "The music covers the words. Turn it down, or let it step back further.")
                : over > 26 ? .init(id: "music", isGood: true, text: "The words are clear. The music is so soft that hardly anybody will notice it.") : .init(id: "music", isGood: true, text: "The words stand clear of the music."))
        } else if report.voices <= -80 {
            out.append(.init(id: "voices", isGood: false, text: "Nobody can be heard. Switch the voices on again."))
        }
        if report.voices > -80, report.room > -80 {
            let over = report.voices - report.room
            out.append(over < 9 ? .init(id: "room", isGood: false, text: "The room is nearly as loud as the people in it.") : .init(id: "room", isGood: true, text: "The room is there, and nobody listens to it."))
        } else if report.room <= -80 {
            out.append(.init(id: "room", isGood: false, text: "There is no room under the voices. That sounds like a hole, and not like silence."))
        }
        return out
    }
}
