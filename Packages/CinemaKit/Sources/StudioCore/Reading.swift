import Foundation
import StageModel

public extension Emotion {
    /// How hard the verb leans on the other person: 1 corners them, −1 gives way completely.
    var push: Double {
        switch self {
        case .angry: 1
        case .determined: 0.8
        case .suspicious: 0.5
        case .amused: 0.4
        case .neutral: 0
        case .warm: -0.2
        case .nervous: -0.4
        case .sad: -0.6
        case .tender: -0.7
        case .afraid: -0.9
        }
    }

    /// What the verb does to them, in a word or two for a small button.
    var verb: String {
        switch self {
        case .neutral: "Tell"
        case .warm: "Welcome"
        case .amused: "Tease"
        case .tender: "Forgive"
        case .sad: "Hide it"
        case .angry: "Corner"
        case .nervous: "Dodge"
        case .afraid: "Get out"
        case .determined: "Insist"
        case .suspicious: "Test"
        }
    }
}

/// What a director asked for on top of the page: a verb for a line, a silence after it, or no line at all.
public struct Reading: Codable, Hashable, Sendable {
    public struct Note: Codable, Hashable, Sendable {
        /// Nil leaves it as the page suggests.
        public var verb: Emotion?
        /// Seconds of silence kept after the line, on top of what the page asks for.
        public var hold = 0.0
        /// The words, or the pause, are taken out. A line leaves a look behind; a pause leaves nothing.
        public var isCut = false

        public init(verb: Emotion? = nil, hold: Double = 0, isCut: Bool = false) {
            self.verb = verb
            self.hold = hold
            self.isCut = isCut
        }

        public var isEmpty: Bool { verb == nil && hold == 0 && !isCut }
    }

    /// How long a held silence lasts, and how long the look is that takes the place of a line.
    public static let silence = 1.6, look = 1.3

    /// Notes by beat of the script.
    public private(set) var notes: [Int: Note]

    public init(_ notes: [Int: Note] = [:]) { self.notes = notes.filter { !$0.value.isEmpty } }

    /// One verb a line, and nothing else.
    public init(verbs: [Int: Emotion]) { self.init(verbs.mapValues { Note(verb: $0) }) }

    public subscript(_ beat: Int) -> Note {
        get { notes[beat] ?? Note() }
        set { notes[beat] = newValue.isEmpty ? nil : newValue }
    }

    public var isEmpty: Bool { notes.isEmpty }

    /// Beats on which two readings differ.
    public func differences(from other: Reading) -> Set<Int> { Set(notes.keys).union(other.notes.keys).filter { self[$0] != other[$0] } }
}

public extension ScriptScene {
    /// The verb a beat is played with.
    func verb(_ beat: Int, in reading: Reading) -> Emotion { reading[beat].verb ?? beats[beat].emotion }

    /// The lines that are still spoken, in order.
    func spoken(in reading: Reading) -> [(beat: Int, part: String, verb: Emotion)] {
        beats.indices.compactMap { i in
            guard case let .line(text) = beats[i].kind, !reading[i].isCut, !text.allSatisfy(\.isWhitespace) else { return nil }
            return (i, beats[i].part, verb(i, in: reading))
        }
    }

    /// Seconds of silence after a beat, before the next line.
    func silence(after beat: Int, in reading: Reading) -> Double {
        var total = reading[beat].isCut ? 0 : reading[beat].hold, i = beat + 1
        while i < beats.count {
            switch beats[i].kind {
            case let .pause(seconds): total += reading[i].isCut ? 0 : seconds + reading[i].hold
            case .line where reading[i].isCut: total += Reading.look
            case .line: return total
            default: break
            }
            i += 1
        }
        return total
    }

    /// The script as the actors were told to play it. A cue keeps its place in the list whatever happens to it, so
    /// recorded lines stay with their words.
    func cues(manifest: SetManifest, reading: Reading) -> [SceneCue] {
        var stands = marks.compactMapValues(manifest.mark)
        let staging = Staging.of(id), acts = staging.acts
        return beats.enumerated().compactMap { i, beat in
            let note = reading[i], verb = note.verb ?? beat.emotion
            var cue: SceneCue
            switch beat.kind {
            // A line that nobody has written yet is a look.
            case let .line(text): cue = SceneCue(beat.part, note.isCut || text.allSatisfy(\.isWhitespace) ? .pause(Reading.look) : .speak(text), verb)
            case let .pause(seconds): cue = SceneCue(beat.part, .pause(note.isCut ? 0 : seconds), verb)
            case let .walk(name):
                guard var mark = manifest.mark(name) else { return nil }
                if !staging.backs.contains(name), let other = stands.first(where: { $0.key != beat.part })?.value { mark.turnRound(to: other) }
                stands[beat.part] = mark
                cue = SceneCue(beat.part, .walk(to: mark, gait: staging.gaits[i] ?? .normal, overlaps: staging.together.contains(i)), verb)
            case .lookAway: cue = SceneCue(beat.part, .look(.away), verb)
            }
            cue.hold = note.isCut ? 0 : note.hold
            cue.act = note.isCut ? nil : acts[i]
            return cue
        }
    }
}

public extension SceneWork {
    /// What the actors play in this scene.
    func cues(manifest: SetManifest) -> [SceneCue] { script.cues(manifest: manifest, reading: reading ?? Reading()) }
}

extension Mark {
    /// Nobody walks up to somebody to turn their back on them. Where a mark looks the other way, the last step goes round
    /// until the face is in the scene again.
    mutating func turnRound(to other: Mark) {
        let gap = other.position - position, wish = atan2(gap.x, gap.z), most: Float = 1.75
        let off = atan2(sin(facing - wish), cos(facing - wish))
        if posture == .stand, abs(off) > most, abs(gap.x) + abs(gap.z) > 0.2 { facing = wish + (off < 0 ? -0.35 : 0.35) }
    }
}
