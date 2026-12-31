import StageModel

/// A cut of a real film as a question: the picture stands still, and somebody has to say what the audience saw next.
public struct CutQuestion: Hashable, Sendable, Identifiable {
    public var id: Double { time }
    /// Seconds into the scene as it was cut.
    public let time: Double
    /// The picture that is on the screen, by the id of its shot.
    public let now: String
    /// What one can choose from, by the ids of their shots. The picture on the screen is one of them: a film can also stay.
    public let options: [String]
    public let answer: String
    /// Why the film does it.
    public let why: String
}

/// Watching a scene with an editor's eyes. The answers are the cuts of the film itself.
public enum CutGame {
    /// Under which name the best round is kept.
    public static func record(_ scene: String) -> String { "cuts.\(scene)" }

    /// How many pictures one can choose from.
    static let most = 4

    /// The questions of a scene that the crew has shot and cut like the film.
    public static func questions(_ work: SceneWork) -> [CutQuestion] {
        guard let original = work.script.original, let play = work.performance else { return [] }
        func name(_ view: Int) -> String { "\(Original.mark)\(view)" }
        var out: [CutQuestion] = []
        for cut in original.cuts {
            guard let why = cut.why, let stage = original.time(of: cut.at, in: play), work.range.contains(stage) else { continue }
            let answer = name(cut.view), now = work.cuts.last { $0.time < stage - 0.01 }?.shot ?? work.cuts.first?.shot ?? answer
            guard now != answer, work.shot(answer) != nil, work.shot(now) != nil else { continue }
            // The others come in the order in which they lie on the shelf, so that nobody can read the answer from its place.
            let rest = original.views.indices.map(name).filter { $0 != answer && $0 != now }.prefix(most - 2)
            let chosen = Set([answer, now] + rest)
            out.append(CutQuestion(time: stage - work.range.lowerBound, now: now, options: original.views.indices.map(name).filter(chosen.contains), answer: answer, why: why))
        }
        return out.sorted { $0.time < $1.time }
    }

    /// The first answer counts.
    public static func score(_ answers: [String], _ questions: [CutQuestion]) -> Int {
        guard !questions.isEmpty else { return 0 }
        return Int((Double(zip(answers, questions).count { $0 == $1.answer }) / Double(questions.count) * 100).rounded())
    }
}
