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

    public func move(of part: String, after beat: Int) -> Move? { moves.first { $0.part == part && $0.after == beat } }

    public static func of(_ scene: String) -> Staging { all[scene] ?? Staging(moves: [], wants: [:]) }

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
            Move(after: 0, "a", "table"), Move(after: 2, "b", "window"), Move(after: 4, "a", "sofa", sits: "sofa"), Move(after: 6, "b", "centre"),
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
    ]
}
