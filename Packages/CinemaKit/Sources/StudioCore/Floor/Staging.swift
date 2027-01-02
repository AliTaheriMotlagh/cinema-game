import FilmScience
import simd
import StageModel

/// Where people go while a scene is played, and what each of them wants. The script says the words; this is what a director
/// and the actors find out on the floor.
public struct Staging: Hashable, Sendable {
    public struct Move: Hashable, Sendable {
        /// The beat with whose last word it begins.
        public var after: Int
        public var part: String
        /// A mark of the set.
        public var mark: String
        /// What to sit down on there.
        public var seat: String?

        init(after: Int, _ part: String, _ mark: String, sits seat: String? = nil) { (self.after, self.part, self.mark, self.seat) = (after, part, mark, seat) }
    }

    public var moves: [Move]
    /// What the director tells each part before the first take: a want, and something in the way of it.
    public var wants: [String: String]
    /// What the bodies do in the film while a line or a silence is played, by the number of the beat.
    public var acts: [Int: Act] = [:]
    /// Parts who begin as their mark looks, even when that is a wall. Everybody else looks at their partner.
    public var averted: Set<String> = []
    /// Marks at which somebody turns their back on the other one, because the film wants it. Everywhere else one walks up to somebody to look at them.
    public var backs: Set<String> = []
    /// How somebody sits or stands at a mark for as long as they stay there: both arms on the table.
    public var rests: [String: Act] = [:]
    /// The face that a part shows from the beginning, if whoever plays it has more than one.
    public var wears: [String: String] = [:]
    public var extras: [Extra] = []
    /// How fast somebody walks, by the number of the beat, when it is not as everybody does.
    public var gaits: [Int: ActorTrack.Gait] = [:]
    /// Walks during which the next beat begins.
    public var together: Set<Int> = []
    /// What is heard in the film besides words and steps.
    public var noises: [Noise] = []

    public struct Noise: Hashable, Sendable {
        public var sound: String
        public var at: Original.Moment
        /// Louder or softer than it was recorded, in dB.
        public var gain: Double

        init(_ sound: String, _ at: Original.Moment, gain: Double = 0) { (self.sound, self.at, self.gain) = (sound, at, gain) }
    }

    /// Somebody who is in the room, has work of their own and never says a word.
    public struct Extra: Hashable, Sendable {
        public var id: String
        public var cast: String
        public var mark: String
        /// Who that is, for the lists and for whoever asks.
        public var role: String
        /// What they do, from the beat on with which it begins.
        public var acts: [Int: Act]
        /// The marks they go to beside somebody who walks, by the number of that beat.
        public var steps: [Int: String]
        /// The dye of what they wear.
        public var clothes = RGB.one
        /// From where a small lamp of their own reaches them, in degrees from where they look. Most stand in the light of the room.
        public var lamp: Double?

        init(_ id: String, _ role: String, played cast: String, at mark: String, goes steps: [Int: String] = [:], clothes: RGB = .one, lamp: Double? = nil, _ acts: [Int: Act]) {
            (self.id, self.role, self.cast, self.mark, self.steps, self.acts, self.clothes, self.lamp) = (ActorState.extra + id, role, cast, mark, steps, acts, clothes, lamp)
        }
    }

    public func move(of part: String, after beat: Int) -> Move? { moves.first { $0.part == part && $0.after == beat } }

    public static func of(_ scene: String) -> Staging { all[scene] ?? films[scene] ?? Staging(moves: [], wants: [:]) }

    static let all: [String: Staging] = [
        "reel1": Staging(moves: [
            Move(after: 1, "a", "window"), Move(after: 3, "b", "shelf"), Move(after: 6, "b", "visitor"), Move(after: 6, "a", "desk"),
        ], wants: [
            "a": "You are Harlan. She knows something. You want her to go without asking a second time.",
            "b": "You are Vera. You know that he has the reel. You want to hear him say it.",
        ]),
        "reel2": Staging(moves: [Move(after: 4, "b", "mouth")], wants: [
            "a": "You are Harlan. You have brought the reel. She has to take it before you change your mind.",
            "b": "You are Vera. He is afraid. You want him to stay until it is over.",
        ]),
        "inventory1": Staging(moves: [
            Move(after: 0, "a", "table"), Move(after: 2, "b", "window"), Move(after: 4, "a", "sofa", sits: "sofa.left"), Move(after: 6, "b", "centre"),
        ], wants: [
            "a": "You are Nell. You want to be through with the list before you start to cry.",
            "b": "You are Danny. There is one thing you want, and it is not on the list.",
        ]),
        "salt1": Staging(moves: [Move(after: 2, "b", "fire")], wants: [
            "a": "You are June. You want him gone before he looks under the cover.",
            "b": "You are Cole. You want one look under that cover, and you smile while you wait.",
        ]),
        "salt2": Staging(moves: [], wants: [
            "a": "You are June. You want to tell somebody at last, and he is the wrong one.",
            "b": "You are Cole. She has to believe that you will not run.",
        ]),
        "notes1": Staging(moves: [Move(after: 3, "a", "a"), Move(after: 5, "b", "deep")], wants: [
            "a": "You are Pip. You want a bigger part, even if it is a dead one.",
            "b": "You are Baum. You want him to lie down and be quiet.",
        ]),
        "chair1": Staging(moves: [Move(after: 4, "a", "window"), Move(after: 6, "b", "chair", sits: "armchair")], wants: [
            "a": "You are Ada. You want to know who stands in your flat, and you do not want to scream.",
            "b": "You are Mister Linden. You want your chair back where the light is.",
        ]),
        "chair2": Staging(moves: [Move(after: 2, "a", "window")], wants: ["a": "You are Ada. You want him to answer, and nobody is there."]),
        "cafe1": Staging(moves: [Move(after: 8, "a", "across")], wants: [
            "a": "You are Lena. You have watched him for months. You want to ask, and you do not want to hurt him.",
            "b": "You are Jonas. You want to be left alone with two cups. You are glad that she stays.",
        ]),
        "cafe2": Staging(moves: [Move(after: 6, "a", "end")], wants: [
            "a": "You are Lena. He has come on the wrong day. You want to know whether it is because of you.",
            "b": "You are Jonas. You want to do something for the first time, and nobody should make a fuss about it.",
        ]),
        "inter1": Staging(moves: [Move(after: 6, "a", "mirror")], wants: [
            "a": "You are Sorel. Something is wrong with this confession. You want to find out what before he smiles again.",
            "b": "You are Page. You need her as your witness. Keep her in this room, and stay polite.",
        ]),
        "inter2": Staging(moves: [Move(after: 3, "a", "left")], wants: [
            "a": "You are Sorel. He has used you. You want one sentence from him that you can use.",
            "b": "You are Page. You have won already. Do not let her see how much you enjoy it.",
        ]),
        "ward1": Staging(moves: [Move(after: 6, "b", "deep")], wants: [
            "a": "You are Emil. You want to stay at this door for a while, and you do not want to beg.",
            "b": "You are Nadia. You know the rules. You want a reason to forget them.",
        ]),
        "yard1": Staging(moves: [], wants: [
            "a": "You are the father. You have waited for this evening for ten years. She must not see it.",
            "b": "You are Shirin. You want him to ask why you have come. He is not going to ask.",
        ]),
        "yard2": Staging(moves: [Move(after: 4, "b", "beside")], wants: [
            "a": "You are the father. You want to close a gate and not talk about it.",
            "b": "You are Shirin. You want to hear what he has never told you.",
        ]),
        "school1": Staging(moves: [Move(after: 6, "a", "window")], wants: [
            "a": "You are Mister Hale. You want that car to go away, and you have to stay polite.",
            "b": "You are Mrs. Moss. You want to know how much he has understood.",
        ]),
        "roof1": Staging(moves: [Move(after: 0, "a", "door"), Move(after: 2, "a", "vents"), Move(after: 6, "b", "edge")], wants: [
            "a": "You are Max. You want to get off this roof alive, and you have one thing to sell: the truth.",
            "b": "You are Cleo. You want to know who has the necklace, and he has to be a little afraid.",
        ]),
        "sides1": Staging(moves: [Move(after: 6, "a", "window")], wants: [
            "a": "You are Parviz. You want to win this with a joke. You are the only one who does not think that it is funny.",
            "b": "You are Mansour. For thirty-one years you have waited behind him. Today you want one thing with your name on it.",
        ]),
        "key1": Staging(moves: [Move(after: 7, "a", "beside")], wants: [
            "a": "You are Nima. You want to be rid of this key before it is dark, and you may not be rude to an old man.",
            "b": "You are the old man. Nobody has sat with you all day. You know at once whose key that is, and you say it as late as you can.",
        ]),
        "lamp1": Staging(moves: [Move(after: 7, "b", "front")], wants: [
            "a": "You are Yunes. You want her to be quiet, and you want to be forgiven, in that order.",
            "b": "You are Parvaneh. You want to be angry with somebody, and one after the other they turn out to be kind.",
        ]),
        "other1": Staging(moves: [Move(after: 6, "a", "deep")], wants: [
            "a": "You are Omid. You want to go before she throws you out. You would give anything to stay.",
            "b": "You are Dina. You want to know whether you have been cheated, or whether he is simply good.",
        ]),
        "calls1": Staging(moves: [Move(after: 6, "b", "chairs")], wants: [
            "a": "You are Mister Sabet. You have understood long ago. You want to do your work until the end of the shift.",
            "b": "You are Mina. You want to hand over a letter and go home. He makes it difficult, because he is not angry.",
        ]),
        "sugar1": Staging(moves: [Move(after: 6, "a", "table")], wants: [
            "a": "You are Leili. You want to know how bad it is, and no word may sound like it.",
            "b": "You are Kian. You want your sister to pay the man at the garage, and you may not ask.",
        ]),
        "drip1": Staging(moves: [Move(after: 6, "b", "cabinet")], wants: [
            "a": "You are Mrs. Farahani. You want money for this ceiling, and you will not raise your voice once.",
            "b": "You are Mister Shams. It is your water. You want to leave this flat without having said so.",
        ]),
        "linen1": Staging(moves: [Move(after: 6, "b", "centre")], wants: [
            "a": "You are Aghdas. You will help him, that was never the question. First you want him to see you.",
            "b": "You are Doctor Rastin. You want a bed for your mother. You have not had to ask for anything in twenty years.",
        ]),
        "first1": Staging(moves: [], wants: [
            "a": "You are Sara. You want to get through this sentence without crying, so that you can say it tomorrow.",
            "b": "You are Milad. You want her to stay. Tonight you play somebody who may say so.",
        ]),
        "window1": Staging(moves: [], wants: [
            "a": "You are Pouya. You want her to see it too, because then you are not mad.",
            "b": "You are Hana. You want to go back to bed. Then you want him to come away from that window.",
        ]),
    ]
}
