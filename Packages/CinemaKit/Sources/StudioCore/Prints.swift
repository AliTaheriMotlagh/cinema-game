import FilmScience
import StageModel

/// One film can hang on the projector in several ways: as it was, in a bath of dye, in the colours of its time, and as the camera on
/// our set sees it. The light and the pictures are the same each time. What changes is where people look, and what they believe.
public struct FilmPrint: Hashable, Identifiable, Sendable {
    /// The look that makes it.
    public let id: String
    public let name: String
    /// Where it comes from, and what it does to somebody who watches.
    public let why: String
    /// Whether the film itself looked like this. All the others are ours, and the player has to know that.
    public let isOriginal: Bool

    init(_ id: String, _ name: String, _ why: String, isOriginal: Bool = false) { (self.id, self.name, self.why, self.isOriginal) = (id, name, why, isOriginal) }

    static let amber = FilmPrint("amber", "Amber bath", "Around 1920 most films were dyed like this: yellow for a room where a lamp burns, blue for the night, red for a fire. Everybody could read it. For this film it is our idea.")
    static let moon = FilmPrint("moon", "Blue bath", "Blue meant night. The light in the picture has not changed at all, and still it is after midnight now. For this film it is our idea.")
    static let grey = FilmPrint("nitrate", "Black and white", "Only light and dark. Look at what is bright: that is where your eyes go first, and the film knows it.")
    static let twoStrips = FilmPrint("twostrip", "Two strips", "The colour of the twenties. The camera took one picture for red and one for green, so skin and wood look right, and a sky is never quite blue. Often only one scene of a film was shot like this.")
    static let threeStrips = FilmPrint("threestrip", "Three strips", "From 1935 on a whole film could be made like this, with a strip each for red, green and blue. It needed so much light that the set grew hot, and it cost so much that most films stayed black and white.")
    static let colour = FilmPrint("meadow", "In colour", "The colours of our set. Nobody wrote down the real ones. Watch your own eyes: they go to whatever is red or bright first, and only then to a face.")
}

public extension Story {
    /// The prints of a real film, the way it was first. A film of the player's own has the one that the player made.
    var prints: [FilmPrint] {
        guard let source else { return [] }
        let first = FilmPrint(look, "As the film was", (Self.reasons[id] ?? Self.reasons[source.film.id])?.said ?? "", isOriginal: true)
        let others: [FilmPrint] = source.isSilent ? [.grey, .amber, .moon, .twoStrips, .colour] : [.grey, .threeStrips, .colour]
        return [first] + others.filter { $0.id != look && !(look == "cloak" && $0.id == "moon") }
    }

    /// Why a film looked as it did, by the name it has among the classics.
    private static let reasons: [String: String] = [
        "haji": "The film is black and white. No colour helps anybody here, so light and dark have to do it: a black coat before a bright wall, and a white shirt under the black coat.",
        "general": "The copy that everybody can watch today is brown, like a photograph from the war it tells about. Whether people saw it brown in 1926 as well, we do not know.",
        "girlshy": "A comedy in black and white. What is funny here is a face, and what two hands do. Nothing coloured pulls your eyes away from them.",
        "safetylast": "The film is from 1923, and it is black and white. A joke needs a clear picture: you see at once who looks at whom.",
        "phantom": "This scene really looked like this. The whole picture is blue, so that everybody knew it was night. And on the first copies of 1925 the cloak of the Phantom was coloured red, by hand, on every single picture. You cannot look anywhere else.",
        "mask": "In the copy that everybody can watch today this scene is black and white. A white mask, a black coat, and darkness all round them: there is one thing in the picture to look at, and everybody waits for what is behind it.",
        "oath": "In the copy that everybody can watch today this scene is black and white. Her dress is the brightest thing down here, and his coat is as dark as the room. So one sees who belongs to this place and who does not.",
        "dracula": "The film is from 1931, and it is black and white. A white face over a black cape: the face seems to come down the stairs by itself, and the dark does the rest.",
        "frankenstein": "The film is from 1931, and it is black and white. Nearly everything is black: one lamp from the side is enough for a hand, a white coat and a few bands of metal. What you do not see in this room, you imagine.",
        "starisborn": "This film really was in colour, in 1937, when hardly any film was. Three strips of film ran through one camera at the same time, and the set needed far more light than for black and white. Look at it without the colours, and then look at her mouth again.",
        "citylights": "The film is from 1931, and it is black and white. Everything he wears is dark, and the rose is white. So your eyes find it in every picture, and they find his hand with it.",
        "friday": "The film is from 1940. Colour existed by then, but it cost so much that most films did without it. Here people talk faster than anywhere else, and nothing bright pulls your eyes away from them.",
        "doa": "The film is from 1950. Colour cost much more, and a story as dark as this one does not miss it: in black and white the night may be really black.",
        "livingdead": "There was no money for colour in 1968. Later the director said that it fitted well: the news on television was black and white too, and so it looks as if it had really happened.",
    ]
}

public extension FilmProject {
    /// The print on the projector. The first one is the film as it was made, here on this set, with whatever the player did to its colours.
    var print: FilmPrint? { script.prints.first { $0.id == printID } ?? script.prints.first }

    /// Hangs another print on the projector. The film stays the same film, and so do its reviews.
    mutating func project(_ print: FilmPrint) { printID = print.isOriginal ? nil : print.id }

    /// The grade that reaches the screen.
    var shown: Grade {
        guard let printID, script.prints.contains(where: { $0.id == printID }) else { return grade }
        var out = grade
        (out.look, out.lookStrength) = (printID, 1)
        return out
    }
}
