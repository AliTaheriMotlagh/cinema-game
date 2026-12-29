import Foundation
import SoundLab
import Wording

/// The games of the dubbing room: two for the ears, and three for the player's own voice.
public enum VoiceGame: String, Codable, CaseIterable, Identifiable, Sendable {
    case ear, word, lean, play, dub

    public var id: String { "voice.\(rawValue)" }
    public var speaks: Bool { self == .lean || self == .play || self == .dub }

    public var title: String {
        switch self {
        case .ear: "What is being played?"
        case .word: "The word that matters"
        case .lean: "Lean on it"
        case .play: "Another one, but different"
        case .dub: "Into the lips"
        }
    }

    public var line: String {
        switch self {
        case .ear: "Close your eyes. One line, one feeling. Which one is it?"
        case .word: "The same words, and every time they mean something else. Listen for the word that somebody leans on."
        case .lean: "You get a meaning, and a line that does not say it. Say it so that everybody hears it."
        case .play: "First you say a line plainly. Then you play it. Your voice is only measured against itself."
        case .dub: "The picture is locked. Say the line again, exactly in the time of the one who said it first."
        }
    }

    /// One question: a line, whoever says it, and what has to be heard in it.
    public struct Round: Hashable, Sendable {
        /// What is said, in the language of the game, and the word that somebody leans on, counted from the first.
        public let text: String
        public let word: Int?
        /// The words that would make a difference in this line.
        public let candidates: [Int]
        public let voice: String
        public let feeling: String
        /// The answers to choose from, or the only one, for whoever has to speak.
        public let options: [String]
        public let answer: Int
        public let seed: UInt64

        public var right: String { options[answer] }
        public var intent: Intent? { Intent.named(feeling) }

        /// How it is said when it is said well.
        public var delivery: Delivery {
            var way = Delivery.feeling(feeling)
            if let word { way.strong = [word] }
            way.seed = seed
            return way
        }
    }

    public var count: Int {
        switch self {
        case .ear: 6
        case .word: 5
        case .lean, .play: 4
        case .dub: 3
        }
    }

    private static let voices = ["mara", "ines", "ruth", "theo", "sam", "julian", "otis", "walter"]

    public func rounds(seed: Int, in language: Language = Wording.language) -> [Round] {
        let letter = Int(rawValue.utf8.first ?? 0), base = UInt64(truncatingIfNeeded: seed &* 47 &+ rawValue.count &* 5 &+ letter)
        var dice = Dice(seed: base)
        // Everything has its turn before anything comes again.
        let voices = Self.voices.shuffled(using: &dice), intents = Intent.all.shuffled(using: &dice), sentences = Sentence.all.shuffled(using: &dice)
        let lines = (self == .dub ? Self.long : Self.short).shuffled(using: &dice).map { $0.said(in: language) }
        return (0 ..< count).map { i in
            let voice = voices[i % voices.count], seed = dice.next() % 1000, line = lines[i % lines.count], intent = intents[i % intents.count]
            switch self {
            case .ear:
                let others = intents.shuffled(using: &dice).filter { $0.id != intent.id && !$0.kin.contains(intent.id) && !intent.kin.contains($0.id) }.prefix(3)
                let options = ([intent] + others).shuffled(using: &dice)
                return Round(text: line, word: nil, candidates: [], voice: voice, feeling: intent.id, options: options.map(\.name), answer: options.firstIndex(of: intent) ?? 0, seed: seed)
            case .word, .lean:
                let options = sentences[i % sentences.count].meanings.shuffled(using: &dice), answer = Int(dice.next() % UInt64(options.count))
                let marked = options.map { Marked($0.line.said(in: language)) }
                return Round(text: marked[answer].text, word: marked[answer].word, candidates: marked.compactMap(\.word), voice: voice, feeling: "neutral", options: options.map(\.meaning), answer: answer, seed: seed)
            case .play:
                // One line for the whole game: only then is the plain take of any use.
                return Round(text: lines[0], word: nil, candidates: [], voice: voice, feeling: intent.id, options: [intent.note], answer: 0, seed: seed)
            case .dub:
                let feeling = ["suspicious", "sad", "nervous", "tender", "determined"].randomElement(using: &dice) ?? "sad"
                return Round(text: line, word: nil, candidates: [], voice: voice, feeling: feeling, options: [], answer: 0, seed: seed)
            }
        }
    }

    /// Words that can mean nearly anything. All the rest is in the voice.
    static let short = [
        "So this is how it ends.", "I have waited for you all night.", "Please don't open that door.", "There is nobody left in the house.",
        "Tell me that it isn't true.", "The lights have gone out again.", "Give me just one more minute.", "I know what you did last night.",
    ]
    static let long = [
        "Wait. Don't switch it on yet. Listen.", "I saw him on the last tram, and he was smiling.", "You can keep the money. I only want the photograph.",
        "Nobody told me. Not you, not your brother, nobody.", "Take your coat. It is cold outside, and it is a long way.", "If she asks for me, say that I have gone home.",
    ]

    /// What all the rounds together are worth.
    public static func score(_ scores: [Int]) -> Int { scores.isEmpty ? 0 : Int((Double(scores.reduce(0, +)) / Double(scores.count)).rounded()) }

    /// Right or wrong, and whoever has to hear it again and again loses a little.
    public static func heard(isRight: Bool, listenings: Int) -> Int { isRight ? max(70, 100 - 10 * max(0, listenings - 2)) : 0 }
}

/// A sentence that means something else with every word that somebody leans on. The word stands between two stars.
struct Sentence: Hashable, Sendable {
    struct Meaning: Hashable, Sendable {
        var line: String
        var meaning: String
    }

    var meanings: [Meaning]

    init(_ meanings: [(String, String)]) { self.meanings = meanings.map { Meaning(line: $0.0, meaning: $0.1) } }

    static let all = [
        Sentence([
            ("*I* never said she took the money.", "It was somebody else who said so."), ("I never *said* she took the money.", "I may have let you think it."),
            ("I never said *she* took the money.", "It was another one who took it."), ("I never said she took the *money*.", "What she took was something else."),
        ]),
        Sentence([
            ("*My* father built this cinema.", "Your father had nothing to do with it."), ("My *father* built this cinema.", "It was not my grandfather, as everybody says."),
            ("My father *built* this cinema.", "Others only bought it later."), ("My father built this *cinema*.", "The café next door is not his work."),
        ]),
        Sentence([
            ("*We* can shoot the scene here tomorrow.", "Another crew would not manage it."), ("We can shoot the *scene* here tomorrow.", "The interview has to wait."),
            ("We can shoot the scene *here* tomorrow.", "We need no other place for it."), ("We can shoot the scene here *tomorrow*.", "It is too late for today."),
        ]),
        Sentence([
            ("*You* wanted to see the letter tonight.", "Nobody else asked for it."), ("You *wanted* to see the letter tonight.", "So don't say now that you never did."),
            ("You wanted to see the *letter* tonight.", "And not the photographs."), ("You wanted to see the letter *tonight*.", "It cannot wait until the morning."),
        ]),
        Sentence([
            ("*Sam* gave the red coat to Ines.", "I thought it was her brother."), ("Sam gave the *red* coat to Ines.", "The grey one is still here."),
            ("Sam gave the red *coat* to Ines.", "She has to buy the shoes herself."), ("Sam gave the red coat to *Ines*.", "And I had hoped that it was for me."),
        ]),
    ]
}

/// A line with one word between two stars.
struct Marked: Hashable, Sendable {
    let text: String
    let word: Int?

    init(_ line: String) {
        text = line.replacing("*", with: "")
        word = line.split(whereSeparator: \.isWhitespace).firstIndex { $0.contains("*") }
    }
}

/// Something that can be played, by what everybody hears of it. A feeling cannot be measured. What a voice does can.
public struct Intent: Hashable, Identifiable, Sendable {
    public enum Cue: String, Hashable, Sendable {
        case louder, quieter, higher, lower, wider, flatter, faster, slower, harder, softer, airy

        public var name: String {
            switch self {
            case .louder: "Louder"
            case .quieter: "Quieter"
            case .higher: "Higher"
            case .lower: "Lower|voice"
            case .wider: "The melody goes further up and down"
            case .flatter: "The melody hardly moves"
            case .faster: "Faster"
            case .slower: "Slower"
            case .harder: "A harder sound"
            case .softer: "A rounder sound"
            case .airy: "Only air, without the voice"
            }
        }

        /// How much of it is there, against a plain take: 0 for nothing, 1 for as much as it takes.
        public func share(_ take: Manner, against plain: Manner) -> Double {
            let lift = take.pitch > 0 && plain.pitch > 0 ? 12 * log2(take.pitch / plain.pitch) : 0, swing = take.swing / max(plain.swing, 0.5), time = take.duration / max(plain.duration, 0.1)
            let amount = switch self {
            case .louder: (take.force - plain.force) / 3
            case .quieter: (plain.force - take.force) / 3
            case .higher: lift / 2
            case .lower: -lift / 1.2
            case .wider: (swing - 1) / 0.3
            case .flatter: (1 - swing) / 0.25
            case .faster: (1 - time) / 0.1
            case .slower: (time - 1) / 0.14
            case .harder: (take.edge - plain.edge) / 1.5
            case .softer: (plain.edge - take.edge) / 1.5
            case .airy: (0.7 - take.voicing / max(plain.voicing, 0.2)) / 0.35
            }
            return min(max(amount, 0), 1)
        }
    }

    public let id: String
    public let name: String
    /// What a director would say.
    public let note: String
    public let cues: [Cue]
    /// Whatever sounds so much like it that both answers would be right.
    let kin: Set<String>

    private init(_ id: String, _ name: String, _ note: String, _ cues: [Cue], kin: Set<String> = []) { (self.id, self.name, self.note, self.cues, self.kin) = (id, name, note, cues, kin) }

    public static func named(_ id: String) -> Intent? { all.first { $0.id == id } }

    public static let all = [
        Intent("angry", "Anger", "You have had enough. Corner them.", [.louder, .higher, .harder], kin: ["calling"]),
        Intent("sad", "Grief", "It is over, and you know it. Do not beg.", [.slower, .lower, .flatter], kin: ["tender"]),
        Intent("excited", "Joy", "You bring the best news of the year.", [.higher, .faster, .wider], kin: ["afraid"]),
        Intent("whisper", "A secret", "Somebody sleeps in the next room. Whisper.", [.airy, .quieter]),
        Intent("cold", "Coldness", "They mean nothing to you any more. Let them feel it.", [.flatter, .lower, .harder], kin: ["sad"]),
        Intent("calling", "Calling across the street", "They are on the other side of the road. Reach them.", [.louder, .higher, .slower], kin: ["angry"]),
        Intent("tender", "Tenderness", "They are hurt. Take the weight off them.", [.quieter, .slower, .softer], kin: ["sad"]),
        Intent("afraid", "Fear", "They must not hear you, and you want to get out of here.", [.higher, .faster, .quieter], kin: ["excited"]),
    ]
}

/// What a take was worth, and why.
public struct VoiceVerdict: Hashable, Sendable {
    public var score: Int
    public var notes: [ReviewNote]
    /// The word that was heard above the others.
    public var word: Int?

    /// Every other line is as far from the script as the script backwards. Up to there somebody may have an accent.
    static let stranger = 1.0
    static let mostForAnotherLine = 40

    private init(_ score: Double, _ notes: [ReviewNote], word: Int? = nil, isAnother: Bool = false) {
        let whole = Int(min(max(score, 0), 100).rounded())
        self.score = isAnother ? min(whole, Self.mostForAnotherLine) : whole
        self.notes = (isAnother ? [ReviewNote("I could not hear this line in your take", isGood: false)] : []) + notes
        self.word = word
    }

    /// Somebody leaned on a word. Was it the one that carries the meaning?
    public static func lean(_ heard: Heard, on round: VoiceGame.Round) -> VoiceVerdict {
        guard let word = round.word, heard.leans.indices.contains(word) else { return VoiceVerdict(0, []) }
        let others = round.candidates.filter { $0 != word && heard.leans.indices.contains($0) }, top = others.max { heard.leans[$0] < heard.leans[$1] } ?? word
        let lead = heard.leans[word] - heard.leans[top], isHeard = lead > 0, strongest = isHeard ? word : top
        func name(_ i: Int) -> String { heard.words.indices.contains(i) ? String(heard.text[heard.words[i].range]) : "" }
        let notes = [
            ReviewNote("What everybody hears: \(quoted(name(strongest)))", isGood: isHeard),
            isHeard ? (lead > 0.4 ? ReviewNote("Nobody can miss it", isGood: true) : ReviewNote("It is there, but only just. Give it more time, and less to the rest", isGood: false)) : ReviewNote("The meaning is in \(quoted(name(word)))", isGood: false),
        ]
        return VoiceVerdict(isHeard ? 72 + 28 * min(lead / 0.4, 1) : max(0, 45 + 30 * lead), notes, word: strongest, isAnother: heard.nearness >= stranger)
    }

    /// Somebody played a line. Did the voice do what this feeling does to a voice?
    public static func play(_ take: Manner, against plain: Manner, as intent: Intent, nearness: Double = 0) -> VoiceVerdict {
        let shares = intent.cues.map { $0.share(take, against: plain) }
        let notes = zip(intent.cues, shares).map { ReviewNote(Phrase($0.name), isGood: $1 >= 0.5) }
        return VoiceVerdict(shares.reduce(0, +) / Double(max(shares.count, 1)) * 100, notes, isAnother: nearness >= stranger && intent.id != "whisper")
    }

    /// Somebody said a line in another's time. `first` is where the words of the one on the screen begin and end.
    public static func dub(_ heard: Heard, into first: [(start: Double, end: Double)]) -> VoiceVerdict {
        let mine = heard.words.map { (start: $0.start, end: $0.end) }
        guard mine.count == first.count, let last = first.indices.last else { return VoiceVerdict(0, []) }
        // A take can be moved as a whole. Any editor does that without being asked.
        let slips = first.indices.map { mine[$0].start - first[$0].start }, shift = slips.sorted()[slips.count / 2]
        let off = first.indices.map { slips[$0] - shift } + [mine[last].end - first[last].end - shift]
        let fits: [Double] = off.map { slip in min(max((0.45 - abs(slip)) / 0.35, 0), 1) }, score: Double = fits.reduce(0, +) / Double(off.count) * 100
        let my: Double = mine[last].end - mine[0].start, its: Double = first[last].end - first[0].start, length: Double = my - its, worst = off.dropLast().indices.max { abs(off[$0]) < abs(off[$1]) } ?? 0
        var notes = [abs(length) < 0.2 ? ReviewNote("As long as the first one", isGood: true) : length > 0 ? ReviewNote("\(Self.seconds(length)) seconds too long", isGood: false) : ReviewNote("\(Self.seconds(-length)) seconds too short", isGood: false)]
        if abs(off[worst]) > 0.2 {
            let word = quoted(String(heard.text[heard.words[worst].range]))
            notes.append(off[worst] > 0 ? ReviewNote("\(word) comes too late", isGood: false) : ReviewNote("\(word) comes too early", isGood: false))
        } else {
            notes.append(ReviewNote("Every word is on its lips", isGood: true))
        }
        return VoiceVerdict(score, notes, isAnother: heard.nearness >= stranger)
    }

    private static func seconds(_ x: Double) -> String { numeral(x, digits: 1) }
}
