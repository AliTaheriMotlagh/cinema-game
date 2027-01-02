import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// The real film that a story is taken from. Only a film that nobody has to be asked for can be one: its pictures, its script
/// and whatever the script was made from are free in its own country and in the United States.
public struct FilmSource: Hashable, Sendable {
    public let film: Classic
    /// Who wrote the words, and what they were made from.
    public let writers: String
    /// The language of the film. What the game says in another one is a translation.
    public let language: Language
    /// Why nobody has to be asked.
    public let freedom: String
    /// Where the words were read or heard. The whole text lies in Docs/Transcripts under the name of the film.
    public let witness: String
    public let aspect: FrameAspect
    /// Nobody is heard: the words stand on cards between the pictures.
    public let isSilent: Bool

    init(_ film: String, writers: String, language: Language, freedom: String, witness: String, aspect: FrameAspect = .academy, isSilent: Bool = false) {
        guard let named = Classic.named(film) else { preconditionFailure(film) }
        (self.film, self.writers, self.language, self.freedom, self.witness, self.aspect, self.isSilent) = (named, writers, language, freedom, witness, aspect, isSilent)
    }
}

/// How a scene was shot and cut when the film was made. The crew does it the same way, and whoever wants to does it better.
public struct Original: Hashable, Sendable {
    /// A moment of the scene. The film and the play share no other clock than the lines.
    public enum Moment: Hashable, Sendable {
        case opening
        /// Seconds before a line begins, by the number of its beat.
        case before(Int, Double = 0)
        /// Seconds after a line is over.
        case after(Int, Double = 0)
        /// Half way through a line. In a silent film the card hides the picture then, and nobody sees the cut.
        case during(Int)

        /// When this is in a performance. Nil when the line it hangs on was cut.
        func time(in play: Performance) -> Double? {
            func line(_ beat: Int) -> ActorTrack.Line? { play.lines.first { $0.line.index == beat }?.line }
            return switch self {
            case .opening: 0
            case let .before(beat, lead): line(beat).map { max(0, $0.time - lead) }
            case let .after(beat, later): line(beat).map { min(play.duration, $0.time + $0.duration + later) }
            case let .during(beat): line(beat).map { $0.time + $0.duration / 2 }
            }
        }
    }

    /// A place where the camera stood.
    public struct View: Hashable, Sendable {
        public let name: String
        /// What the crew would call it, so that everybody knows whom it is for.
        public let angle: AutoCrew.Angle
        public let eye: SIMD3<Float>
        public let aim: SIMD3<Float>
        public let lens: Double
        /// Where the camera goes from there while it runs. Nil for one that stays where it is.
        public let travel: Travel?

        init(_ name: String, _ angle: AutoCrew.Angle, from eye: SIMD3<Float>, to aim: SIMD3<Float>, lens: Double, travels travel: Travel? = nil) {
            (self.name, self.angle, self.eye, self.aim, self.lens, self.travel) = (name, angle, eye, aim, lens, travel)
        }
    }

    /// A camera on rails: when it starts, how long it takes, and what it has before it when it has arrived.
    public struct Travel: Hashable, Sendable {
        public let at: Moment
        public let seconds: Double
        public let eye: SIMD3<Float>
        public let aim: SIMD3<Float>
        /// Whether it starts and stops softly. Beside somebody who walks it goes as fast as they do from the first step on.
        public let isSoft: Bool

        init(_ at: Moment, _ seconds: Double, to eye: SIMD3<Float>, aim: SIMD3<Float>, isSoft: Bool = true) { (self.at, self.seconds, self.eye, self.aim, self.isSoft) = (at, seconds, eye, aim, isSoft) }

        /// How far it has come, 0 to 1.
        func share(_ seconds: Double) -> Float {
            let x = Float(min(max(seconds / self.seconds, 0), 1))
            return isSoft ? x * x * (3 - 2 * x) : x
        }
    }

    public struct Cut: Hashable, Sendable {
        public let at: Moment
        public let view: Int
        /// Seconds into the film at which it shows the same.
        public let film: Double
        /// Why the film cuts here, for whoever wants to learn it. Not every cut has something to teach.
        public let why: String?

        init(_ at: Moment, _ view: Int, film: Double, why: String? = nil) { (self.at, self.view, self.film, self.why) = (at, view, film, why) }
    }

    /// What the names of its shots begin with.
    static let mark = "film."

    /// Where the scene begins and ends in the film, in seconds.
    public let from: Double
    public let to: Double
    public let views: [View]
    public let cuts: [Cut]
    /// How long the title cards stay in the film, by the number of the beat.
    public let cards: [Int: Double]
    /// How bright the faces are in it, in stops from middle grey.
    let brightness: Double?
    /// The light comes for the cameras of the film. Otherwise the crew lights from the side where there is more room.
    let isLitForViews: Bool

    init(from: Double, to: Double, views: [View], cuts: [Cut], cards: [Int: Double] = [:], brightness: Double? = nil, isLitForViews: Bool = false) {
        (self.from, self.to, self.views, self.cuts, self.cards, self.brightness, self.isLitForViews) = (from, to, views, cuts, cards, brightness, isLitForViews)
    }
}

public extension Story {
    /// The film it is taken from. Nil for the scenes that the lessons were written on, and for a film of the player's own.
    var source: FilmSource? { FilmSource.byStory[id] }
}

public extension ScriptScene {
    var source: FilmSource? { FilmSource.byScene[id] }
    var original: Original? { Original.scenes[id] }
}

extension FilmSource {
    /// Which film a scene belongs to.
    static let byScene: [String: FilmSource] = Dictionary(uniqueKeysWithValues: Story.films.flatMap { story in story.scenes.compactMap { page in byStory[story.id].map { (page.id, $0) } } })
}

// MARK: - Silent films

/// A card of a silent film, as the audience reads it: the words in the language of the film, and what they mean for whoever
/// reads another one.
public struct TitleCard: Hashable, Sendable {
    public let words: String
    public let language: Language
    public let meaning: String?
}

public extension SceneWork {
    /// Nobody is heard, and the words stand on cards: as the film was made, until somebody gives it voices.
    var isSilent: Bool { page == nil && hasVoices != true && script.source?.isSilent == true }

    /// Seconds for which the lips move before a card comes, and after it has gone.
    internal static let lipsBefore = 1.1, lipsAfter = 0.5

    /// How long each line takes when nobody is heard: a look at the lips, the card for as long as it stood in the film, and the
    /// lips again.
    internal func cardLengths(_ cues: [SceneCue]) -> [Int: PerformanceBuilder.Recording] {
        let cards = script.original?.cards ?? [:]
        var out: [Int: PerformanceBuilder.Recording] = [:]
        for (i, cue) in cues.enumerated() {
            guard case let .speak(text) = cue.action else { continue }
            let words = text.said(in: script.source?.language ?? .english)
            // A card that nobody has timed stays for as long as it takes to read it twice aloud.
            let card = cards[i] ?? max(2.4, Double(words.split(separator: " ").count) * 0.55 + 1)
            let total = Self.lipsBefore + card + Self.lipsAfter
            // The mouth says what it has time for. Behind the card it goes on.
            out[i] = .init(duration: total, visemes: LipSync.keys(for: words, duration: total))
        }
        return out
    }

    /// The line whose card is on the screen at a moment of the performance.
    internal func card(at time: Double) -> ActorTrack.Line? {
        guard isSilent, let line = performance?.lines.last(where: { $0.line.time <= time })?.line else { return nil }
        // Played on the floor, a line is as long as somebody spoke. The card takes its share of that.
        let isShort = line.duration < 2.4, before = isShort ? line.duration * 0.25 : Self.lipsBefore, after = isShort ? 0.1 : Self.lipsAfter
        return (line.time + before ..< line.time + line.duration - after).contains(time) ? line : nil
    }
}

public extension FilmProject {
    /// Whether it is shown without voices.
    var isSilent: Bool { scenes.contains(where: \.isSilent) }

    /// The card that hides the picture at a film time.
    func card(at time: Double) -> TitleCard? {
        guard case let .scene(index, t, _, _) = moment(at: time), let line = scenes[index].card(at: t), let source = scenes[index].script.source else { return nil }
        let isForeign = source.language != Wording.language
        return TitleCard(words: line.text.said(in: source.language), language: source.language, meaning: isForeign ? line.text.said : nil)
    }

    /// Gives the actors of a silent film voices, or takes them away again. Their mouths move differently, so nothing shot before
    /// can be used.
    mutating func hear(_ voices: Bool) {
        guard scenes.contains(where: { $0.script.source?.isSilent == true && ($0.hasVoices == true) != voices }) else { return }
        for i in scenes.indices where scenes[i].script.source?.isSilent == true {
            scenes[i].hasVoices = voices ? true : nil
            scenes[i].restage()
        }
        premiere = nil
    }
}

// MARK: - The first crew

internal extension AutoCrew {
    /// The shots of the film, from where its camera stood.
    static func shoot(_ original: Original, state: StageState, performance: Performance) -> [Shot] {
        original.views.enumerated().map { i, view in
            var c = state.camera
            // The lenses are written down for the usual sensor. Another one sees the same picture through another lens.
            let (sensor, family) = (c.sensor, c.family)
            (c.sensor, c.family) = (SensorFormat.super35.id, .modern)
            c.position = view.eye
            c.aim(at: view.aim)
            c.roll = 0
            c.focalLength = view.lens
            c.focusDistance = Double(simd_distance(view.eye, view.aim))
            if (sensor, family) != (c.sensor, c.family) { c.refit(sensor: sensor, family: family) }
            return Shot(id: "\(Original.mark)\(i)", name: view.name, angle: view.angle, take: view.travel.flatMap { Self.ride(c, view, $0, performance) } ?? CameraTake(locked: c, duration: performance.duration), isPlayers: false)
        }
    }

    /// The camera of the film where it did not stand still.
    private static func ride(_ start: CameraState, _ view: Original.View, _ travel: Original.Travel, _ performance: Performance) -> CameraTake? {
        guard let begin = travel.at.time(in: performance) else { return nil }
        var take = CameraTake(base: start)
        for i in 0 ... Int((performance.duration * CameraTake.sampleRate).rounded(.up)) {
            let share = travel.share(Double(i) / CameraTake.sampleRate - begin)
            var c = start
            c.position = simd_mix(view.eye, travel.eye, SIMD3(repeating: share))
            let aim = simd_mix(view.aim, travel.aim, SIMD3(repeating: share))
            c.aim(at: aim)
            c.roll = 0
            c.focusDistance = Double(simd_distance(c.position, aim))
            take.record(c)
        }
        return take
    }

    /// The cuts of the film, on the lines of this performance.
    static func edit(like original: Original, _ work: SceneWork) -> [Cut] {
        guard let play = work.performance else { return [] }
        var cuts: [Cut] = []
        for cut in original.cuts {
            guard let time = cut.at.time(in: play), work.shot("\(Original.mark)\(cut.view)") != nil else { continue }
            let at = min(max(time, work.range.lowerBound), work.range.upperBound)
            if let last = cuts.last, at - last.time < 0.3 { cuts.removeLast() }
            if cuts.last?.shot != "\(Original.mark)\(cut.view)" { cuts.append(Cut(time: at, shot: "\(Original.mark)\(cut.view)")) }
        }
        return cuts
    }
}
