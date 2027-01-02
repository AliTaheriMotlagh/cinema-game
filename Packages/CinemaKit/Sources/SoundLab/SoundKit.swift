import FilmScience
import Foundation

/// Every sound the game can make. Recordings come from files and are read when first asked for;
/// whatever has no recording, or no file, is made by hand, so nothing is ever silent.
public final class SoundKit: @unchecked Sendable {
    public typealias Reader = @Sendable (String) -> Recording?

    /// Single sounds, named after what makes them.
    public enum Effect: String, CaseIterable, Sendable {
        case telephone, thunder, powercut, `switch`, splice, stamp, register, tick, shutter, applause, radio, letter, plane, generator, fridge, creak, door, fire
        case page1, page2, page3, page4, page5

        /// A sheet turned over, never quite the same way twice.
        public static func page(_ seed: Int) -> Effect { [.page1, .page2, .page3, .page4, .page5][abs(seed) % 5] }
    }

    private let read: Reader
    private let listing: Data?
    private let lock = NSLock()
    /// Guarded by the lock.
    private var sounds: [String: Audio] = [:]
    private var players: Orchestra?
    private var hasLooked = false

    /// `listing` names the orchestra's recordings; `read` opens any file of the sound folder.
    public init(listing: Data? = nil, read: @escaping Reader = { _ in nil }) {
        self.listing = listing
        self.read = read
    }

    /// Looks a sound up, or reads it once. Holding the lock while reading means that nobody reads the same file twice.
    private func recorded(_ name: String) -> Audio? {
        lock.lock()
        defer { lock.unlock() }
        if let known = sounds[name] { return known }
        guard let file = read(name), file.rate == Audio.rate, !file.left.isEmpty else { return nil }
        let audio = Audio(left: file.left, right: file.right)
        sounds[name] = audio
        return audio
    }

    /// The players, called in the first time that somebody wants music.
    public var orchestra: Orchestra? {
        lock.lock()
        defer { lock.unlock() }
        if !hasLooked {
            hasLooked = true
            players = listing.flatMap { Orchestra(listing: $0, read: read) }
        }
        return players
    }

    /// Lets go of every recording. Whoever asks for one again reads it again.
    public func rest() {
        lock.lock()
        defer { lock.unlock() }
        (sounds, players, hasLooked) = ([:], nil, false)
    }

    public func effect(_ effect: Effect) -> Audio {
        recorded("effects/\(effect.rawValue).flac") ?? Foley.made(effect)
    }

    public func footstep(_ surface: Foley.Surface, seed: UInt64) -> Audio {
        let name = switch surface {
        case .wood: "wood"
        case .concrete, .wet: "concrete"
        case .sand: "sand"
        }
        var dice = Dice(seed &+ 177)
        guard let step = recorded("effects/step-\(name)\(seed % 5).flac") else { return Foley.footstep(surface, seed: seed) }
        // Nobody steps equally hard twice.
        let weight = dice.pick(0.75 ... 1.05)
        guard surface == .wet else { return step.scaled(weight) }
        let splash = Foley.splash(seed: seed)
        var out = Audio(seconds: max(step.duration, splash.duration + 0.02))
        out.add(step, at: 0, gain: weight)
        out.add(splash, at: 0.012)
        return out
    }

    /// The sound of a place when nobody speaks.
    public func bed(set: String, isNight: Bool, seconds: Double = 14) -> Audio {
        let set = set.setFamily, name = switch set {
        case "office", "living", "desert": "\(set)-\(isNight ? "night" : "day")"
        case "alley": "alley"
        // A recording of a place like it, and on top of that what only this one has: cups, a lamp that hums, a projector, a heart behind a door.
        case "cafe": "office-\(isNight ? "night" : "day")"
        case "school": "living-\(isNight ? "night" : "day")"
        case "yard", "florist": "desert-day"
        case "bureau", "parlour": "living-\(isNight ? "night" : "day")"
        case "roof": "alley"
        default: "stage"
        }
        // No recording has a crowd like this one in it.
        if set == "premiere" { return Ambience.bed(set: set, isNight: isNight, seconds: seconds) }
        guard let bed = recorded("beds/\(name).flac") else { return Ambience.bed(set: set, isNight: isNight, seconds: seconds) }
        var out = bed
        // The living room has a clock, and everyone who ever recorded there knows it.
        if ["cafe", "school", "yard", "roof", "interview", "ward", "cinema", "vault", "castle", "tower", "florist"].contains(set) { out.add(Ambience.bed(set: set, isNight: isNight, seconds: out.duration, isBare: true), at: 0) }
        if set == "living" || set == "parlour" { for i in stride(from: 0.0, to: out.duration - 0.2, by: 1) { out.add(Ambience.tick(Int(i).isMultiple(of: 2)), at: i, gain: 0.05) } }
        return out.duration < seconds ? out.looped(to: seconds) : out
    }

    /// Sounds a cue sheet can ask for by name.
    public func named(_ name: String, surface: Foley.Surface = .wood, seed: UInt64 = 1) -> Audio {
        switch name {
        case "shutter": effect(.shutter)
        case "plane": effect(.plane)
        case "step": footstep(surface, seed: seed)
        default: Foley.named(name, surface: surface, seed: seed)
        }
    }

    public func score(_ settings: ScoreSettings, seconds: Double) -> Audio { Score.render(settings, seconds: seconds, orchestra: orchestra) }

    /// A few bars when a job on the set is over.
    public func close(isGood: Bool) -> Audio { Score.render(Score.close(isGood: isGood), seconds: 5, orchestra: orchestra) }

    /// The tune the game opens with.
    public func theme() -> Audio { Score.render(Score.theme, seconds: Score.themeLength, orchestra: orchestra) }
}
