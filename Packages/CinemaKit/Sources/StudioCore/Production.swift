import FilmScience
import Foundation
import SoundLab
import StageModel

/// What changing one job does to the work of the others.
public extension SceneWork {
    /// The actors will play it differently, so nothing shot before can be used.
    mutating func restage() {
        performance = nil
        shots = []
        cuts = []
        start = 0.4
        end = nil
        // Everything that was placed by the clock of the old performance is out of place in the new one.
        outs = nil
        cue = nil
        sound?.effects = []
    }

    /// Nobody has lit it yet. A day exterior may have no lamps at all, so shots in the can also count as lit.
    var needsLight: Bool { !isLitByPlayer && state.lights.isEmpty && shots.isEmpty }

    var hasPlayersShots: Bool { shots.contains(where: \.isPlayers) }

    /// Every camera on the scene works to one stop. Changing it changes the shots that are already in the can,
    /// because a shot here is a set of decisions and not yet a picture.
    mutating func expose(_ exposure: ExposureSettings, whiteBalance: Double) {
        state.camera.exposure = exposure
        state.camera.whiteBalance = whiteBalance
        for i in shots.indices {
            shots[i].take.base.exposure = exposure
            shots[i].take.base.whiteBalance = whiteBalance
            shots[i].faceStops = nil
            shots[i].contrast = nil
        }
    }

    /// Files a take the player operated. A new take of an angle replaces the player's last one.
    /// Returns the shot's id.
    @discardableResult
    mutating func add(_ take: CameraTake, angle: AutoCrew.Angle?, name: String? = nil) -> String {
        let old = shots.first { $0.isPlayers && $0.angle == angle && angle != nil }
        let id = old?.id ?? UUID().uuidString
        let shot = Shot(id: id, name: name ?? angle?.name ?? "Your own angle", angle: angle, take: take, isPlayers: true)
        if let i = shots.firstIndex(where: { $0.id == id }) { shots[i] = shot } else { shots.append(shot) }
        return id
    }

    /// Chooses which part of the performance the film keeps. The shot on screen at the new start opens the scene.
    mutating func trim(from: Double, to: Double) {
        let last = performance?.duration ?? 1, low = min(max(from, 0), last - 0.5), high = min(max(to, low + 0.5), last)
        start = low
        end = high
        guard let opening = cuts.last(where: { $0.time <= low + 1e-6 }) ?? cuts.first else { return }
        cuts = [Cut(time: low, shot: opening.shot)] + cuts.filter { $0.time > low + 0.2 && $0.time < high - 0.2 && $0 != opening }
        // A hole at the very beginning or end is no hole any more.
        outs = outs?.filter { $0.upperBound > low + 1e-4 && $0.lowerBound < high - 1e-4 }
        if outs?.isEmpty == true { outs = nil }
    }

    /// Starts a live cut: everything after this moment is thrown away and chosen again as the scene plays.
    mutating func clearCuts(after time: Double) {
        cuts.removeAll { $0.time > time + 1e-6 }
    }
}

public extension FilmProject {
    /// Who does a job: the player once they have been there, and the crew until then.
    func isPlayers(_ job: Job) -> Bool { done.contains(job) }

    /// The next job a player would naturally take.
    var nextJob: Job? { Job.allCases.first { !done.contains($0) } }

    /// Gives an actor a note for one line. They play the scene again, so every shot of it is made again.
    mutating func direct(_ scene: Int, _ beat: Int, _ note: Reading.Note) {
        guard scenes.indices.contains(scene) else { return }
        var reading = scenes[scene].reading ?? Reading()
        guard reading[beat] != note else { return }
        reading[beat] = note
        scenes[scene].reading = reading.isEmpty ? nil : reading
        if !scenes[scene].isLitByPlayer { scenes[scene].state.lights = [] }
        scenes[scene].restage()
        premiere = nil
    }

    mutating func finish(_ job: Job) {
        done.insert(job)
        premiere = nil
    }

    /// Hands a job back. The crew starts it again from the script.
    mutating func leaveToCrew(_ job: Job) {
        done.remove(job)
        premiere = nil
        switch job {
        case .casting:
            guard !isOwn else { break }
            for (part, member) in ScriptScene.defaultCast[script.scenes[0].id] ?? [:] { recast(part, as: member) }
        case .design:
            for part in cast.keys { dress(part, in: .one) }
            wardrobe = [:]
            for i in scenes.indices {
                scenes[i].state.paint = [:]
                scenes[i].state.struck = scenes[i].script.struck
            }
        case .direction:
            for i in scenes.indices {
                scenes[i].intensity = 1
                scenes[i].viewpoint = nil
                scenes[i].reading = nil
                scenes[i].restage()
            }
        case .lighting:
            // The crew sets the camera again when it has read its meter.
            for i in scenes.indices {
                scenes[i].isLitByPlayer = false
                scenes[i].state.lights = []
                scenes[i].state.practicals = scenes[i].script.practicals
                scenes[i].state.atmosphere = scenes[i].script.atmosphere()
                let stock = AutoCrew.stock(for: scenes[i].script)
                scenes[i].expose(stock.exposure, whiteBalance: stock.whiteBalance)
                scenes[i].loadCamera()
            }
        case .camera:
            for i in scenes.indices { for shot in scenes[i].shots where shot.isPlayers { scenes[i].removeShot(shot.id) } }
        case .editing:
            for i in scenes.indices {
                scenes[i].cuts = []
                scenes[i].start = 0.4
                scenes[i].end = nil
                scenes[i].outs = nil
            }
        case .sound:
            mix = MixSettings()
            for i in scenes.indices { scenes[i].sound = nil }
        case .music:
            music = script.music
            for i in scenes.indices { scenes[i].cue = nil }
        case .colour: grade = Grade(look: script.look, lookStrength: 0.85)
        case .release: campaign = .festival
        }
    }

    /// What an editor lays under the pictures until the composer arrives.
    static func temporaryMusic(for story: String) -> ScoreSettings {
        switch story {
        // The scenes of real films. Nobody has the music of the film here, so each of them gets what its scene feels like.
        case "subject": ScoreSettings(tempo: 96, minor: 0.3, tension: 0.05, density: 0.4, seed: 103)
        case "secret": ScoreSettings(tempo: 84, minor: 0.4, tension: 0.15, density: 0.35, seed: 167)
        case "screen": ScoreSettings(tempo: 100, minor: 0.25, tension: 0.2, density: 0.4, seed: 173)
        case "cure": ScoreSettings(tempo: 120, minor: 0.05, tension: 0, density: 0.5, seed: 179)
        case "suitor": ScoreSettings(tempo: 108, minor: 0.35, tension: 0.2, density: 0.45, seed: 107)
        case "lesson": ScoreSettings(tempo: 112, minor: 0.1, tension: 0, density: 0.45, seed: 109)
        case "enlist": ScoreSettings(tempo: 116, minor: 0.1, tension: 0.05, density: 0.5, seed: 113)
        case "uniform": ScoreSettings(tempo: 66, minor: 0.45, tension: 0.05, density: 0.35, seed: 127)
        case "author": ScoreSettings(tempo: 88, minor: 0.3, tension: 0.15, density: 0.35, seed: 131)
        case "park": ScoreSettings(tempo: 58, minor: 0.6, tension: 0.05, density: 0.35, seed: 137)
        case "mask": ScoreSettings(tempo: 72, minor: 0.95, tension: 0.6, density: 0.35, seed: 181)
        case "oath": ScoreSettings(tempo: 54, minor: 0.85, tension: 0.25, density: 0.3, seed: 191)
        case "murder": ScoreSettings(tempo: 64, minor: 0.95, tension: 0.5, density: 0.2, seed: 139)
        case "ring": ScoreSettings(tempo: 124, minor: 0.1, tension: 0.05, density: 0.5, seed: 149)
        case "thousand": ScoreSettings(tempo: 104, minor: 0.15, tension: 0.15, density: 0.4, seed: 151)
        case "rooftop": ScoreSettings(tempo: 60, minor: 0.85, tension: 0.4, density: 0.3, seed: 157)
        case "arrival": ScoreSettings(tempo: 50, minor: 0.95, tension: 0.5, density: 0.18, seed: 197)
        case "alive": ScoreSettings(tempo: 56, minor: 0.9, tension: 0.6, density: 0.2, seed: 211)
        case "star": ScoreSettings(tempo: 66, minor: 0.25, tension: 0.15, density: 0.5, seed: 223)
        case "flower": ScoreSettings(tempo: 62, minor: 0.35, tension: 0.05, density: 0.4, seed: 199)
        case "cemetery": ScoreSettings(tempo: 54, minor: 0.95, tension: 0.65, density: 0.15, seed: 163)
        // Scripts that are offered to nobody any more.
        case "inventory": ScoreSettings(tempo: 62, minor: 0.3, tension: 0.05, density: 0.35, seed: 4)
        case "salt": ScoreSettings(tempo: 74, minor: 0.9, tension: 0.6, density: 0.2, seed: 9)
        case "notes": ScoreSettings(tempo: 104, minor: 0.05, tension: 0, density: 0.45, seed: 12)
        case "chair": ScoreSettings(tempo: 56, minor: 0.7, tension: 0.35, density: 0.2, seed: 21)
        case "nine": ScoreSettings(tempo: 72, minor: 0.25, tension: 0, density: 0.4, seed: 31)
        case "ten": ScoreSettings(tempo: 92, minor: 0.85, tension: 0.6, density: 0.25, seed: 37)
        case "visit": ScoreSettings(tempo: 50, minor: 0.5, tension: 0.1, density: 0.25, seed: 41)
        case "longest": ScoreSettings(tempo: 58, minor: 0.6, tension: 0.1, density: 0.3, seed: 43)
        case "parents": ScoreSettings(tempo: 108, minor: 0.35, tension: 0.2, density: 0.45, seed: 47)
        case "eleven": ScoreSettings(tempo: 80, minor: 0.95, tension: 0.75, density: 0.25, seed: 53)
        case "sides": ScoreSettings(tempo: 96, minor: 0.2, tension: 0.05, density: 0.4, seed: 59)
        case "key": ScoreSettings(tempo: 76, minor: 0.35, tension: 0.15, density: 0.3, seed: 61)
        case "lamp": ScoreSettings(tempo: 54, minor: 0.6, tension: 0.1, density: 0.25, seed: 67)
        case "other": ScoreSettings(tempo: 60, minor: 0.45, tension: 0.15, density: 0.25, seed: 71)
        case "calls": ScoreSettings(tempo: 48, minor: 0.55, tension: 0.05, density: 0.15, seed: 73)
        case "sugar": ScoreSettings(tempo: 112, minor: 0.15, tension: 0.15, density: 0.45, seed: 79)
        case "drip": ScoreSettings(tempo: 100, minor: 0.25, tension: 0.1, density: 0.35, seed: 83)
        case "linen": ScoreSettings(tempo: 58, minor: 0.9, tension: 0.45, density: 0.25, seed: 89)
        case "first": ScoreSettings(tempo: 66, minor: 0.5, tension: 0.05, density: 0.35, seed: 97)
        case "window": ScoreSettings(tempo: 70, minor: 0.95, tension: 0.8, density: 0.15, seed: 101)
        default: ScoreSettings(tempo: 64, minor: 0.9, tension: 0.4, density: 0.3, seed: 2)
        }
    }

    /// The frame for the poster: chosen by the player, or the middle of the closest shot.
    var posterMoment: Double {
        if let posterTime { return min(max(posterTime, Self.titleLength), Self.titleLength + max(picturesLength - Self.gapLength, 0)) }
        for (i, scene) in scenes.enumerated() {
            for (k, cut) in scene.cuts.enumerated() where scene.shot(cut.shot)?.angle == .closeA {
                let end = k + 1 < scene.cuts.count ? scene.cuts[k + 1].time : scene.range.upperBound
                return start(ofScene: i) + (cut.time + end) / 2 - scene.range.lowerBound
            }
        }
        return Self.titleLength + (scenes.first?.length ?? 2) / 2
    }
}

public extension Critics {
    /// What the press will look for in the light of a scene, so a gaffer can work towards it.
    static func lightGoals(_ mood: AutoCrew.Mood, parts: [String: String]) -> [Goal] {
        let isDark = mood == .night || mood == .tense
        return parts.sorted { $0.key < $1.key }.flatMap { part, name in
            [
                Goal("\(name): exposure", .faceStops(part), isDark ? -2 ... 0.6 : -0.9 ... 0.9),
                Goal("\(name): shadow side", .contrast(part), isDark ? 3 ... 40 : 1.3 ... 6),
            ]
        }
    }
}
