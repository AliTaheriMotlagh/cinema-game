import FilmScience
import Foundation
import simd
import SoundLab
import StageModel
import Wording

/// What the press made of a film, from things that were measured and nothing else.
public struct FilmReport: Codable, Hashable, Sendable {
    public struct Craft: Codable, Hashable, Identifiable, Sendable {
        public var id: String { name }
        public var name: String
        /// 0 to 100.
        public var score: Int
        public var note: String
    }

    public struct Review: Codable, Hashable, Sendable {
        public var paper: String
        public var quote: Phrase
        public var stars: Int
    }

    public var crafts: [Craft]
    public var reviews: [Review]
    public var awards: [Phrase]
    public var audience: Int
    public var tickets: Int
    public var promise: Promise?

    public var score: Int { crafts.isEmpty ? 0 : crafts.map(\.score).reduce(0, +) / crafts.count }
    /// 1 to 5.
    public var stars: Int { max(1, min(5, Int((Double(score) / 20).rounded()))) }
}

public enum Critics {
    /// How well someone suits a part, 0 to 1, from the needs of the part.
    public static func fit(_ member: CastMember, story: String, part: String) -> Double {
        // Whoever wrote the part has already said whose face it is.
        if story == "own" { return 0.85 }
        let (age, warmth, menace, stillness) = needs[story]?[part] ?? practice(story, part)
        let years = Double(max(member.playingAge.lowerBound - age, age - member.playingAge.upperBound, 0))
        let distances: [Double] = [abs(member.warmth - warmth), abs(member.menace - menace), abs(member.stillness - stillness)]
        let temper = distances.reduce(0, +) / 3, byAge: Double = max(0, 1 - years / 25), byTemper: Double = max(0, 1 - temper * 2.2)
        return byAge * 0.5 + byTemper * 0.5
    }

    /// What a part needs: how old they are, how warm, how dangerous and how still.
    typealias Need = (age: Int, warmth: Double, menace: Double, stillness: Double)

    /// The parts of the practice scenes, and of the scripts that the game used to offer.
    private static func practice(_ story: String, _ part: String) -> Need {
        switch (story, part) {
        case ("reel", "a"): (60, 0.45, 0.6, 0.9)
        case ("reel", _): (34, 0.35, 0.7, 0.7)
        case ("inventory", "a"): (35, 0.5, 0.45, 0.9)
        case ("inventory", _): (28, 0.75, 0.2, 0.35)
        case ("salt", "a"): (30, 0.6, 0.35, 0.55)
        case ("notes", "a"): (26, 0.7, 0.3, 0.2)
        case ("notes", _): (42, 0.7, 0.5, 0.55)
        case ("chair", "a"): (33, 0.5, 0.45, 0.9)
        case ("chair", _): (64, 0.5, 0.65, 0.9)
        case ("nine", "a"): (28, 0.85, 0.2, 0.4)
        case ("nine", _): (33, 0.8, 0.25, 0.55)
        case ("ten", "a"): (34, 0.35, 0.65, 0.75)
        case ("ten", _): (38, 0.35, 0.85, 0.75)
        case ("visit", "a"): (64, 0.6, 0.4, 0.9)
        case ("visit", _): (33, 0.55, 0.35, 0.9)
        case ("longest", "a"): (62, 0.6, 0.4, 0.9)
        case ("longest", _): (30, 0.8, 0.25, 0.5)
        case ("parents", "a"): (28, 0.7, 0.2, 0.25)
        case ("parents", _): (34, 0.4, 0.75, 0.75)
        case ("eleven", "a"): (28, 0.6, 0.35, 0.25)
        case ("eleven", _): (34, 0.4, 0.75, 0.9)
        case ("sides", "a"): (46, 0.75, 0.45, 0.5)
        case ("sides", _): (58, 0.5, 0.65, 0.85)
        case ("key", "a"): (25, 0.7, 0.3, 0.3)
        case ("key", _): (66, 0.55, 0.6, 0.9)
        case ("lamp", "a"): (58, 0.55, 0.6, 0.85)
        case ("lamp", _): (34, 0.45, 0.55, 0.9)
        case ("other", "a"): (40, 0.75, 0.45, 0.6)
        case ("other", _): (36, 0.35, 0.75, 0.75)
        case ("calls", "a"): (66, 0.55, 0.6, 0.95)
        case ("calls", _): (32, 0.4, 0.65, 0.75)
        case ("sugar", "a"): (27, 0.8, 0.2, 0.5)
        case ("sugar", _): (24, 0.7, 0.25, 0.25)
        case ("drip", "a"): (36, 0.4, 0.7, 0.75)
        case ("drip", _): (56, 0.5, 0.65, 0.85)
        case ("linen", "a"): (39, 0.45, 0.65, 0.95)
        case ("linen", _): (42, 0.4, 0.8, 0.8)
        case ("first", "a"): (27, 0.85, 0.15, 0.5)
        case ("first", _): (31, 0.8, 0.25, 0.45)
        case ("window", "a"): (27, 0.65, 0.3, 0.25)
        case ("window", _): (32, 0.45, 0.55, 0.9)
        default: (40, 0.7, 0.55, 0.55)
        }
    }

    struct CameraMarks { var framing = 0.0, focus = 0.0, steadiness = 0.0, count = 0.0 }

    /// Samples what the audience sees twice a second and marks framing and focus on whoever matters.
    static func watch(_ work: SceneWork, people: (Double) -> People) -> CameraMarks {
        var marks = CameraMarks()
        guard let play = work.performance else { return marks }
        for t in stride(from: work.range.lowerBound + 0.1, to: work.range.upperBound, by: 0.5) where !work.isOut(t) {
            guard let cut = work.cut(at: t), let shot = work.shot(cut.shot) else { continue }
            let camera = shot.take.camera(at: t), now = people(t)
            let speaker = play.speaker(around: t)
            // A listener in close-up is as good as a speaker: take whoever is best placed.
            let seen = now.compactMap { id, p -> (score: Double, soft: Double, isSpeaker: Bool)? in
                guard let f = p.framed(by: camera), f.isFramed else { return nil }
                let isTiny = f.shotSize == .extremeWide
                let score = Composition.headroom(f) * 0.45 + Composition.leadRoom(f) * 0.35 + (isTiny ? 0.2 : Composition.falloff(abs(f.eyes.y - 0.36), inside: 0 ... 0.09, softness: 0.3) * 0.2)
                return (score, camera.softness(at: f.distance), id == speaker)
            }
            // Where a film shows what somebody sees, nobody has to be in the picture.
            if seen.isEmpty, shot.angle == .insert, !shot.isPlayers { continue }
            marks.count += 1
            guard !seen.isEmpty else { continue }
            marks.framing += seen.map(\.score).max() ?? 0
            marks.focus += Composition.falloff(seen.map(\.soft).min() ?? 99, inside: 0 ... 1.3, softness: 6)
            marks.steadiness += 1
        }
        return marks
    }

    /// Rhythm, variety and geography of a scene's cuts, 0 to 1, and the worst thing about it.
    static func judgeEdit(_ work: SceneWork, people: (Double) -> People) -> (score: Double, note: String) {
        guard let play = work.performance, !work.cuts.isEmpty else { return (0, "Nothing was cut together.") }
        let cuts = work.visibleClips
        let count = Double(cuts.count), average = work.length / count
        let rhythm = Composition.falloff(average, inside: 2.2 ... 5.5, softness: cuts.count == 1 ? 14 : 5)
        let variety = min(1, Double(Set(cuts.map(\.shot)).count) / 3)
        // Line jumps and jump cuts.
        var faults = 0, note = ""
        for (one, two) in zip(cuts, cuts.dropFirst()) {
            guard let a = work.shot(one.shot), let b = work.shot(two.shot) else { continue }
            if one.shot == two.shot {
                faults += 1
                note = "A piece is missing in the middle of a shot, and everybody in it jumps. Show another angle there."
                continue
            }
            let time = two.stage.lowerBound
            let c1 = a.take.camera(at: time), c2 = b.take.camera(at: time), now = people(time)
            func flat(_ v: SIMD3<Float>) -> SIMD2<Double> { SIMD2(Double(v.x), Double(v.z)) }
            if let p = now["a"], let q = now["b"] {
                let s1 = Coverage.side(ofLineFrom: flat(p.eyes), to: flat(q.eyes), camera: flat(c1.position)), s2 = Coverage.side(ofLineFrom: flat(p.eyes), to: flat(q.eyes), camera: flat(c2.position))
                if s1 * s2 < 0 { faults += 1; note = "A cut crosses the line, and for a second nobody knows where anybody is." }
            }
            if let p = now[a.angle?.favours ?? "a"], let f1 = p.framed(by: c1), let f2 = p.framed(by: c2),
               Coverage.isJumpCut(angle: Coverage.angleBetween(flat(c1.position), flat(c2.position), subject: flat(p.eyes)), from: f1.shotSize, to: f2.shotSize) {
                faults += 1
                note = "Two shots are nearly the same, so the cut hiccups."
            }
        }
        // Cuts that land just before or on a line feel motivated.
        let starts = play.lines.map(\.line.time)
        let motivated = cuts.dropFirst().filter { c in starts.contains { (-0.9 ... 0.35).contains(c.stage.lowerBound - $0) } }.count
        let sense = cuts.count < 2 ? 0.4 : 0.55 + 0.45 * Double(motivated) / Double(cuts.count - 1)
        let clean = max(0, 1 - Double(faults) / count * 1.5)
        if note.isEmpty { note = average > 9 ? "It holds its shots so long that the room goes cold." : average < 1.6 ? "It cuts as if afraid of the actors." : variety < 0.6 ? "It needs more angles to breathe." : "The cuts land on thoughts, not on words." }
        return (rhythm * 0.25 + variety * 0.2 + sense * 0.25 + clean * 0.3, note)
    }

    /// Writes the reviews. `people` returns where everybody is in a scene at a time.
    public static func judge(_ film: FilmProject, sound: Reel.Report?, people: (Int, Double) -> People) -> FilmReport {
        var camera = CameraMarks(), cutScore = 0.0, cutNote = ""
        let told = film.scenes.map(judgeTelling), telling = told.map(\.score).reduce(0, +) / Double(max(told.count, 1))
        let toldNote = (telling >= 0.7 ? told.max { $0.score < $1.score } : told.min { $0.score < $1.score })?.note ?? ""
        var light: [Double] = [], contrasts: [Double] = []
        for (i, work) in film.scenes.enumerated() {
            let m = watch(work, people: { people(i, $0) })
            camera.framing += m.framing
            camera.focus += m.focus
            camera.steadiness += m.steadiness
            camera.count += m.count
            let e = judgeEdit(work, people: { people(i, $0) })
            cutScore += e.score / Double(film.scenes.count)
            if cutNote.isEmpty || e.score < cutScore { cutNote = e.note }
            for id in Set(work.cuts.map(\.shot)) {
                guard let shot = work.shot(id) else { continue }
                let isDark = work.script.mood == .night || work.script.mood == .tense
                if let s = shot.faceStops { light.append(Composition.falloff(s, inside: isDark ? -2 ... 0.6 : -0.9 ... 0.9, softness: 2.5)) }
                if let c = shot.contrast { contrasts.append(isDark ? Composition.falloff(c, inside: 3 ... 40, softness: 3) : Composition.falloff(c, inside: 1.3 ... 6, softness: 8)) }
            }
        }
        func mean(_ v: [Double], _ none: Double) -> Double { v.isEmpty ? none : v.reduce(0, +) / Double(v.count) }
        let n = max(camera.count, 1), framing = camera.framing / n, focus = camera.focus / n
        let lighting = mean(light, 0.55) * 0.65 + mean(contrasts, 0.55) * 0.35
        let casting = mean(film.cast.map { fit(CastMember.named($1), story: film.story, part: $0) }, 0.5)
        let played = film.scenes.map(judgeActing), acting = mean(played.map(\.score), 0.5)
        let actingNote = (acting >= 0.7 ? played.max { $0.score < $1.score } : played.min { $0.score < $1.score })?.note ?? ""
        let direction = casting * 0.45 + acting * 0.4 + 0.15 * mean(film.scenes.map { Composition.falloff($0.intensity, inside: 0.8 ... 1.15, softness: 0.5) }, 1)

        var soundScore = 0.45, soundNote = "There is no soundtrack to speak of."
        if let s = sound {
            let balance = s.voiceOverMusic.map { Composition.falloff($0, inside: 8 ... 22, softness: 12) } ?? (s.voices > -80 ? 0.8 : 0.4)
            soundScore = film.isSilent ? (s.music > -80 ? 0.95 : 0.4) : 0.35 + 0.65 * balance
            soundNote = film.isSilent ? (s.music > -80 ? "The music carries the film." : "A silent film was never shown in silence. Give it music.") : (s.voiceOverMusic ?? 15) < 6 ? "The music sits on top of the words." : (s.voiceOverMusic ?? 15) > 24 ? "The music is so shy it may have left." : "Every word lands, and the room is alive under it."
        }
        let story = film.script
        let look = film.grade.lookStrength * (film.grade.look == story.look ? 1 : 0.85)
        let colour = Composition.falloff(look, inside: 0.55 ... 1, softness: 0.7) * Composition.falloff(film.grade.contrast, inside: 0.92 ... 1.28, softness: 0.5) * Composition.falloff(film.grade.saturation, inside: 0.6 ... 1.25, softness: 0.7)

        func craft(_ name: String, _ v: Double, _ good: String, _ poor: String) -> FilmReport.Craft {
            let s = Int((min(max(v, 0), 1) * 100).rounded())
            return .init(name: name, score: s, note: s >= 70 ? good : poor)
        }
        let crafts = [
            craft("Story", telling, toldNote, toldNote),
            craft("Direction", direction, acting >= 0.6 ? actingNote : "The cast belong in these rooms.", casting < acting ? "The casting fights the script." : actingNote),
            craft("Camera", framing * 0.6 + focus * 0.4, focus < 0.75 ? "Handsome frames, not always sharp." : "Every frame knows where to look.", focus < 0.6 ? "Eyes keep slipping out of focus." : "Heads drift to the edges and stay there."),
            craft("Light", lighting, "The light has an opinion.", mean(light, 1) < 0.5 ? "Faces are lost: too dark or burnt away." : "Evenly lit, and evenly dull."),
            craft("Editing", cutScore, cutNote, cutNote),
            craft("Sound", soundScore, soundNote, soundNote),
            craft("Colour", colour, "One mood from first frame to last.", "The colour never makes up its mind."),
        ]
        let sorted = crafts.sorted { $0.score > $1.score }, best = sorted[0], worst = sorted[sorted.count - 1]
        var report = FilmReport(crafts: crafts, reviews: [], awards: [], audience: 0, tickets: 0)
        let stars = report.stars
        report.reviews = [
            .init(paper: "The Evening Frame", quote: best.score >= 80 ? "\(best.note) “\(film.title)” is a film by someone who has learned to see." : "\(best.note) The rest is still looking for itself.", stars: min(5, stars + (best.score > 88 ? 1 : 0))),
            .init(paper: "Reel Monthly", quote: worst.score >= 70 ? "We looked for the weak department and could not find it. \(worst.note)" : "\(worst.note) Fix that, and there is a real film here.", stars: max(1, worst.score >= 70 ? stars : stars - 1)),
            .init(paper: "Row F", quote: cutScore > 0.72 ? "I forgot to look at my watch." : cutScore > 0.5 ? "Good scenes. I could feel the scissors." : "I looked at my watch. It had stopped too.", stars: max(1, min(5, Int((cutScore * 5).rounded())))),
        ]
        let prizes: [String: Phrase] = ["Story": "Best Storytelling", "Direction": "Best Direction", "Camera": "Best Cinematography", "Light": "The Golden Gel for Lighting", "Editing": "Best Editing", "Sound": "Best Sound", "Colour": "Best Colour"]
        report.awards = crafts.filter { $0.score >= 88 }.compactMap { prizes[$0.name] }
        if let rule = film.rule {
            let promise = judge(rule, in: film, people: people)
            report.promise = promise
            if promise.isKept, report.score >= 70 { report.awards.append("Prize for Courage: \(rule.name)") }
        }
        if report.score >= 85 { report.awards.insert("Best Short Film", at: 0) }
        let reach = switch film.campaign {
        case .festival: 0.5 + Double(report.score) / 100
        case .internet: 0.6 + colour * 0.8
        case .cinemas: 0.4 + min(soundScore, framing) * 1.2
        }
        // Nobody in the cinema knows what happened behind the camera. Everybody can feel it.
        let luck = film.decisions.reduce(0) { $0 + $1.effect.sum }
        if let talk = film.decisions.filter({ $0.later != nil }).max(by: { abs($0.effect.sum) < abs($1.effect.sum) }), let later = talk.later {
            report.reviews.append(.init(paper: "The Trade Paper", quote: Phrase(later), stars: min(max(stars + (talk.effect.sum > 0 ? 1 : -1), 1), 5)))
        }
        report.audience = min(max(Int(Double(report.score) * 0.7 + reach * 20) + min(max(luck / 8, -8), 8), 1), 99)
        report.tickets = Int(pow(Double(max(report.score, 10)) / 100, 2.2) * reach * 48000)
        return report
    }
}
