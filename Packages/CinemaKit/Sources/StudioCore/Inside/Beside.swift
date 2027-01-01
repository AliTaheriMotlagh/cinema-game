import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// The film, and what somebody has made of it, at one and the same moment. Laid beside each other they show what a change does, far better than one after
/// the other: nobody remembers a picture as exactly as they believe.
public struct Beside: Sendable {
    /// One of the two: what its camera sees, how everybody plays there, and what it does to people.
    public struct Side: Sendable {
        public var setup: Setup
        public var play: Performance
        public var time: Double
        public var felt: Impression
        /// Where everybody is.
        var people: People
    }

    /// A needle that stands elsewhere than in the film, in words.
    public struct Shift: Hashable, Identifiable, Sendable {
        public var id: String
        public var name: String
        public var film: String
        public var mine: String
    }

    /// What the player has changed, each thing with the reason for it.
    public let changes: [Variation]
    /// Whom their picture stays with, where it stays with somebody.
    public let about: String?
    private let scene: InsideScene
    private let troupe: Troupe
    private let mine: Keepsake

    public init?(_ scene: InsideScene, _ troupe: Troupe, _ mine: Keepsake) {
        guard scene.work.performance != nil else { return nil }
        (self.scene, self.troupe, self.mine) = (scene, troupe, mine)
        let version = scene.settled(mine.version)
        changes = Variation.Station.allCases.compactMap { version[$0] == Version.film ? nil : scene.variation($0, version[$0]) }
        about = version.about.map { scene.story.character($0).said }
    }

    /// The film or one's own version at a moment, which is a share of the whole scene.
    public func side(isMine: Bool, at share: Double) -> Side? {
        Self.side(scene, troupe, isMine ? mine : Keepsake(version: Version()), at: share)
    }

    /// Any version of a scene at a moment.
    static func side(_ scene: InsideScene, _ troupe: Troupe, _ one: Keepsake, at share: Double) -> Side? {
        let version = one.version, range = scene.work.range, time = range.lowerBound + min(1, max(0, share)) * (range.upperBound - range.lowerBound)
        guard let play = scene.play(version) else { return nil }
        let people = scene.people(troupe, at: time, play: play), marks = scene.people(troupe, at: range.lowerBound, play: play)
        var setup = scene.setup(version, at: time, people: people, marks: marks, exposure: one.exposure)
        let felt = scene.impression(setup, scene.settled(version), people: people, about: scene.subject(version, at: time)), hidden = scene.hidden(version, at: time)
        setup.state.actors.removeAll { hidden.contains($0.id) }
        setup.state.struck.formUnion(scene.struck(for: setup.camera))
        return Side(setup: setup, play: play, time: time, felt: felt, people: people)
    }

    /// What the change does to whoever looks at it, one line for every needle that says another word now.
    public static func shifts(_ film: Side, _ mine: Side) -> [Shift] {
        Impression.Needle.allCases.compactMap { needle in
            let was = needle.word(film.felt[needle]), now = needle.word(mine.felt[needle])
            return was == now ? nil : Shift(id: needle.rawValue, name: needle.name.said, film: was.said, mine: now.said)
        }
    }
}
