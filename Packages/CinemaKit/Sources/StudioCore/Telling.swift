import FilmScience
import Foundation
import StageModel
import simd

/// Something the filmmakers forbid themselves before the first day. What is left has to work harder.
public enum Rule: String, Codable, CaseIterable, Identifiable, Sendable {
    case oneLens, still, apart, threeCuts, noMusic

    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .oneLens: "One lens"
        case .still: "A still camera"
        case .apart: "Never both in one picture"
        case .noMusic: "No music"
        case .threeCuts: "Three cuts a scene"
        }
    }

    public var note: String {
        switch self {
        case .oneLens: "Every shot on the same 40. To see more, walk back."
        case .still: "The camera stays where you put it. People come and go, and it does not follow them."
        case .apart: "Whoever speaks and whoever listens never share a picture. The space between them is up to us."
        case .noMusic: "Nothing tells us what to feel until the credits roll."
        case .threeCuts: "Four shots a scene at most. Each has to earn its place."
        }
    }

    /// The only lens on the truck.
    public var lens: Double? { self == .oneLens ? 40 : nil }
    /// Whether the crew has to stand its cameras in another way than usual.
    var changesPictures: Bool { self == .oneLens || self == .still || self == .apart }
    /// The most cuts a scene may have.
    public var cuts: Int? { self == .threeCuts ? 3 : nil }
}

/// Whose scene it is.
public extension SceneWork {
    /// Stands for watching from outside, on nobody's side.
    static let nobody = "nobody"

    /// The part whose side we are on, or nil when the scene belongs to nobody.
    var eyes: String? {
        let part = viewpoint ?? script.eyes
        return part == Self.nobody ? nil : part
    }
}

public extension FilmProject {
    /// The rule of the film. Every scene carries it, so whoever works on a scene knows it.
    var rule: Rule? { scenes.first?.rule }

    /// Takes on a rule, or gives it up. The company shoots and cuts its own part of the work again.
    mutating func obey(_ rule: Rule?) {
        guard rule != self.rule else { return }
        let hasNewPictures = rule?.changesPictures == true || self.rule?.changesPictures == true
        for i in scenes.indices {
            scenes[i].rule = rule
            if hasNewPictures { scenes[i].shots.removeAll { !$0.isPlayers } }
            if !isPlayers(.editing) { scenes[i].cuts = [] }
        }
        premiere = nil
    }

    /// Decides whose scene it is. Only the cutting depends on it, so the shots stay.
    mutating func tell(_ scene: Int, through part: String) {
        guard scenes.indices.contains(scene), scenes[scene].viewpoint ?? scenes[scene].script.eyes != part else { return }
        scenes[scene].viewpoint = part
        if !isPlayers(.editing) { scenes[scene].cuts = [] }
        premiere = nil
    }

    /// Whether the finished film did what it promised. `people` returns where everybody is in a scene at a time.
    func keeps(_ rule: Rule, people: (Int, Double) -> People = { _, _ in [:] }) -> Bool {
        switch rule {
        case .still:
            return scenes.allSatisfy { work in
                work.visibleClips.allSatisfy { clip in
                    guard let take = work.shot(clip.shot)?.take else { return true }
                    let first = take.camera(at: clip.stage.lowerBound)
                    return stride(from: clip.stage.lowerBound, through: clip.stage.upperBound, by: 0.25).allSatisfy { first.isWhere(take.camera(at: $0)) }
                }
            }
        case .apart:
            var seen = 0, both = 0
            for (i, work) in scenes.enumerated() where work.state.players.count > 1 {
                for t in stride(from: work.range.lowerBound + 0.1, to: work.range.upperBound, by: 0.25) where !work.isOut(t) {
                    guard let cut = work.cut(at: t), let camera = work.shot(cut.shot)?.take.camera(at: t) else { continue }
                    seen += 1
                    if people(i, t).values.count(where: { AutoCrew.shows(camera, $0) }) > 1 { both += 1 }
                }
            }
            // An elbow for a moment is no broken promise.
            return Double(both) <= Double(seen) * 0.03
        case .oneLens:
            let lenses = scenes.flatMap { work in work.cuts.compactMap { cut in work.shot(cut.shot)?.take.camera(at: cut.time).focalLength } }
            return (lenses.max() ?? 0) - (lenses.min() ?? 0) < 0.5
        case .noMusic: return true
        case .threeCuts: return scenes.allSatisfy { $0.visibleClips.count <= 4 }
        }
    }
}

extension CameraState {
    /// Whether another picture is taken from the same place, in the same direction and with the same lens. Focus may wander.
    func isWhere(_ other: CameraState) -> Bool {
        simd_distance(position, other.position) < 0.02 && acos(min(1, simd_dot(forward, other.forward))) < 0.009 && abs(focalLength - other.focalLength) < 0.5
    }
}

public extension AutoCrew {
    /// Takes cuts out until a scene has no more than it may have. The shortest shot is the one we miss least, and the
    /// opening always stays.
    static func trimmed(_ cuts: [Cut], to most: Int, until end: Double) -> [Cut] {
        var kept = cuts
        while kept.count > most + 1 {
            let lengths = kept.indices.map { ($0 + 1 < kept.count ? kept[$0 + 1].time : end) - kept[$0].time }
            guard let weakest = kept.indices.dropFirst().min(by: { lengths[$0] < lengths[$1] }) else { break }
            kept.remove(at: weakest)
            // The shots on both sides may now be the same one.
            kept = kept.enumerated().filter { $0.offset == 0 || kept[$0.offset - 1].shot != $0.element.shot }.map(\.element)
        }
        return kept
    }
}

public extension FilmReport {
    /// What became of the rule.
    struct Promise: Codable, Hashable, Sendable {
        public var name: String
        public var isKept: Bool
        public var note: String
    }
}

public extension Critics {
    /// How a scene is told, 0 to 1: whose side we are on, when we come close, what is done with silence, and how it ends.
    static func judgeTelling(_ work: SceneWork) -> (score: Double, note: String) {
        guard let play = work.performance, !work.cuts.isEmpty else { return (0, "Nobody has told it yet.") }
        let end = work.range.upperBound, clips = work.visibleClips
        func angle(_ i: Int) -> AutoCrew.Angle? { work.shot(clips[i].shot)?.angle }
        var faces: [String: Double] = [:]
        for i in clips.indices { if let part = angle(i)?.favours { faces[part, default: 0] += clips[i].length } }
        let total = faces.values.reduce(0, +)

        var marks: [(score: Double, weight: Double, good: String, poor: String)] = []
        if work.state.players.count > 1 {
            let share = total > 0 ? (faces[work.eyes ?? "a"] ?? 0) / total : 0
            // Even on somebody's side we want to see what they see.
            let held = total == 0 ? 0.35 : Composition.falloff(share, inside: work.eyes == nil ? 0.36 ... 0.64 : 0.5 ... 0.84, softness: 0.4)
            marks.append((held, 0.4, work.eyes == nil ? "It takes nobody’s side, and lets us choose." : "We know whose story this is, and we never leave them.", total == 0 ? "It never comes near enough to be on anybody’s side." : work.eyes == nil ? "It says it takes no side, and then it does." : "It forgets whose story this is."))
        }
        let firstClose = clips.indices.first { angle($0) == .closeA || angle($0) == .closeB }
        let earned = firstClose.map { Composition.falloff(clips[$0].start / work.length, inside: 0.3 ... 1, softness: 0.35) } ?? 0.5
        marks.append((earned, 0.2, "It waits before it comes close, and then it means it.", firstClose == nil ? "It never dares a close-up." : "It spends its close-ups before we know these people."))
        // A cut may end a silence, but not break it.
        let silences = play.silences.filter { $0.upperBound < play.duration && work.range.contains($0.lowerBound) }
        let kept = silences.count { gap in !clips.dropFirst().contains { $0.stage.lowerBound > gap.lowerBound + 0.1 && $0.stage.lowerBound < gap.upperBound - 0.45 } }
        if !silences.isEmpty { marks.append((Double(kept) / Double(silences.count), 0.2, "It is not afraid of silence.", "It cuts into its silences, as if they were mistakes.")) }
        if let last = play.lines.last?.line {
            let rest = end - (last.time + last.duration)
            marks.append((Composition.falloff(rest, inside: 0.45 ... 4, softness: rest < 0.45 ? 0.8 : 4), 0.2, "The last word is given time to land.", rest < 0.45 ? "It leaves the room before the last word has landed." : "It ends, and then it goes on."))
        }
        let score = marks.reduce(0) { $0 + $1.score * $1.weight } / marks.reduce(0) { $0 + $1.weight }
        guard let worst = marks.min(by: { $0.score < $1.score }) else { return (score, "") }
        // Of the things that went well, every scene is praised for another one.
        let good = marks.filter { $0.score > 0.85 }.map(\.good)
        return (score, worst.score < 0.6 || good.isEmpty ? worst.poor : good[play.lines.count % good.count])
    }

    /// What the actors were given to do, 0 to 1: whether anybody changes, whether they pull against each other, and
    /// whether the scene ends somewhere else than where it began.
    static func judgeActing(_ work: SceneWork) -> (score: Double, note: String) {
        let lines = work.script.spoken(in: work.reading ?? Reading())
        guard lines.count > 1 else { return (0.3, "Nobody says anything, and nobody seems to mind.") }
        var pairs = 0.0, fresh = 0.0, pulls: [Double] = []
        for (i, line) in lines.enumerated() {
            if let last = lines[..<i].last(where: { $0.part == line.part }) { pairs += 1; if last.verb != line.verb { fresh += 1 } }
            if i > 0, lines[i - 1].part != line.part { pulls.append(abs(lines[i - 1].verb.push - line.verb.push)) }
        }
        let leads = lines.map { $0.part == "a" ? $0.verb.push : -$0.verb.push }, half = (leads.count + 1) / 2
        func mean(_ v: some Collection<Double>) -> Double { v.isEmpty ? 0 : v.reduce(0, +) / Double(v.count) }
        // Where everybody does the same thing from first to last there is nothing to win, however few the words are.
        let isOneNote = Set(lines.map(\.verb)).count == 1
        let marks: [(score: Double, good: String, poor: String)] = [
            (isOneNote ? 0 : pairs == 0 ? 0.6 : fresh / pairs, "Nobody plays the same thing twice.", "They play one note, and hold it."),
            (pulls.isEmpty ? 0.7 : min(1, mean(pulls) / 0.55), "They really do want something from each other.", "They agree about everything, which is no use to us."),
            (isOneNote ? 0 : min(1, abs(mean(leads[..<half]) - mean(leads[half...])) / 0.35), "By the end, somebody else has the upper hand.", "It ends exactly where it began."),
        ]
        let score = mean(marks.map(\.score)), worst = marks.min { $0.score < $1.score }!, best = marks.max { $0.score < $1.score }!
        return (score, worst.score < 0.6 ? worst.poor : best.good)
    }

    /// What the press says about a promise.
    static func judge(_ rule: Rule, in film: FilmProject, people: (Int, Double) -> People = { _, _ in [:] }) -> FilmReport.Promise {
        let isKept = film.keeps(rule, people: people)
        let note = switch rule {
        case .oneLens: isKept ? "One lens from first to last. After a while it feels like one pair of eyes." : "It promised one lens, and could not resist the others."
        case .still: isKept ? "The camera does not move once. Everybody has to come to it, and we begin to look." : "It wanted to stand still, and could not."
        case .apart: isKept ? "They are never in one picture. One could cut the silence between them with a knife." : "They were not to share a picture, and there they are, side by side."
        case .noMusic: isKept ? "No music tells us what to feel. We have to find out for ourselves." : "There is music in it after all."
        case .threeCuts: isKept ? "So few cuts that every one of them is news." : "It promised few cuts, and lost its nerve."
        }
        return .init(name: rule.name, isKept: isKept, note: note)
    }
}
