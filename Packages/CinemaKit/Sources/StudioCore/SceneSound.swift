import Foundation
import SoundLab
import StageModel

/// What the sound editor has done with a scene. Every time is a moment of the performance, so a line and a door keep their
/// places when the picture is cut again.
public struct SceneSound: Codable, Hashable, Sendable {
    /// What happened to one line of the dialogue.
    public struct LineWork: Codable, Hashable, Sendable {
        /// Louder or softer than it was recorded, in dB.
        public var gain = 0.0
        /// Seconds later than it was spoken, or earlier.
        public var shift = 0.0
        public var isOut = false
        /// Recordings that were made of it afterwards, by the names of their tapes.
        public var takes: [String] = []
        /// The recording that is in the film. Nil is what the actor said on the set.
        public var take: String?

        public init() {}
    }

    /// A noise that somebody laid under the picture.
    public struct Noise: Codable, Hashable, Identifiable, Sendable {
        public var id: String
        public var sound: String
        public var time: Double
        public var gain: Double

        public init(id: String = UUID().uuidString, sound: String, time: Double, gain: Double = 0) {
            self.id = id
            self.sound = sound
            self.time = time
            self.gain = gain
        }
    }

    /// By the number of the line in the performance.
    public var lines: [Int: LineWork] = [:]
    public var effects: [Noise] = []
    /// Which place is heard under the scene. Nil is the place where it plays.
    public var room: String?
    public var roomGain = 0.0
    public var hasSteps = true
    public var stepsGain = 0.0

    public init() {}

}

/// Where the music of a scene begins and ends, in moments of the performance.
public struct MusicCue: Codable, Hashable, Sendable {
    public var start: Double
    public var end: Double
    public var fadeIn: Double
    public var fadeOut: Double
    public var gain: Double
    /// A piece of its own for this scene. Nil plays the music of the film.
    public var piece: ScoreSettings?
    /// The scene does without music.
    public var isOff: Bool

    public init(start: Double, end: Double, fadeIn: Double = 0.8, fadeOut: Double = 2, gain: Double = 0, piece: ScoreSettings? = nil, isOff: Bool = false) {
        self.start = start
        self.end = end
        self.fadeIn = fadeIn
        self.fadeOut = fadeOut
        self.gain = gain
        self.piece = piece
        self.isOff = isOff
    }
}

public extension SceneWork {
    static let shiftReach = -1.5 ... 1.5
    static let gainReach = -18.0 ... 12.0

    /// The noises under the picture: those of the player, or those that are heard in the film.
    var effects: [SceneSound.Noise] { sound?.effects ?? untouched.effects }

    /// The sound as it is before anybody has changed it.
    private var untouched: SceneSound {
        var out = SceneSound()
        guard let performance else { return out }
        out.effects = Staging.of(script.id).noises.enumerated().compactMap { i, noise in
            noise.at.time(in: performance).map { SceneSound.Noise(id: "film.\(i)", sound: noise.sound, time: $0, gain: noise.gain) }
        }
        return out
    }

    func lineWork(_ line: Int) -> SceneSound.LineWork { sound?.lines[line] ?? .init() }

    mutating func change(line: Int, _ change: (inout SceneSound.LineWork) -> Void) {
        var all = sound ?? untouched, one = all.lines[line] ?? .init()
        change(&one)
        all.lines[line] = one == .init() ? nil : one
        sound = all == untouched ? nil : all
    }

    mutating func changeSound(_ change: (inout SceneSound) -> Void) {
        var all = sound ?? untouched
        change(&all)
        sound = all == untouched ? nil : all
    }

    /// Lays a noise under a moment of the performance.
    mutating func lay(_ noise: SceneSound.Noise) { changeSound { $0.effects.append(noise); $0.effects.sort { $0.time < $1.time } } }

    /// The cue as it is, or the one that would change nothing: from the first picture of the scene to the last.
    var cueInHand: MusicCue { cue ?? MusicCue(start: range.lowerBound, end: range.upperBound) }

    /// Moves the edges of the music, which stays inside its scene and never gets shorter than a second.
    mutating func moveCue(start: Double? = nil, end: Double? = nil) {
        var new = cueInHand
        let range = range
        // First the end, so that a cue can be pulled along by both of its edges at once.
        if let end { new.end = max(min(end, range.upperBound), (start ?? new.start) + 1) }
        if let start { new.start = min(max(start, range.lowerBound), new.end - 1) }
        cue = new
    }

    /// Moves the whole cue without changing its length.
    mutating func shiftCue(to start: Double) {
        var new = cueInHand
        let long = new.end - new.start, from = min(max(start, range.lowerBound), max(range.upperBound - long, range.lowerBound))
        (new.start, new.end) = (from, min(from + long, range.upperBound))
        cue = new
    }

    /// The whole performance from the first moment to the last, for whoever plays or films it.
    var uncut: SceneWork {
        var out = self
        (out.start, out.end, out.outs) = (0, nil, nil)
        return out
    }
}

/// The noises that can be laid under a picture.
public struct SoundThing: Hashable, Identifiable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case doors, machines, outside, people

        public var title: String {
            switch self {
            case .doors: "In the room|noises"
            case .machines: "Machines"
            case .outside: "Outside|noises"
            case .people: "People|noises"
            }
        }
    }

    public var id: String
    public var name: String
    public var kind: Kind
    public var symbol: String
    /// It sounds in the room of the scene. Thunder does not.
    public var isInside = true

    public static let all: [SoundThing] = [
        .init(id: "door", name: "A door", kind: .doors, symbol: "door.left.hand.closed"),
        .init(id: "creak", name: "A floorboard creaks", kind: .doors, symbol: "waveform.path"),
        .init(id: "page1", name: "A page is turned", kind: .doors, symbol: "book"),
        .init(id: "letter", name: "A letter is opened", kind: .doors, symbol: "envelope.open"),
        .init(id: "switch", name: "A light switch", kind: .doors, symbol: "lightswitch.on"),
        .init(id: "fire", name: "A fire in the stove", kind: .doors, symbol: "flame"),
        .init(id: "thump", name: "Something heavy falls", kind: .doors, symbol: "shippingbox"),
        .init(id: "telephone", name: "A telephone rings", kind: .machines, symbol: "phone"),
        .init(id: "radio", name: "A radio", kind: .machines, symbol: "radio"),
        .init(id: "fridge", name: "A fridge hums", kind: .machines, symbol: "refrigerator"),
        .init(id: "tick", name: "A clock ticks once", kind: .machines, symbol: "clock"),
        .init(id: "register", name: "A cash register", kind: .machines, symbol: "creditcard"),
        .init(id: "shutter", name: "A camera shutter", kind: .machines, symbol: "camera"),
        .init(id: "generator", name: "A generator", kind: .machines, symbol: "powerplug", isInside: false),
        .init(id: "thunder", name: "Thunder", kind: .outside, symbol: "cloud.bolt.rain", isInside: false),
        .init(id: "gust", name: "A gust of wind", kind: .outside, symbol: "wind", isInside: false),
        .init(id: "plane", name: "A plane passes", kind: .outside, symbol: "airplane", isInside: false),
        .init(id: "howl", name: "Wolves, far away", kind: .outside, symbol: "moon.stars", isInside: false),
        .init(id: "step", name: "One step", kind: .people, symbol: "shoeprints.fill"),
        .init(id: "breath", name: "A breath", kind: .people, symbol: "lungs"),
        .init(id: "cheer", name: "A crowd that cheers", kind: .people, symbol: "person.3", isInside: false),
        .init(id: "applause", name: "Applause", kind: .people, symbol: "hands.clap", isInside: false),
    ]

    public static func named(_ id: String) -> SoundThing { all.first { $0.id == id } ?? all[0] }

    /// The places whose sound can be laid under a scene. The first one is the scene's own.
    public static let rooms: [(id: String?, name: String)] = [
        (nil, "This place"), ("office-night", "An office by night"), ("living-day", "A flat by day"), ("living-night", "A flat by night"), ("alley-night", "A wet alley"), ("desert-day", "The desert"), ("stage-day", "An empty studio"),
        ("cafe-day", "A café"), ("ward-night", "A hospital by night"),
    ]
}

public extension SoundKit {
    /// A noise of the library, as it was recorded.
    func thing(_ id: String) -> Audio {
        if id == "step" { return footstep(.wood, seed: 3) }
        return Effect(rawValue: id).map(effect) ?? named(id)
    }

    /// The air of a place by its name in the library, such as "living-night".
    func room(_ id: String, seconds: Double) -> Audio {
        let parts = id.split(separator: "-").map(String.init)
        return bed(set: parts[0], isNight: parts.last == "night", seconds: seconds)
    }
}

/// A kind of music that somebody asks a composer for. Behind each word stand the four things that a composer turns.
public struct ScoreMood: Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var note: String
    public var symbol: String
    public var piece: ScoreSettings

    public static let all: [ScoreMood] = [
        .init(id: "tender", name: "Tender", note: "Slow and warm, with room between the notes.", symbol: "heart", piece: ScoreSettings(tempo: 62, minor: 0.25, tension: 0.05, density: 0.35, seed: 4)),
        .init(id: "sad", name: "Sad", note: "A few dark notes that take their time.", symbol: "cloud.rain", piece: ScoreSettings(tempo: 56, minor: 0.95, tension: 0.15, density: 0.25, seed: 21)),
        .init(id: "hopeful", name: "Hopeful", note: "It opens up, like a window in the morning.", symbol: "sunrise", piece: ScoreSettings(tempo: 84, minor: 0.05, tension: 0.05, density: 0.5, seed: 12)),
        .init(id: "playful", name: "Playful", note: "Quick, bright, and never quite serious.", symbol: "figure.play", piece: ScoreSettings(tempo: 118, minor: 0, tension: 0, density: 0.65, seed: 6)),
        .init(id: "mystery", name: "Mysterious", note: "Something is not right, and nobody says what.", symbol: "moon.stars", piece: ScoreSettings(tempo: 60, minor: 0.85, tension: 0.5, density: 0.2, seed: 14)),
        .init(id: "tense", name: "Tense", note: "It holds its breath and waits.", symbol: "exclamationmark.triangle", piece: ScoreSettings(tempo: 76, minor: 0.95, tension: 0.8, density: 0.35, seed: 9)),
        .init(id: "danger", name: "Danger", note: "Drums and low strings. Somebody should run.", symbol: "figure.run", piece: ScoreSettings(tempo: 124, minor: 1, tension: 1, density: 0.6, seed: 17)),
        .init(id: "still", name: "Almost nothing", note: "One note now and then. The scene does the rest.", symbol: "leaf", piece: ScoreSettings(tempo: 52, minor: 0.6, tension: 0.1, density: 0.06, seed: 30)),
    ]

    /// The mood that a piece still has. Nil when somebody has turned it into something of their own.
    public static func of(_ piece: ScoreSettings) -> ScoreMood? {
        all.first { $0.piece.tempo == piece.tempo && $0.piece.minor == piece.minor && $0.piece.tension == piece.tension && $0.piece.density == piece.density }
    }
}

public extension FilmProject {
    /// What a piece of music is called, and a sentence about it.
    func words(for piece: ScoreSettings) -> (name: String, note: String) {
        if let mood = ScoreMood.of(piece) { return (mood.name, mood.note) }
        if piece == script.music { return ("Temporary music", "An editor lays it under the pictures until the composer comes, and calls it a temp track. Touch a mood on the left for music of your own.") }
        return ("Your own tune", "You have turned it into something of your own.")
    }
}
