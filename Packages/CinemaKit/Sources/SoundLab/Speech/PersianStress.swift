import Foundation

/// Where a Persian word is strong. Nouns and adjectives bear the stress on their last vowel, and whatever leans on them bears
/// none: "suratash", her face, is surÁt with a small ash behind it, and "xube", it is good, is xÚb with a small e.
/// Verbs bear it early: némixām, bézār, geréftam. Without this everybody sounds like a guest who learned the words from a list.
struct PersianStress: Sendable {
    /// Words that are one piece, although some of them look as if an ending leaned on them: "daste" is a bunch, not "it is a hand".
    private let whole: Set<String>

    init(whole: Set<String>) { self.whole = whole }

    /// How many vowels of a word follow its strong one.
    /// - Parameter said: The word in the letters of the network, without the e that ties it to the next.
    func following(_ said: String, _ written: String) -> Int {
        let last = Self.vowels(in: said) - 1
        guard last > 0 else { return 0 }
        if Self.early.contains(written) || written.hasPrefix("می\u{200C}") || written.hasPrefix("نمی\u{200C}") { return last }
        if !whole.contains(written), let behind = Self.behindSmall(said, written, last) { return behind }
        // "aslan", "hatman": the an of the Arabic adverbs is a small one.
        if written.hasSuffix("ا"), said.hasSuffix("an") { return 1 }
        // Half a space shows where a word ends. The plural is part of it and strong, what comes after it is not.
        let scalars = written.unicodeScalars
        if let half = scalars.lastIndex(of: "\u{200C}") {
            let ending = String(scalars[scalars.index(after: half)...])
            if ending.hasPrefix("ها"), let plural = said.range(of: "hA", options: .backwards) { return Self.vowels(in: said[plural.upperBound...]) }
            return Self.apart.contains(ending) ? 1 : 0
        }
        if whole.contains(written) { return 0 }
        // bézār, bókonam, but badán, the body. nákon, but neshún, the sign.
        if written.first == "ب", !said.hasPrefix("ba"), Self.verb(written.dropFirst(), Self.present, Self.persons) != nil { return last }
        if written.first == "ن", said.hasPrefix("na"), Self.verb(written.dropFirst(), Self.present.union(Self.past), Self.persons) != nil { return last }
        // geréftam, geréftamesh: the stem is strong, not the person, and not whom it was done to. To take is gereftán, taken gerefté.
        if let (person, object) = Self.verb(written[...], Self.past, Self.persons.filter { $0 != "" }) {
            let rest = said.dropLast(Self.length(object, said)), behind = Self.vowels(in: said.suffix(Self.length(object, said)))
            return min(last, person == "ن" || person == "ه" ? behind : behind + Self.vowels(in: rest.suffix(Self.length(person, String(rest)))))
        }
        return min(leaning(written, said) ?? 0, last)
    }

    /// Verbs with a small word before them: bármigarde, but barnémigarde, bárdār, but bardāshtán, to pick up.
    private static func behindSmall(_ said: String, _ written: String, _ last: Int) -> Int? {
        guard let small = small.first(where: { written.hasPrefix($0) }) else { return nil }
        var rest = written.dropFirst(small.count)
        // Half a space clings to the letter before it, so the letters are compared one by one.
        if rest.unicodeScalars.starts(with: "می".unicodeScalars) { return last }
        if rest.unicodeScalars.starts(with: "نمی".unicodeScalars) { return last - 1 }
        let isNot = rest.first == "ن"
        if isNot || rest.first == "ب" { rest = rest.dropFirst() }
        guard verb(rest, moving, persons) != nil else { return nil }
        if isNot { return last - 1 }
        return verb(rest, past, ["ن", "ه"]).map { vowels(in: said.suffix(length($0.object, said))) } ?? last
    }

    /// The vowels of everything that leans on a known word, or nil when no known word is in it.
    /// "qablíye", it is the earlier one, is known without its last letter, "xúbiye", it is a good one, without the last two.
    private func leaning(_ written: String, _ said: String) -> Int? {
        for (ending, _) in Self.endings where written.hasSuffix(ending) && written.count - ending.count > 1 {
            let base = String(written.dropLast(ending.count)), length = Self.length(ending, said)
            // "pāltót", your coat: the o is its own.
            let weight = ending.count == 1 && (base.hasSuffix("و") || base.hasSuffix("ا")) && ending != "ه" ? 0 : Self.vowels(in: said.suffix(length))
            if whole.contains(base) { return weight }
            if let more = leaning(base, String(said.dropLast(length))) { return weight + more }
        }
        return nil
    }

    /// A verb without its person, and without whom it is done to: "گرفتمش" is "گرفت" with two that lean on it.
    private static func verb(_ written: Substring, _ stems: Set<String>, _ persons: [String]) -> (person: String, object: String)? {
        for object in objects where written.hasSuffix(object) {
            let rest = written.dropLast(object.count)
            for person in persons where rest.hasSuffix(person) && stems.contains(String(rest.dropLast(person.count))) { return (person, object) }
        }
        return nil
    }

    private static func vowels(in said: some StringProtocol) -> Int { said.count { "aAeoiu".contains($0) } }

    /// How many letters of the reading belong to an ending.
    private static func length(_ ending: String, _ said: String) -> Int { endings.first { $0.written == ending }?.said.first { said.hasSuffix($0) }?.count ?? 0 }

    // MARK: What there is to know about the words

    /// What can lean on a word, and what it sounds like: longest first in both.
    private static let endings: [(written: String, said: [String])] = [
        ("مون", ["emun", "amun", "mun"]), ("تون", ["etun", "atun", "tun"]), ("شون", ["eSun", "aSun", "Sun"]), ("مان", ["emAn", "amAn", "mAn"]), ("تان", ["etAn", "atAn", "tAn"]), ("شان", ["eSAn", "aSAn", "SAn"]),
        ("ه", ["ye", "e"]), ("یه", ["iye", "ye"]), ("یم", ["im"]), ("ین", ["in"]), ("ید", ["id"]), ("یی", ["yi", "i"]), ("ند", ["and"]), ("م", ["yam", "am", "em", "om", "m"]), ("ت", ["yat", "at", "et", "ot", "t"]),
        ("ش", ["yaS", "aS", "eS", "oS", "S"]), ("ن", ["an", "n"]), ("ی", ["i", "y"]), ("د", ["ad"]),
    ]
    /// The same, half a space away.
    private static let apart: Set<String> = ["ام", "ات", "اش", "ای", "ایم", "اید", "اند", "است", "مون", "تون", "شون", "مان", "تان", "شان", "ایم", "این"]

    private static let small = ["بر", "در", "وا", "باز"]
    private static let persons = ["", "م", "ی", "ه", "د", "یم", "ین", "ید", "ن", "ند"]
    private static let objects = ["", "ش", "م", "ت", "شون", "مون", "تون", "شان", "مان", "تان"]
    private static let moving: Set<String> = ["گرد", "گردان", "گردون", "گردوند", "گشت", "داشت", "دار", "اومد", "یومد", "آمد", "یامد", "آورد", "یاورد", "آور", "یار", "یاور", "یا", "یاد"]

    /// A line stands for half a space.
    private static func words(_ text: String) -> Set<String> { Set(text.split(separator: " ").map { $0.replacingOccurrences(of: "_", with: "\u{200C}") }) }

    /// Stems that follow a b or an n: bézār, bébin, nákon.
    private static let present = words("""
    رو ر خور خواه خوا کن زن گیر ده د گو گ بین دان دون تون توان گذار ذار یاور یار ی یا شین نشین شنو فهم پرس خوان خون ساز شو ش باش مان مون رس رسان رسون بر خر فروش کش پوش پز سوز سوزون شناس گرد گردان گردون \
    چرخ چرخان چرخون نویس بند ریز شکن گذر نداز ینداز یفت پر پرون خند خندون ترس ترسون لرز خواب خوابون دو شمار چین چسب چسبون کوب تاب تابون بخش پیچ پذیر پسند ایست وایس دزد شور بوس پا پای
    """)
    private static let past = words("""
    رفت خورد خواست کرد زد گرفت داد گفت دید دونست دانست تونست توانست گذاشت ذاشت آورد یاورد اومد یومد آمد یامد نشست شنید فهمید پرسید خوند خواند ساخت شد بود موند ماند رسید رسوند رساند برد خرید فروخت کشید \
    پوشید پوشوند پخت سوخت سوزوند شناخت گشت چرخید چرخوند نوشت بست ریخت شکست گذشت انداخت نداخت ینداخت افتاد یفتاد پرید خندید ترسید لرزید خوابید دوید شمرد چید چسبید چسبوند کوبید تابید بارید بخشید پیچید \
    پذیرفت پسندید ایستاد وایساد دزدید شست بوسید داشت مرد ترکید فرستاد دوخت گرداند گردوند
    """)

    /// Small words that begin strongly, and the verbs that stand behind another word: péydā konam.
    private static let early = words("""
    ولی اگر اگه آره بله خیلی شاید باید نباید یعنی البته اما بلکه مگه مگر چرا چقدر چطور چطوری هیچی بعضی حتی حالا وقتی زیرا دیگه وگرنه یکی اینکه آنکه مرسی هرکس هرچی \
    هیچ_کس هیچ_وقت هیچ_چیز هیچ_کدوم هیچ_کدام هر_کس هر_چی چه_قدر چه_جوری چه_طور این_قدر اون_قدر آن_قدر \
    هستم هستی هستیم هستین هستید هستن هستند نیستم نیستی نیستیم نیستین نیستید نیستن نیستند دارم داری داره دارد داریم دارین دارید دارن دارند ندارم نداری نداره ندارد نداریم ندارین ندارید ندارن ندارند \
    باشم باشی باشه باشد باشیم باشین باشید باشن باشند کنم کنی کنه کند کنیم کنین کنید کنن کنند شوم شوی شود شویم شوید شوند شم شی شیم شین شن
    """)
}
