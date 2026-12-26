import FilmScience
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
