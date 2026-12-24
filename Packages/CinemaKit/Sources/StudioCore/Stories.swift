import Foundation
import FilmScience
import StageModel
import simd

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
    }

    public func mark(_ part: String, in manifest: SetManifest) -> Mark? { marks[part].flatMap(manifest.mark) }

    public func actors(cast: [String: String], manifest: SetManifest, wardrobe: [String: RGB] = [:]) -> [ActorState] {
        marks.keys.sorted().compactMap { part in
            guard let mark = mark(part, in: manifest), let member = cast[part] else { return nil }
            var state = ActorState(id: part, cast: member, position: mark.position, facing: mark.facing, wardrobe: wardrobe[part] ?? .one)
            // Partners face each other whatever the mark says.
            if let other = marks.keys.first(where: { $0 != part }), let there = self.mark(other, in: manifest) {
                let d = there.position - mark.position
                state.facing = atan2(d.x, d.z)
            }
            return state
        }
    }

    public func cues(manifest: SetManifest) -> [SceneCue] {
        beats.compactMap { beat in
            switch beat.kind {
            case let .line(text): return SceneCue(beat.part, .speak(text), beat.emotion)
            case let .pause(seconds): return SceneCue(beat.part, .pause(seconds), beat.emotion)
            case let .walk(name): return manifest.mark(name).map { SceneCue(beat.part, .walk(to: $0, gait: .normal, overlaps: false), beat.emotion) }
            case .lookAway: return SceneCue(beat.part, .look(.away), beat.emotion)
            }
        }
    }

    public func atmosphere() -> Atmosphere {
        Atmosphere(hour: hour, cloud: mood == .day ? 0.25 : 0.35, haze: mood == .night || mood == .tense ? 0.45 : 0.1, wetness: set == "alley" ? 0.85 : 0)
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

    public static let all: [Story] = [
        Story(id: "reel", title: "The Last Reel", logline: "A retired projectionist hides the only copy of a film that could reopen a case.", genre: "Noir",
              parts: ["a": "Harlan, 60, projectionist", "b": "Vera, investigator"], scenes: [reelOffice, reelAlley], look: "ember"),
        Story(id: "inventory", title: "Inventory", logline: "A brother and sister divide their mother’s things. One item is not on the list.", genre: "Drama",
              parts: ["a": "Nell, the elder", "b": "Danny, the one who stayed away"], scenes: [inventoryRoom], look: "meadow"),
        Story(id: "salt", title: "Salt Road", logline: "Two strangers, one covered car, forty kilometres of nothing.", genre: "Thriller",
              parts: ["a": "June, driver", "b": "Cole, says he is a mechanic"], scenes: [saltDay, saltDusk], look: "postcard"),
    ]

    public static func named(_ id: String) -> Story { all.first { $0.id == id } ?? all[0] }

    private static func l(_ part: String, _ text: String, _ e: Emotion) -> ScriptScene.Beat { .init(part: part, kind: .line(text), emotion: e) }
    private static func p(_ part: String, _ seconds: Double, _ e: Emotion) -> ScriptScene.Beat { .init(part: part, kind: .pause(seconds), emotion: e) }
    private static func w(_ part: String, _ mark: String, _ e: Emotion) -> ScriptScene.Beat { .init(part: part, kind: .walk(mark), emotion: e) }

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
        ]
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
}

public extension ScriptScene {
    static func named(_ id: String) -> ScriptScene { Story.all.flatMap(\.scenes).first { $0.id == id } ?? Story.reelOffice }

    /// Parts as first cast, for lessons and quick starts.
    static let defaultCast: [String: [String: String]] = [
        "reel1": ["a": "walter", "b": "ines"], "reel2": ["a": "walter", "b": "ines"], "inventory1": ["a": "mara", "b": "sam"],
        "salt1": ["a": "ruth", "b": "otis"], "salt2": ["a": "ruth", "b": "otis"],
    ]
}
