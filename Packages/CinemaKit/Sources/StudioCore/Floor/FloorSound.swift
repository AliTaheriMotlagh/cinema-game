import FilmScience
import Foundation
import simd
import SoundLab
import StageModel

public extension FloorWorld.Noise {
    /// What it sounds like.
    func audio(_ kit: SoundKit, seed: UInt64 = 1) -> Audio {
        switch self {
        case .bell: Foley.bell(isLong: true)
        case .bells: Foley.bell(isLong: false)
        case .breaker: kit.effect(.switch)
        case .clap: Foley.clap(seed: seed)
        case .radio: kit.effect(.radio)
        case .tape: Foley.tape(seed: seed)
        case .lift: Foley.load(isUp: true, seed: seed)
        case .put: Foley.load(isUp: false, seed: seed)
        case .powder: Foley.powder(seed: seed)
        case .shutter: kit.effect(.shutter)
        case .thunder: kit.effect(.thunder)
        case .plane: Foley.plane(seconds: 7, seed: seed)
        case .rustle: Foley.thump()
        case .fridge: kit.effect(.fridge)
        case .hammer: Foley.hammer(seed: seed)
        case .trolley: Foley.track()
        case .creak: kit.effect(.creak)
        case .crash: Foley.crash()
        case .ring: Foley.mobile()
        case .tune: Foley.tune()
        }
    }
}

public extension FloorWorld {
    /// What the floor is made of at a place: the boards of a room, or the concrete of the studio round it.
    func surface(at place: SIMD3<Float>) -> Foley.Surface {
        guard let hall = manifest.hall else { return Foley.Surface.of(set: manifest.id) }
        let isInside = place.x > hall.roomLow.x && place.x < hall.roomHigh.x && place.z > hall.roomLow.z && place.z < hall.roomHigh.z
        return isInside ? Foley.Surface.of(set: manifest.id) : .concrete
    }

    /// How somebody speaks who feels like this: the cast plays it, the crew only means it.
    static func delivery(_ emotion: Emotion, of person: String) -> Delivery {
        let isPlaying = person == player || person == ScenePlay.partner || person.hasPrefix("cast.")
        return Delivery.feeling(emotion.rawValue).played(isPlaying ? 1 : 0.6)
    }
}

/// What one hears of a studio between two takes: the next set is being built somewhere, a stand comes down, a radio speaks.
/// When the red lamp burns, everybody holds their breath, and so does this.
public struct StudioLife: Sendable {
    public struct Sound: Sendable, Hashable {
        public var noise: FloorWorld.Noise
        public var place: SIMD3<Float>
        public var gain: Float
    }

    private var dice: Dice
    private var wait: Float

    public init(seed: Int) {
        dice = Dice(seed: UInt64(max(1, seed)))
        wait = 5
    }

    /// The next sound, when it is time for one.
    public mutating func step(_ dt: Float, _ world: FloorWorld) -> Sound? {
        guard !world.isRolling, !world.isRedLit else {
            // After the cut it takes a moment until somebody picks up a hammer again.
            wait = max(wait, 3)
            return nil
        }
        wait -= dt
        guard wait <= 0 else { return nil }
        wait = 4 + 9 * Float(dice.share())
        let isStudio = world.manifest.hall != nil
        let all: [FloorWorld.Noise] = isStudio ? [.hammer, .hammer, .trolley, .put, .tape, .radio, .creak] : [.put, .tape, .radio, .trolley]
        let noise = all[min(all.count - 1, Int(dice.share() * Double(all.count)))]
        // From somewhere far off, where nobody stands and works.
        let round = Float(dice.share()) * 2 * Float.pi, far = 7 + 5 * Float(dice.share())
        let place = SIMD3(world.place.x + cos(round) * far, 1.2, world.place.y + sin(round) * far)
        return Sound(noise: noise, place: place, gain: noise == .radio ? 0.3 : 0.55)
    }
}
