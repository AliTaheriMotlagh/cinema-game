/// One sound of a language as the voices know it, or a mark that stands between two of them.
public struct Sound: Hashable, Sendable {
    public var symbol: String
    /// 0 none, 1 the strongest of its word, 2 the second.
    public var stress = 0
    /// Which word of the line it belongs to. Marks belong to none.
    public var word: Int?

    public init(_ symbol: String, stress: Int = 0, word: Int? = nil) {
        self.symbol = symbol
        self.stress = stress
        self.word = word
    }

    static let start = Sound("<bos>"), end = Sound("<eos>"), gap = Sound("<sp>")

    /// The order of these lists is the order of the numbers inside the voices.
    static let marks = ["<pad>", "<bos>", "<eos>", "<sp>", "<unk>", ",", ".", "?", "!", ";", ":", "\"", "'", "(", ")", "—", "…"]
    private static let consonants = ["p", "b", "t", "d", "k", "ɡ", "f", "v", "θ", "ð", "s", "z", "ʃ", "ʒ", "h", "m", "n", "ŋ", "l", "ɹ", "j", "w", "tʃ", "dʒ", "ɾ", "ʔ"]
    private static let vowels = [
        "ə", "ɐ", "ɚ", "ᵻ", "ɪ", "i", "iː", "ɛ", "æ", "ʌ", "ɑː", "ɔ", "ɔː", "ʊ", "uː", "ɜː", "eɪ", "aɪ", "ɔɪ", "oʊ", "aʊ", "iə", "oː",
        "ɑːɹ", "ɔːɹ", "oːɹ", "ɪɹ", "ɛɹ", "ʊɹ", "aɪɚ", "aɪə", "əl", "n̩",
    ]
    private static let persianConsonants = ["q", "x", "r"], persianVowels = ["a", "e", "o", "u", "ɑ"]

    /// The English voices know 76 of them, and the Persian ones eight more.
    static func table(_ size: Int) -> [String] {
        size > marks.count + consonants.count + vowels.count ? marks + consonants + persianConsonants + vowels + persianVowels : marks + consonants + vowels
    }

    private static let vowelSet = Set(vowels + persianVowels), consonantSet = Set(consonants + persianConsonants), markSet = Set(marks.dropFirst(5))

    public var isVowel: Bool { Self.vowelSet.contains(symbol) }
    public var isPhone: Bool { isVowel || Self.consonantSet.contains(symbol) }
    /// A comma, a full stop and the like, where a voice may rest.
    public var isMark: Bool { Self.markSet.contains(symbol) }

    /// The form of the mouth, by the names that StageModel gives them.
    public var mouth: String {
        switch symbol {
        case "p", "b", "m": "pp"
        case "f", "v": "ff"
        case "θ", "ð": "th"
        case "t", "d", "ɾ": "dd"
        case "k", "ɡ", "q", "x": "kk"
        case "ʃ", "ʒ", "tʃ", "dʒ": "ch"
        case "s", "z": "ss"
        case "n", "ŋ", "l", "əl", "n̩": "nn"
        case "ɹ", "r", "ɚ", "ɜː": "rr"
        case "ɑː", "ʌ", "æ", "a", "aɪ", "ɑːɹ", "aɪɚ", "aɪə", "ɐ": "aa"
        case "ɛ", "e", "eɪ", "ə", "ɛɹ", "ᵻ": "ee"
        case "ɪ", "i", "iː", "j", "ɪɹ", "iə": "ih"
        case "ɔ", "ɔː", "oʊ", "ɔɪ", "o", "ɑ", "oː", "ɔːɹ", "oːɹ", "aʊ": "oh"
        case "ʊ", "uː", "u", "w", "ʊɹ": "ou"
        default: "silence"
        }
    }
}
