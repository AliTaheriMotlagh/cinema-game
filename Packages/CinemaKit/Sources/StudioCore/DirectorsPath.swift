import Foundation

/// A stretch of the director's road. Its lessons may belong to other jobs too: a director has to have done them once.
public struct Chapter: Identifiable, Hashable, Sendable {
    public var id: String { title }
    public var title: String
    /// What this stretch is about, in a sentence.
    public var line: String
    /// Lesson ids, in order.
    public var lessons: [String]
}

public extension Chapter {
    /// From the first idea to the night when the film stops being yours.
    static let directing: [Chapter] = [
        Chapter(title: "The idea", line: "It starts before there is a camera. Find out what you have, and what would kill it.", lessons: ["id.sort", "id.second", "id.keep", "id.pitch"]),
        Chapter(title: "A film without a camera", line: "Pictures that exist already will say something else as soon as you put them side by side.", lessons: ["ar.photos", "ar.caption", "ed.join"]),
        Chapter(title: "The shape", line: "The same events in another order are another film.", lessons: ["wr.beats", "wr.shape", "wr.choice", "ed.leave"]),
        Chapter(title: "The promise", line: "Tone is decided in the first minute, and kept in the last.", lessons: ["di.genre", "di.day.tone"]),
        Chapter(title: "Whose eyes", line: "Decide who sees, and what they do not get to see.", lessons: ["di.eyes", "di.rhyme", "di.unseen", "wr.secret", "di.day.withheld"]),
        Chapter(title: "The page", line: "The best line in the scene is often the one that you take out.", lessons: ["wr.subtext", "wr.last", "wr.rule"]),
        Chapter(title: "The money", line: "Know what the film cannot lose before somebody asks you.", lessons: ["pr.lose", "ad.day"]),
        Chapter(title: "The actors", line: "Do not ask for a feeling. Give them something to do to each other.", lessons: ["ca.against", "di.verb", "ac.small", "di.block", "di.day.turn"]),
        Chapter(title: "The picture", line: "Lens, light and the place where you stand are all opinions.", lessons: ["dp.perspective", "op.closeup", "op.moment", "op.why"]),
        Chapter(title: "The plan", line: "Break the scene into shots, and know which one you could do without.", lessons: ["di.brief", "di.coverage", "di.plan", "op.line"]),
        Chapter(title: "The day", line: "Now it rains, and the lamp has died.", lessons: ["di.lamp", "lo.better", "di.day.subtext", "di.day.sun"]),
        Chapter(title: "The cut, and letting go", line: "Silence, colour and sound finish the sentence. Then other people get to read it.", lessons: ["ed.cut", "ed.hold", "cm.against", "cl.eyes", "ed.notes", "mk.let"]),
    ]

    static func path(of role: String) -> [Chapter]? { role == "director" ? directing : nil }
}

public extension Lesson {
    /// The lesson that follows this one for somebody who is learning a job, or nil at the end of the road.
    func next(for role: String) -> Lesson? {
        let road = Lesson.lessons(for: role)
        return road.firstIndex { $0.id == id }.flatMap { road.indices.contains($0 + 1) ? road[$0 + 1] : nil }
    }
}
