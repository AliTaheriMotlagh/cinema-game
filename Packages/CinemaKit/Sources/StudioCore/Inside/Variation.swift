import FilmScience
import Foundation
import StageModel
import Wording

/// One way to do one thing about a scene, and what it does to whoever watches. The words are for somebody who has never been on a
/// set, so they say what one feels first, and what the trade makes of it afterwards.
public struct Variation: Hashable, Identifiable, Sendable {
    /// What can be changed about a scene, by whoever does it on a set.
    public enum Station: String, Codable, CaseIterable, Identifiable, Sendable {
        case light, camera, lens, move, hour, print, acting, cuts

        public var id: String { rawValue }

        public var name: String {
            switch self {
            case .light: "Light"
            case .camera: "Camera|the machine"
            case .lens: "Lens"
            case .move: "Movement|of a camera"
            case .hour: "Hour and air"
            case .print: "Colour|of a film"
            case .acting: "Acting"
            case .cuts: "Cuts"
            }
        }

        /// Under a key there is room for one short word.
        public var short: String {
            switch self {
            case .move: "Moves|of a camera"
            case .hour: "Hour|on a key"
            case .acting: "Acting|on a key"
            default: name
            }
        }

        /// What one asks oneself there.
        public var question: String {
            switch self {
            case .light: "Where does the light come from?"
            case .camera: "Where do we look from?"
            case .lens: "How much of the room comes along?"
            case .move: "What does the camera do meanwhile?"
            case .hour: "When is it, and what is in the air?"
            case .print: "What does the audience see of the colours?"
            case .acting: "How much do they show?"
            case .cuts: "Whom do we see, and how long?"
            }
        }

        public var symbol: String {
            switch self {
            case .light: "lightbulb.fill"
            case .camera: "video.fill"
            case .lens: "camera.aperture"
            case .move: "move.3d"
            case .hour: "cloud.sun.fill"
            case .print: "paintpalette.fill"
            case .acting: "theatermasks.fill"
            case .cuts: "scissors"
            }
        }
    }

    public let station: Station
    /// The name of the way. `film` leaves everything as it was.
    public let way: String
    public let name: String
    public let why: String

    public var id: String { "\(station.rawValue).\(way)" }
    public var isFilm: Bool { way == Version.film }

    init(_ station: Station, _ way: String, _ name: String, _ why: String) { (self.station, self.way, self.name, self.why) = (station, way, name, why) }

    // MARK: Light

    /// The way of a lamp that goes where the player goes.
    public static let hand = "hand"

    static let light: [Variation] = [
        Variation(.light, "front", "From the front", "No shadow tells you how deep an eye lies or how long a nose is. The face is flat and friendly, and it hides nothing. News, comedies and passport pictures look like this."),
        Variation(.light, "side", "From the side", "One half of the face is missing, and so you begin to ask what is in it. Whoever has two minds, or a secret, stands in a light like this."),
        Variation(.light, "below", "From below|the light", "In life light hardly ever comes from the floor, only from a fire or a torch. The shadows go the wrong way, and everybody feels it before they know why."),
        Variation(.light, "behind", "From behind", "Only an edge is left. You see that somebody is there, and not what they feel. Good for a stranger, and for whoever must not be known yet."),
        Variation(.light, "above", "From above|the light", "The eyes lie in two black holes, and you cannot read them any more. Somebody looks tired, or guilty, or as if they had decided something."),
        Variation(.light, hand, "In your own hand", "Now you carry the lamp yourself, and the small picture shows what it does. Walk round them once: from the front a face is flat, from the side it gets a nose, and from behind only an edge is left. And go twice as far away: only a quarter of the light arrives."),
    ]

    // MARK: Camera

    static let camera: [Variation] = [
        Variation(.camera, "low", "Looking up", "You look up, as a child looks at a grown-up. Whoever stands there looks tall and sure of it. The ceiling comes into the picture too, and the room gets tight."),
        Variation(.camera, "high", "Looking down", "You look down, and they get small. There is a lot of floor round them, and nobody who helps. Good for whoever has just lost."),
        Variation(.camera, "near", "Very near", "Nothing but a face. The smallest thing that it does is as big as a house. Keep it for the moment that counts, because afterwards there is nowhere left to go."),
        Variation(.camera, "far", "Far away", "One person, and a lot of room. From here somebody looks lonely, or funny. The same fall hurts from near and makes people laugh from afar."),
        Variation(.camera, "tilted", "Tilted", "The floor is not level any more, and your stomach knows it before you do. Somebody lies, or is dizzy, or the world has come off its hinges."),
        Variation(.camera, "shoulder", "Over a shoulder", "You stand behind one of them and look at the other. You are part of the talk, and you see how near they are to each other."),
        Variation(.camera, "eyes", "Through the other one’s eyes", "Now you are one of them. The other one looks right at you, and whatever they want, they want it from you."),
    ]

    // MARK: Lens

    static let lens: [Variation] = [
        Variation(.lens, "wide", "Wide, from near", "The face is as large as before, and behind it there is suddenly the whole room. A wide lens lets near things grow and far things run away. A step towards you becomes a jump."),
        Variation(.lens, "long", "Long, from far", "The face is as large as before, but the room has gone. A long lens brings the wall up close and makes it soft. One person is left, and nothing else to look at."),
    ]

    // MARK: Movement

    static let move: [Variation] = [
        Variation(.move, "push", "Slowly closer", "The camera comes a little nearer with every second, and so slowly that nobody notices it. They only notice that it is getting serious. Often it begins when somebody has an idea."),
        Variation(.move, "pull", "Slowly away", "The camera rolls backwards, and the room grows round somebody. They have not moved at all, and still they are more alone with every second. Many films end like this."),
        Variation(.move, "vertigo", "Dolly zoom", "The camera rolls in, and the lens opens just as fast. The face stays as large as it was, and the wall behind it runs away. It became famous in “Vertigo”, and it means that somebody loses the ground under their feet."),
        Variation(.move, "circle", "Round them", "The camera rolls round somebody in an arc. Whatever stands behind them glides past, and they stay in the middle. For this moment the world turns round them."),
        Variation(.move, "hand", "On the shoulder", "Somebody carries the camera, and it breathes with them. Nothing is quite steady, so it looks as if it had really happened and somebody had just been there. News and war films look like this."),
        Variation(.move, "whip", "Whip pan", "The camera tears round, and for a moment everything is a smear. When it stops, we look at somebody else. The cut hides in the smear, and the scene gets fast and a little mad."),
    ]

    // MARK: Hour and air

    static let hour: [Variation] = [
        Variation(.hour, "morning", "Early morning", "The sun is low and comes in from the side. Long shadows, cool air. Something begins, and nobody has done anything wrong yet."),
        Variation(.hour, "noon", "Noon", "The sun stands high. Short shadows, hard edges, dark eyes. Nobody can hide, and nobody looks good. That is why many crews have their lunch now."),
        Variation(.hour, "evening", "The last sun", "Low and golden, and it lasts for twenty minutes. Whoever wants it rehearses all day and shoots one take. It looks like something that ends."),
        Variation(.hour, "dusk", "The blue hour", "The sun has gone, and the sky still gives a little. For a quarter of an hour the sky and a lamp are equally strong. That is why everybody on a set runs now."),
        Variation(.hour, "night", "Night", "The sky is black, and a few lamps have to do it all. The words have not changed, but now they sound like a secret."),
        Variation(.hour, "fog", "Fog", "What is far away disappears, and light gets a body. You see less, so you begin to imagine things. It costs very little, and it works every time."),
        Variation(.hour, "smoke", "Smoke in the air", "Every crew has a small machine for it. Now one can see the light itself on its way through the room. The air looks thick, and so does the trouble."),
        Variation(.hour, "rain", "After the rain", "Wet ground is a mirror, and every lamp burns twice. That is why streets in films are so often wet, although nobody in them has an umbrella."),
    ]

    // MARK: Acting

    static let acting: [Variation] = [
        Variation(.acting, "smaller", "Smaller", "Hardly anything happens in the face. In front of a lens that is enough: people lean forward and look for what somebody hides."),
        Variation(.acting, "bigger", "Bigger", "This is for the last row of a theatre. Before films could speak, a face had to say it all, and many old films are played like this. From near it is soon too much."),
    ]

    // MARK: Cuts

    static let cuts: [Variation] = [
        Variation(.cuts, "never", "Not at all", "One picture from the first word to the last. You choose yourself where to look, and you feel that it really happens now. It only works when the actors carry it."),
        Variation(.cuts, "speaker", "To whoever speaks", "The picture always goes to the one who speaks. Everybody understands it, and nobody is surprised. Television works like this when it has no time."),
        Variation(.cuts, "listener", "To whoever listens", "You hear one of them and see the other. What a sentence means, you read in the face that it hits."),
        Variation(.cuts, "fast", "All the time", "A new picture before you are done with the last one. Your heart beats faster, although nothing has happened. After a minute you stop looking."),
    ]
}

/// A scene as somebody wants to have it: which way they have chosen at each station. Where they have chosen nothing it is as in the film.
public struct Version: Codable, Hashable, Sendable {
    public static let film = "film"

    private var ways: [String: String] = [:]
    /// The part that the camera stays with. Without one it goes to whomever the cuts go to.
    public var about: String?
    /// Where the player held the lamp, for whoever has it in their own hand.
    public var lamp: SIMD3<Float>?

    public init(about: String? = nil) { self.about = about }

    public subscript(_ station: Variation.Station) -> String {
        get { ways[station.rawValue] ?? Self.film }
        set {
            ways[station.rawValue] = newValue == Self.film ? nil : newValue
            if station == .light, newValue != Variation.hand { lamp = nil }
        }
    }

    /// Nobody has touched it.
    public var isFilm: Bool { ways.isEmpty }
    public var changed: [Variation.Station] { Variation.Station.allCases.filter { self[$0] != Self.film } }
}
