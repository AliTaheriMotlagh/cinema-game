import Wording

/// Who is heard when somebody wants something from you, and in what mood. The voices are in SoundLab, by these names.
public struct Caller: Hashable, Sendable {
    public enum Way: Hashable, Sendable { case room, telephone, radio, shouting }

    public var voice: String
    public var feeling: String
    public var way: Way

    init(_ voice: String, _ feeling: String = "neutral", _ way: Way = .room) { (self.voice, self.feeling, self.way) = (voice, feeling, way) }

    /// The words somebody says: whatever stands in quotation marks.
    static func quotes(in text: String) -> [String] {
        var out: [String] = [], now = "", depth = 0
        for c in text {
            if c == "“" || c == "«" {
                depth += 1
                if depth == 1 { now = ""; continue }
            } else if c == "”" || c == "»" {
                depth = max(0, depth - 1)
                if depth == 0 { out.append(now); continue }
            }
            if depth > 0 { now.append(c) }
        }
        return out
    }

    /// One voice for each quotation, or one for all of them.
    package static let all: [String: [Caller]] = [
        // The film calls.
        "An agent on the phone": [.init("ines", "amused", .telephone)],
        "The prop master, out of breath": [.init("leo", "nervous")],
        "Your lead actor, at the door": [.init("theo", "suspicious")],
        "The gaffer, at the fuse box": [.init("viktor")],
        "The assistant, very pale": [.init("nora", "afraid")],
        "The producer, on the phone": [.init("anna", "neutral", .telephone)],
        "The sound designer, with headphones on": [.init("leo", "suspicious")],
        "The director of a festival, on the phone": [.init("helen", "warm", .telephone)],
        "The producer, with a tablet": [.init("anna")],
        // Camera.
        "The director, beside your monitor": [.init("frank", "determined")],
        "Your operator, very quietly": [.init("leo", "tired")],
        "The director, already in the chair": [.init("frank", "excited")],
        "Your stomach": [.init("frank", "warm")],
        "The actor, a hand on your tape measure": [.init("ines", "cold")],
        "The screen, one in the morning": [.init("anna", "tired", .telephone)],
        "The producer’s assistant, with a USB stick": [.init("nora", "warm")],
        "The first drops": [.init("frank", "calling", .shouting)],
        "The cinematographer, with his head on one side": [.init("julian", "warm")],
        "The production manager, with a car and no time": [.init("anna", "nervous")],
        // Cutting.
        "The director, beside you in the dark": [.init("frank", "tender")],
        "The producer, on the phone, alone": [.init("anna", "cold", .telephone)],
        "The director, a hand on your shoulder": [.init("frank", "excited")],
        "One line. Reel five, 11 minutes 20.": [.init("mara", "tender")],
        "The director, eyes closed": [.init("frank", "tender")],
        "The caption in the archive": [.init("narrator"), .init("frank", "warm")],
        "A letter, by hand": [.init("helen", "sad")],
        "The producer, holding up a telephone": [.init("julian", "nervous")],
        "The director, wild with joy": [.init("frank", "excited")],
        // The floor.
        "Walter, before the last scene": [.init("walter", "determined")],
        "The producer, in the rain, with an umbrella": [.init("anna", "tired")],
        "Mara, between two takes": [.init("mara", "nervous")],
        "The director, very pleased": [.init("frank", "amused")],
        "The director, with a new idea": [.init("frank", "excited")],
        "Your best performer, getting up": [.init("ruth", "tired")],
        "The director, looking up": [.init("frank", "amused")],
        "Otis, warming his hands": [.init("otis", "warm")],
        // Looks.
        "The production manager, with a red pencil": [.init("anna", "cold")],
        "The gaffer, and the cinematographer behind him": [.init("viktor")],
        "A big name, in the coffee break": [.init("julian", "warm")],
        "Take twelve. The soup.": [.init("frank", "whisper")],
        "Mara, in front of the mirror": [.init("mara", "angry")],
        "Her cheek, 5:40": [.init("ruth", "nervous")],
        "The clock": [.init("nora", "nervous", .radio)],
        "The mirror, very quietly": [.init("sam", "sad")],
        "A green wall, full of creases": [.init("frank")],
        "An e-mail with 40 attachments": [.init("nora", "excited")],
        "The producer, pointing at a face": [.init("julian", "warm")],
        // The office.
        "The producer, delighted": [.init("julian", "excited")],
        "A woman you have never met": [.init("helen", "tearful")],
        "The 1st AD, at nine in the evening": [.init("nora", "tired")],
        "The lead actor, with your script and a pencil": [.init("ines", "determined")],
        "Your biggest investor": [.init("walter", "cold", .telephone)],
        "The 1st AD, hour eleven": [.init("nora", "tired")],
        "The director, on the way to the car": [.init("ruth", "determined")],
        "The clock, 21:52": [.init("frank", "excited")],
        "The second assistant, whispering": [.init("leo", "whisper")],
        "The producer, not quite looking at you": [.init("julian", "nervous")],
        "An agent. A big one.": [.init("ines", "cold", .telephone)],
        "The distributor, on a screen": [.init("julian", "determined", .telephone)],
        "A journalist, an hour before the paper closes": [.init("theo", "neutral", .telephone)],
        "The people who made the trailer": [.init("leo", "excited", .telephone)],
    ]

    /// Words on paper. Everybody hears those in their own head.
    package static let silent: Set = ["An e-mail at five", "A photograph, at last"]
}

public extension Dilemma {
    /// What is said aloud, by whom, in the language of the game.
    var speech: [(text: String, caller: Caller)] {
        guard let callers = Caller.all[who], !callers.isEmpty else { return [] }
        return Caller.quotes(in: text.said(in: Wording.language)).enumerated().map { ($1, callers[min($0, callers.count - 1)]) }
    }
}
