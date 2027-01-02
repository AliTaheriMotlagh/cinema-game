/// The voices of the actors and the crew, by name. Found by trying: a small network for the quality of speech graded
/// each of them, and a recogniser had to understand every line.
public extension Timbre {
    static func named(_ name: String) -> Timbre { all[name] ?? all["theo"]! }

    static let all: [String: Timbre] = [
        // Very still, so her voice stays low and close.
        "mara": Timbre(english: ["F2": 0.55, "M2": 0.45], Build(length: 0.99, pitch: -3.5, breath: 1), persian: ["mana": 0.5, "parisa": 0.5], Build(length: 1.02, pitch: -2.5, breath: 1), pace: 0.94, range: 0.85),
        "ines": Timbre(english: ["F2": 0.75, "M2": 0.25], Build(length: 0.98, pitch: -2.5, edge: 0.4), persian: ["parisa": 1], Build(pitch: -1, edge: 0.4), pace: 1.06, range: 0.95),
        "ruth": Timbre(english: ["en_f2": 1], Build(pitch: -2), persian: ["parisa": 0.7, "mana": 0.3], Build(length: 0.96, pitch: 0.5), range: 1.05),
        "theo": Timbre(english: ["M2": 1.1, "F2": -0.1], Build(pitch: -4), persian: ["parisa": 0.8, "mana": 0.2], Build(length: 1.13, pitch: -8), pace: 1.04, range: 1.05),
        "sam": Timbre(english: ["M2": 0.8, "F2": 0.2], Build(length: 0.98, pitch: -4), persian: ["parisa": 0.6, "mana": 0.4], Build(length: 1.1, pitch: -7), pace: 1.1, range: 1.15),
        "julian": Timbre(english: ["M2": 1.2, "F2": -0.2], Build(length: 1.02, pitch: -6, edge: 0.5), persian: ["parisa": 1], Build(length: 1.16, pitch: -10, edge: 0.5), pace: 0.95, range: 0.85),
        "otis": Timbre(english: ["M2": 1.25, "F2": -0.25], Build(length: 1.07, pitch: -7.5, breath: 1), persian: ["parisa": 0.7, "mana": 0.3], Build(length: 1.2, pitch: -11, breath: 1), pace: 0.96, range: 0.95),
        "kian": Timbre(english: ["M2": 1.05, "F2": -0.05], Build(length: 1.0, pitch: -4.5, grain: 0.05), persian: ["parisa": 0.75, "mana": 0.25], Build(length: 1.12, pitch: -7.5, grain: 0.05), pace: 1.06, range: 1.15),
        "navid": Timbre(english: ["M2": 0.9, "F2": 0.1], Build(length: 0.99, pitch: -3.5), persian: ["parisa": 0.55, "mana": 0.45], Build(length: 1.1, pitch: -6.5), pace: 1.08, range: 1.1),
        "yusef": Timbre(english: ["M2": 1.2, "F2": -0.2], Build(length: 1.06, pitch: -7, grain: 0.1), persian: ["parisa": 0.9, "mana": 0.1], Build(length: 1.19, pitch: -10.5, grain: 0.1), pace: 0.92, range: 1),
        "laleh": Timbre(english: ["F2": 0.85, "M2": 0.15], Build(length: 0.97, pitch: -1.5), persian: ["mana": 0.4, "parisa": 0.6], Build(length: 0.98, pitch: 0), pace: 1.05, range: 1.1),
        // Out of a mask, and out of the dark: low, close and never in a hurry.
        "anton": Timbre(english: ["M2": 1.2, "F2": -0.2], Build(length: 1.08, pitch: -7.5, edge: -0.3, breath: 0.8), persian: ["parisa": 0.85, "mana": 0.15], Build(length: 1.2, pitch: -11, edge: -0.3, breath: 0.8), pace: 0.88, range: 0.9),
        // Every word by itself, as if he had all eternity for the next one.
        "magnus": Timbre(english: ["M2": 1.3, "F2": -0.3], Build(length: 1.07, pitch: -7, edge: 0.2), persian: ["parisa": 1], Build(length: 1.19, pitch: -10.5, edge: 0.2), pace: 0.78, range: 1.1),
        "felix": Timbre(english: ["M2": 0.95, "F2": 0.05], Build(length: 0.99, pitch: -4), persian: ["parisa": 0.7, "mana": 0.3], Build(length: 1.11, pitch: -7.5), pace: 1.05, range: 1.15),
        // Warm, and a little breath in it: a microphone hears everything.
        "iris": Timbre(english: ["F2": 0.9, "M2": 0.1], Build(length: 0.99, pitch: -1.5, breath: 0.8), persian: ["parisa": 0.6, "mana": 0.4], Build(length: 0.98, pitch: 0, breath: 0.8), pace: 0.92, range: 1.1),
        // The radio loves him.
        "hugo": Timbre(english: ["M2": 1.1, "F2": -0.1], Build(length: 1.02, pitch: -4, edge: 0.35), persian: ["parisa": 0.8, "mana": 0.2], Build(length: 1.14, pitch: -8, edge: 0.35), pace: 1.04, range: 1.2),
        // A voice that is always a little too high for him when it matters.
        "conrad": Timbre(english: ["M2": 1.05, "F2": -0.05], Build(length: 0.99, pitch: -3, edge: 0.15), persian: ["parisa": 0.75, "mana": 0.25], Build(length: 1.1, pitch: -6.5, edge: 0.15), pace: 1.02, range: 1.3),
        // She asks as if she were afraid of the answer, and he answers as if nobody had asked him anything for years.
        "stella": Timbre(english: ["F2": 0.8, "en_f2": 0.2], Build(length: 0.97, pitch: -1, breath: 0.6), persian: ["mana": 0.5, "parisa": 0.5], Build(length: 0.96, pitch: 0.8, breath: 0.6), pace: 0.96, range: 1),
        "caspar": Timbre(english: ["M2": 0.9, "F2": 0.1], Build(length: 1, pitch: -4, breath: 0.5), persian: ["parisa": 0.6, "mana": 0.4], Build(length: 1.11, pitch: -7, breath: 0.5), pace: 0.98, range: 1.05),
        // Sixty years old, forty of them on a stage.
        "walter": Timbre(english: ["M2": 1.15, "F2": -0.15], Build(length: 1.04, pitch: -7, edge: -0.5, grain: 0.12), persian: ["parisa": 1], Build(length: 1.18, pitch: -11, edge: -0.5, grain: 0.12), pace: 0.9, range: 0.8),
        // Nobody in particular, close to the ear: the voices as they are, because they are at their best then.
        "narrator": Timbre(english: ["M2": 1], persian: ["parisa": 1], pace: 0.97),
        "guide": Timbre(english: ["F2": 1], persian: ["mana": 0.35, "parisa": 0.65], Build(length: 1.01, pitch: -0.5), pace: 0.98),
        // The crew, and everybody who rings.
        "anna": Timbre(english: ["F2": 0.7, "M2": 0.3], Build(length: 1.01, pitch: -4, edge: 0.4), persian: ["mana": 0.55, "parisa": 0.45], Build(length: 1.04, pitch: -3, edge: 0.4), pace: 1.02),
        "nora": Timbre(english: ["en_f2": 0.6, "parisa": 0.4], Build(pitch: -1), persian: ["parisa": 0.85, "mana": 0.15], Build(length: 0.95, pitch: 1), pace: 1.1, range: 1.1),
        "helen": Timbre(english: ["F2": 0.6, "M2": 0.4], Build(pitch: -4.5, breath: 1, grain: 0.12), persian: ["mana": 0.8, "parisa": 0.2], Build(length: 1.02, pitch: -3.5, breath: 1, grain: 0.12), pace: 0.88, range: 0.9),
        "frank": Timbre(english: ["M2": 1.1, "F2": -0.1], Build(length: 1.01, pitch: -5, edge: 0.3), persian: ["parisa": 0.75, "mana": 0.25], Build(length: 1.14, pitch: -9), range: 1.1),
        "viktor": Timbre(english: ["M2": 1.2, "F2": -0.2], Build(length: 1.05, pitch: -6.5, grain: 0.08), persian: ["parisa": 0.9, "mana": 0.1], Build(length: 1.17, pitch: -10.5, grain: 0.08), pace: 0.98),
        "bruno": Timbre(english: ["M2": 1.15, "F2": -0.15], Build(length: 1.06, pitch: -5.5, breath: 0.6), persian: ["parisa": 0.85, "mana": 0.15], Build(length: 1.18, pitch: -9.5, breath: 0.6), pace: 0.93, range: 0.9),
        "mina": Timbre(english: ["F2": 0.8, "en_f2": 0.2], Build(length: 0.95, pitch: -0.5), persian: ["parisa": 0.55, "mana": 0.45], Build(length: 0.94, pitch: 1.5), pace: 1.08, range: 1.1),
        "leo": Timbre(english: ["M2": 0.75, "F2": 0.25], Build(length: 0.97, pitch: -3), persian: ["parisa": 0.5, "mana": 0.5], Build(length: 1.08, pitch: -6), pace: 1.08, range: 1.1),
    ]
}

public extension Delivery {
    /// How a feeling changes a voice: fear is high and quick, grief is low, slow and full of breath, a smile is heard.
    /// The numbers follow what has been measured on actors for fifty years.
    static func feeling(_ name: String) -> Delivery { feelings[name] ?? Delivery() }

    /// The same feeling played smaller or bigger: 0 is nothing at all, 1 is as it is, 1.5 reaches the back row.
    func played(_ size: Double) -> Delivery {
        func from(_ still: Double, _ value: Double) -> Double { still + (value - still) * size }
        var out = self
        (out.pace, out.pitch, out.range, out.force) = (from(1, pace), from(0, pitch), from(1, range), from(0, force))
        (out.breath, out.edge, out.grain, out.tremble) = (from(0, breath), from(0, edge), from(0, grain), from(0, tremble))
        (out.smile, out.drawl, out.rests) = (min(1, from(0, smile)), from(1, drawl), from(1, rests))
        return out
    }

    static let feelings: [String: Delivery] = [
        "neutral": Delivery(),
        "warm": Delivery(pace: 0.96, pitch: 0.5, range: 1.12, force: -1, breath: 1.5, smile: 0.4, drawl: 1.06, rests: 1.1),
        "amused": Delivery(pace: 1.05, pitch: 2, range: 1.4, force: 1.5, edge: 0.4, smile: 1, drawl: 1.04, rests: 0.9),
        "tender": Delivery(pace: 0.88, pitch: -0.5, range: 0.85, force: -5, breath: 4, edge: -0.8, smile: 0.2, drawl: 1.12, rests: 1.3),
        "sad": Delivery(pace: 0.84, pitch: -1.5, range: 0.68, force: -5, breath: 4, edge: -1.2, tremble: 0.1, drawl: 1.12, rests: 1.6),
        "angry": Delivery(pace: 1.06, pitch: 2.8, range: 1.3, force: 6, breath: -2, edge: 1.4, grain: 0.14, drawl: 1.05, rests: 0.8),
        "nervous": Delivery(pace: 1.13, pitch: 1.6, range: 1.1, force: -1, breath: 1.5, tremble: 0.14, drawl: 0.94, rests: 0.8),
        "afraid": Delivery(pace: 1.1, pitch: 3.6, range: 0.95, force: -2, breath: 4, tremble: 0.32, drawl: 0.95, rests: 1.2),
        "determined": Delivery(pace: 0.96, pitch: -0.6, range: 1.08, force: 2.5, breath: -1, edge: 0.9, drawl: 1.04, rests: 1.15),
        "suspicious": Delivery(pace: 0.9, pitch: -1, range: 1.15, force: -2, breath: 1.5, drawl: 1.14, rests: 1.35),
        // For the games, and for whoever writes them into a script.
        "whisper": Delivery(pace: 0.93, force: -6, isWhispered: true, rests: 1.2),
        "tearful": Delivery(pace: 0.8, pitch: 1.2, range: 0.9, force: -4, breath: 5, edge: -0.6, grain: 0.1, tremble: 0.45, drawl: 1.18, rests: 1.8),
        "tired": Delivery(pace: 0.84, pitch: -2, range: 0.6, force: -5, breath: 3, edge: -1.2, grain: 0.14, drawl: 1.08, rests: 1.6),
        "excited": Delivery(pace: 1.14, pitch: 3.4, range: 1.5, force: 4, edge: 0.6, smile: 0.8, rests: 0.7),
        "cold": Delivery(pace: 0.9, pitch: -1.6, range: 0.62, breath: -1, edge: 0.8, drawl: 0.96, rests: 1.4),
        "calling": Delivery(pace: 0.92, pitch: 3.2, range: 1.15, force: 7, breath: -3, edge: 1.6, drawl: 1.2, rests: 1.1),
    ]
}
