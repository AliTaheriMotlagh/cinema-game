import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// A scene as the crew receives it: where, when, who and what is said.
public struct ScriptScene: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var set: String
    public var heading: String
    public var action: String
    public var hour: Double
    public var mood: AutoCrew.Mood
    /// Mark names for parts a and b.
    public var marks: [String: String]
    public var beats: [Beat]
    /// The part it happens to, as the writer sees it.
    public var eyes = "a"

    // Only in a film of the player's own. See OwnFilm.swift.
    /// What the place is called in the film, whatever set plays it.
    public var place: String?
    /// What is different when the scene is over.
    public var aim: String?
    /// Which of the film's characters stand in parts a and b.
    public var who: [String: String]?
    public var weather: Weather?
    /// What each of the film's characters wears here, in the writer's words.
    public var clothes: [String: String]?
    /// What somebody picks up, opens, breaks or eats.
    public var objects: String?

    public struct Beat: Codable, Hashable, Sendable {
        public enum Kind: Codable, Hashable, Sendable {
            case line(String)
            case pause(Double)
            case walk(String)
            case lookAway
        }

        public var part: String
        public var kind: Kind
        public var emotion: Emotion

        public init(part: String, kind: Kind, emotion: Emotion) {
            self.part = part
            self.kind = kind
            self.emotion = emotion
        }
    }

    public func mark(_ part: String, in manifest: SetManifest) -> Mark? { marks[part].flatMap(manifest.mark) }

    public func actors(cast: [String: String], manifest: SetManifest, wardrobe: [String: RGB] = [:]) -> [ActorState] {
        let staging = Staging.of(id), extras = staging.extras.compactMap { one in
            manifest.mark(one.mark).map { ActorState(id: one.id, cast: one.cast, position: $0.position, facing: $0.facing, posture: $0.posture, wardrobe: one.clothes) }
        }
        return marks.keys.sorted().compactMap { part in
            guard let mark = mark(part, in: manifest), let member = cast[character(part)] else { return nil }
            var state = ActorState(id: part, cast: Act.face(of: member, wearing: staging.wears[part]), position: mark.position, facing: mark.facing, posture: mark.posture, wardrobe: wardrobe[character(part)] ?? .one)
            // Partners face each other whatever the mark says. A chair looks where it looks.
            if mark.posture == .stand, !staging.averted.contains(part), let other = marks.keys.first(where: { $0 != part }), let there = self.mark(other, in: manifest) {
                let d = there.position - mark.position
                state.facing = atan2(d.x, d.z)
            }
            return state
        } + extras
    }

    /// The scene as it stands on the page.
    public func cues(manifest: SetManifest) -> [SceneCue] { cues(manifest: manifest, reading: Reading()) }

    /// Pieces of the set that are not in this script: a theatre has no green screen, and a house of 1933 no television.
    public var struck: Set<String> { isTheatre ? ["green screen"] : Self.anachronisms[id] ?? [] }
    public var practicals: [String: PracticalSetting] {
        // By day nobody burns a lamp that nobody needs, and at first light the candles are out.
        let out: [String] = switch id {
        case "cafe2": ["nine", "street"]
        case "yard2": ["candles", "bulbs", "lamp", "lantern"]
        default: isTheatre ? ["screen"] : []
        }
        return Dictionary(uniqueKeysWithValues: out.map { ($0, PracticalSetting(isOn: false)) })
    }
    private var isTheatre: Bool { self.set == "stage" }

    /// How wet the ground is where a script says nothing about the weather: after rain, and in a courtyard that somebody has sprinkled for a guest.
    private static let wet: [String: Double] = ["alley": 0.85, "roof": 0.8, "yard": 0.45]

    public func atmosphere() -> Atmosphere {
        let isDark = mood == .night || mood == .tense
        guard let weather else { return Atmosphere(hour: hour, cloud: mood == .day ? 0.25 : 0.35, haze: isDark ? 0.45 : 0.1, wetness: Self.wet[set] ?? 0) }
        return Atmosphere(hour: hour, cloud: weather == .dry ? 0.25 : 0.6, haze: weather == .mist ? 0.8 : isDark ? 0.4 : 0.1, wetness: weather == .wet ? 0.9 : weather == .mist ? 0.3 : 0)
    }
}

public struct Story: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var logline: String
    public var genre: String
    public var parts: [String: String]
    public var scenes: [ScriptScene]
    public var look: String

    // Only in a film of the player's own. See OwnFilm.swift.
    public var tone: Tone?
    /// What is different when the film is over.
    public var change: String?
    /// Who the writer sees in each part.
    public var faces: [String: String]?
    /// Real places that somebody measured for it.
    public var locations: [Location]?
    /// What there really is to make it with.
    public var kit: Kit?

    /// The name of a character, in the language of the game: the first thing the cast list says about them.
    public func character(_ part: String) -> String {
        let name = (parts[part] ?? "").said.prefix { $0 != "," && $0 != "،" }.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name.isEmpty else { return name }
        // Until somebody has a name, they have a letter.
        return switch part {
        case "a": say("A|somebody without a name")
        case "b": say("B|somebody without a name")
        case "c": say("C|somebody without a name")
        case "d": say("D|somebody without a name")
        default: part
        }
    }

    /// Every story that the game offers. All of them are scenes of real films, in the words of the film.
    public static let all: [Story] = films

    /// The scenes on which the lessons stood before there were real ones. Films that somebody has begun with them still open.
    private static let practice: [Story] = [
        Story(id: "reel", title: "The Last Reel", logline: "A retired projectionist hides the only copy of a film that could reopen a case.", genre: "Noir",
              parts: ["a": "Harlan, 60, projectionist", "b": "Vera, investigator"], scenes: [reelOffice, reelAlley], look: "ember"),
        Story(id: "inventory", title: "Inventory", logline: "A brother and sister divide their mother’s things. One item is not on the list.", genre: "Drama",
              parts: ["a": "Nell, the elder", "b": "Danny, the one who stayed away"], scenes: [inventoryRoom], look: "meadow"),
        Story(id: "salt", title: "Salt Road", logline: "Two strangers, one covered car, forty kilometres of nothing.", genre: "Thriller",
              parts: ["a": "June, driver", "b": "Cole, says he is a mechanic"], scenes: [saltDay, saltDusk], look: "postcard"),
        Story(id: "notes", title: "Dead Man, With Notes", logline: "An actor gets the smallest part in the play. He has some questions about it.", genre: "Comedy",
              parts: ["a": "Pip, plays the corpse", "b": "Baum, directs"], scenes: [notesStage], look: "meadow"),
        Story(id: "chair", title: "The Reading Chair", logline: "She moved in in September. He died in March. They cannot agree about a chair.", genre: "Ghost story",
              parts: ["a": "Ada, the new tenant", "b": "Mister Linden, the old one"], scenes: [chairNight, chairMorning], look: "harbour"),
    ]

    /// Scripts that the game used to offer. Nobody finds them any more, but a film that somebody has begun with one of them
    /// still opens.
    static let retired: [Story] = practice + away + after

    public static func named(_ id: String) -> Story { all.first { $0.id == id } ?? retired.first { $0.id == id } ?? all[0] }

    /// The story in which a scene stands.
    public static func of(_ scene: String) -> Story { (all + retired).first { $0.scenes.contains { $0.id == scene } } ?? all[0] }

    static func l(_ part: String, _ text: String, _ e: Emotion) -> ScriptScene.Beat { .init(part: part, kind: .line(text), emotion: e) }
    static func p(_ part: String, _ seconds: Double, _ e: Emotion) -> ScriptScene.Beat { .init(part: part, kind: .pause(seconds), emotion: e) }
    static func w(_ part: String, _ mark: String, _ e: Emotion) -> ScriptScene.Beat { .init(part: part, kind: .walk(mark), emotion: e) }

    static let reelOffice = ScriptScene(
        id: "reel1", set: "office", heading: "INT. PROJECTIONIST’S OFFICE — NIGHT", action: "Rain light through the blinds. HARLAN stands behind the desk. VERA has not sat down.",
        hour: 23, mood: .night, marks: ["a": "desk", "b": "visitor"], beats: [
            l("b", "The cinema burned in March. You kept paying the rent on this room.", .suspicious),
            l("a", "I like the view.", .neutral), p("a", 0.6, .neutral),
            l("b", "Your window faces a wall, Mister Harlan.", .determined),
            l("a", "It is a very quiet wall.", .amused), p("b", 0.7, .suspicious),
            l("b", "Reel five was never in the fire.", .determined),
            l("a", "No. It was in my coat.", .sad),
        ]
    )
    static let reelAlley = ScriptScene(
        id: "reel2", set: "alley", heading: "EXT. ALLEY BEHIND THE CINEMA — NIGHT", action: "After rain. VERA waits by the shutter. HARLAN comes out of the dark and into the lamp.",
        hour: 23.5, mood: .tense, marks: ["a": "deep", "b": "shutter"], beats: [
            w("a", "lamp", .nervous),
            l("b", "You came. I had money on it.", .neutral),
            l("a", "Forty years I showed people endings. I never once stayed to watch.", .sad), p("a", 0.5, .sad),
            l("b", "Then watch this one.", .tender),
        ]
    )
    static let inventoryRoom = ScriptScene(
        id: "inventory1", set: "living", heading: "INT. MOTHER’S APARTMENT — MORNING", action: "Boxes, half filled. NELL reads from a list. DANNY picks up nothing.",
        hour: 10, mood: .day, marks: ["a": "sofa", "b": "chair"], beats: [
            l("a", "The clock is yours. The good plates are mine.", .determined),
            l("b", "I do not want a clock, Nell.", .sad),
            l("a", "It is on the list.", .neutral), p("b", 0.8, .sad),
            l("b", "Is the tape on the list? Her voice, on the machine?", .tender), p("a", 1.0, .sad),
            l("a", "I erased it. I thought it was full.", .sad),
            l("b", "It was full.", .tender),
        ], eyes: "b"
    )
    static let saltDay = ScriptScene(
        id: "salt1", set: "desert", heading: "EXT. SALT ROAD — AFTERNOON", action: "Heat. A car under a tarpaulin. JUNE has the keys in her fist. COLE has his hands where she can see them.",
        hour: 15.5, mood: .day, marks: ["a": "car", "b": "open"], beats: [
            l("b", "Nice car. What little I can see of it.", .amused),
            l("a", "It does not run.", .suspicious),
            l("b", "Lucky for you. I fix cars.", .warm),
            l("a", "Lucky for you, you say. There is no garage for forty kilometres.", .determined), p("b", 0.7, .nervous),
            l("b", "Then who covered it?", .suspicious),
        ]
    )
    static let saltDusk = ScriptScene(
        id: "salt2", set: "desert", heading: "EXT. SALT ROAD — DUSK", action: "The fire is lit. Neither of them has moved the tarpaulin.",
        hour: 18.1, mood: .warm, marks: ["a": "fire", "b": "open"], beats: [
            l("a", "You never asked what is under it.", .nervous),
            l("b", "You never asked how I got here without a car.", .neutral), p("a", 1.1, .afraid),
            l("a", "Sit down, Cole. It is a long story.", .determined),
            l("b", "We have until morning.", .tender),
        ]
    )
    static let notesStage = ScriptScene(
        id: "notes1", set: "stage", heading: "INT. REHEARSAL STAGE — AFTERNOON", action: "Bare boards. BAUM has a schedule. PIP has read all of Act Two, including the parts that are not his.",
        hour: 15, mood: .day, marks: ["a": "b", "b": "c"], beats: [
            l("b", "You play the dead man, Pip. You lie there.", .determined),
            l("a", "Good. And what does he want?", .warm), p("b", 0.9, .suspicious),
            l("b", "Nothing. He is dead.", .neutral),
            l("a", "Nobody wants nothing. I think he wants to get up.", .determined),
            l("b", "He does not get up!", .angry), p("a", 0.8, .neutral),
            l("a", "There. Now we have a play.", .amused),
        ]
    )
    static let chairNight = ScriptScene(
        id: "chair1", set: "living", heading: "INT. APARTMENT, THIRD FLOOR — NIGHT", action: "One lamp. ADA has stopped in the middle of the room. MISTER LINDEN is standing where the armchair used to be.",
        hour: 23.5, mood: .night, marks: ["a": "centre", "b": "sofa"], beats: [
            l("a", "Who let you in?", .afraid),
            l("b", "I was going to ask you the same.", .neutral),
            l("a", "I have lived here since September.", .determined), p("b", 0.7, .sad),
            l("b", "And I have been dead since March. You keep moving my chair.", .tender), p("a", 1.2, .afraid),
            l("a", "It was in the light.", .nervous),
            l("b", "Yes. That is where I read.", .warm),
        ]
    )
    static let chairMorning = ScriptScene(
        id: "chair2", set: "living", heading: "INT. APARTMENT, THIRD FLOOR — MORNING", action: "The chair is back in the light. ADA stands beside it with two cups.",
        hour: 9, mood: .day, marks: ["a": "chair"], beats: [
            l("a", "I have put it back.", .tender), p("a", 1.5, .nervous),
            l("a", "You could say something.", .nervous), p("a", 1.8, .sad),
            l("a", "No. You are right. It is early.", .warm),
        ]
    )
}

public extension ScriptScene {
    static func named(_ id: String) -> ScriptScene { byID[id] ?? Story.reelOffice }
    private static let byID = Dictionary((Story.all + Story.retired).flatMap(\.scenes).map { ($0.id, $0) }) { a, _ in a }

    /// Parts as first cast, for lessons and quick starts.
    static let defaultCast: [String: [String: String]] = [
        "subject1": ["a": "kian", "b": "navid"], "secret1": ["a": "laleh", "b": "navid"], "suitor1": ["a": "yusef", "b": "navid"], "screen1": ["a": "yusef", "b": "sam"], "cure1": ["a": "yusef", "b": "kian"], "lesson1": ["a": "kian", "b": "laleh"], "enlist1": ["a": "otis", "b": "navid"], "uniform1": ["a": "ruth", "b": "navid"],
        "author1": ["a": "walter", "b": "theo"], "park1": ["a": "ruth", "b": "theo"], "murder1": ["a": "otis", "b": "julian"], "ring1": ["a": "julian", "b": "ines"], "thousand1": ["a": "walter", "b": "theo"], "mask1": ["a": "ruth", "b": "anton"], "oath1": ["a": "ruth", "b": "anton"], "rooftop1": ["a": "ruth", "b": "julian"],
        "arrival1": ["a": "felix", "b": "magnus"], "alive1": ["a": "conrad", "b": "navid"], "star1": ["a": "iris", "b": "hugo"], "flower1": ["a": "stella", "b": "caspar"], "cemetery1": ["a": "ruth", "b": "sam"],
        "reel1": ["a": "walter", "b": "ines"], "reel2": ["a": "walter", "b": "ines"], "inventory1": ["a": "mara", "b": "sam"],
        "salt1": ["a": "ruth", "b": "otis"], "salt2": ["a": "ruth", "b": "otis"], "notes1": ["a": "sam", "b": "otis"], "chair1": ["a": "mara", "b": "walter"], "chair2": ["a": "mara", "b": "walter"],
        "cafe1": ["a": "ruth", "b": "theo"], "cafe2": ["a": "ruth", "b": "theo"], "inter1": ["a": "ines", "b": "julian"], "inter2": ["a": "ines", "b": "julian"], "ward1": ["a": "walter", "b": "mara"],
        "yard1": ["a": "walter", "b": "ruth"], "yard2": ["a": "walter", "b": "ruth"], "school1": ["a": "sam", "b": "ines"], "roof1": ["a": "sam", "b": "mara"],
        "sides1": ["a": "otis", "b": "walter"], "key1": ["a": "sam", "b": "walter"], "lamp1": ["a": "walter", "b": "mara"], "other1": ["a": "otis", "b": "ines"], "calls1": ["a": "walter", "b": "ines"],
        "sugar1": ["a": "ruth", "b": "sam"], "drip1": ["a": "ines", "b": "walter"], "linen1": ["a": "mara", "b": "julian"], "first1": ["a": "ruth", "b": "theo"], "window1": ["a": "sam", "b": "mara"],
    ]
}
