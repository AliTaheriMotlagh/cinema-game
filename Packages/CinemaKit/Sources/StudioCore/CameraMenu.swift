import FilmScience
import Foundation
import Wording

/// The menu of a camera: pages, lines and values, and what they do to each other. No maker's menu looks like these, but
/// everybody who has learned these finds their way through a real one.
public struct CameraMenu: Hashable, Identifiable, Sendable {
    public enum Setting: String, CaseIterable, Hashable, Identifiable, Sendable {
        case size, codec, project, rate, shutter, index, balance, look, burn, view, zebra, squeeze, lines, clock, input, phantom, format

        public var id: String { rawValue }

        public var name: String {
            switch self {
            case .size: "Picture size"
            case .codec: "Recording"
            case .project: "Project rate"
            case .rate: "Sensor rate"
            case .shutter: "Shutter angle"
            case .index: "Exposure index"
            case .balance: "White balance"
            case .look: "Look on the monitor"
            case .burn: "Look in the file"
            case .view: "Picture on the monitor"
            case .zebra: "Zebra"
            case .squeeze: "Desqueeze"
            case .lines: "Frame lines"
            case .clock: "Timecode"
            case .input: "Sound input"
            case .phantom: "48 volts"
            case .format: "Erase a card"
            }
        }

        public var note: String {
            switch self {
            case .size: "How many points the sensor reads. More of them need more room on the card, and more time to be read."
            case .codec: "Raw keeps everything the sensor saw. The others throw away what nobody misses, or so they hope."
            case .project: "The speed at which the film will be shown. It is agreed once, before the first day, and never touched again."
            case .rate: "How many pictures are taken in a second. More than the project rate, and time slows down."
            case .shutter: "How long every picture takes in light. 180 degrees is half of its time, and what the eye is used to."
            case .index: "How bright the camera thinks the world is. At its two base values the sensor is at its cleanest."
            case .balance: "Which light is white. Candles are near 2000, lamps at 3200 and the day at 5600 kelvin."
            case .look: "How the picture feels to everybody who looks at the monitor. The file knows nothing of it."
            case .burn: "Bakes the look into the recording. There is no way back."
            case .view: "What the monitor shows instead of the picture: the exposure in colours, or the sharp edges."
            case .zebra: "Stripes over everything that is about to burn out."
            case .squeeze: "An anamorphic lens makes faces thin. This makes them wide again, on the monitor only."
            case .lines: "What will be seen in the cinema. The rest is recorded as well, but nobody will ever see it."
            case .clock: "Every picture gets a time. With the same time in every machine, picture and sound find each other by themselves."
            case .input: "A mixing desk sends a strong signal, a microphone a weak one. The wrong choice gives noise or a crackle."
            case .phantom: "Some microphones need current out of the camera. Without it they are only a piece of metal."
            case .format: "Erases everything. Only a card that lies in two other places may come near this line."
            }
        }
    }

    public struct Page: Hashable, Identifiable, Sendable {
        public let id: String
        public let name: String
        public let settings: [Setting]
    }

    /// How the menu is built, and with that how a hand moves through it.
    public enum Layout: Hashable, Sendable {
        /// All that matters on one screen, and every tile opens.
        case tiles
        /// Tabs, and lines with arrows.
        case tabs
        /// A list in a list in a list, for one thumb.
        case tree
        /// One long list for a wheel.
        case roll
    }

    /// Which model of the rental house it belongs to.
    public let id: String
    public let layout: Layout
    public let pages: [Page]
    /// Points across, and the most pictures a second at that size.
    let sizes: [(name: String, width: Int, height: Int, most: Double)]
    let rates: [Double]
    /// Where the sensor is at its cleanest.
    public let bases: [Double]
    public func isBase(_ pick: Int) -> Bool { bases.contains(indices[pick]) }
    let indices: [Double]
    /// Gigabytes on a card.
    let card: Double

    public static func == (a: CameraMenu, b: CameraMenu) -> Bool { a.id == b.id }
    public func hash(into hasher: inout Hasher) { hasher.combine(id) }

    public static func named(_ id: String) -> CameraMenu { all.first { $0.id == id } ?? all[0] }

    public static let all = [
        CameraMenu(id: "s35", layout: .tiles, pages: [
            Page(id: "main", name: "Home", settings: [.rate, .shutter, .index, .balance, .size, .codec, .look, .view, .clock]),
            Page(id: "more", name: "Menu", settings: [.project, .burn, .zebra, .squeeze, .lines, .input, .phantom, .format]),
        ], sizes: [("4.6K 3:2", 4608, 3164, 75), ("4K 16:9", 4096, 2304, 120), ("2K 16:9", 2048, 1152, 200)], rates: [24, 25, 30, 48, 50, 60, 75, 96, 100, 120, 200], bases: [800, 3200], indices: [200, 400, 800, 1600, 3200, 6400], card: 1000),
        CameraMenu(id: "lf", layout: .tabs, pages: [
            Page(id: "sensor", name: "Sensor", settings: [.size, .rate, .shutter, .index, .balance]),
            Page(id: "record", name: "Recording", settings: [.project, .codec, .burn, .clock, .format]),
            Page(id: "monitor", name: "Monitor", settings: [.look, .view, .zebra, .squeeze, .lines]),
        ], sizes: [("6K 3:2", 6144, 4096, 48), ("6K 17:9", 6144, 3240, 60), ("4K 17:9", 4096, 2160, 110)], rates: [24, 25, 30, 48, 50, 60, 72, 96, 100, 110], bases: [500, 2500], indices: [250, 500, 1000, 1600, 2500, 5000], card: 1000),
        CameraMenu(id: "hybrid", layout: .tree, pages: [
            Page(id: "shoot", name: "Shooting", settings: [.size, .codec, .project, .rate, .shutter]),
            Page(id: "exposure", name: "Exposure and colour", settings: [.index, .balance, .look, .burn, .zebra]),
            Page(id: "sound", name: "Sound", settings: [.input, .phantom]),
            Page(id: "display", name: "Display", settings: [.view, .squeeze, .lines]),
            Page(id: "setup", name: "Setup|of a menu", settings: [.clock, .format]),
        ], sizes: [("4K 16:9", 3840, 2160, 60), ("2K 16:9", 1920, 1080, 120)], rates: [24, 25, 30, 48, 50, 60, 100, 120], bases: [800, 12800], indices: [400, 800, 1600, 3200, 6400, 12800, 25600], card: 160),
        CameraMenu(id: "fast", layout: .roll, pages: [
            Page(id: "all", name: "Everything", settings: [.rate, .size, .shutter, .index, .balance, .codec, .project, .view, .zebra, .look, .burn, .lines, .clock, .format]),
        ], sizes: [("4K 17:9", 4096, 2160, 1000), ("2K 17:9", 2048, 1080, 2000)], rates: [24, 25, 50, 100, 200, 500, 1000, 1500, 2000], bases: [1000], indices: [500, 1000, 2000], card: 2000),
    ]

    public var settings: [Setting] { pages.flatMap(\.settings) }

    /// What a line can be set to. Figures stay figures, and words are said in the language of the game.
    public func values(_ setting: Setting) -> [Value] {
        switch setting {
        case .size: sizes.map { Value(figure: $0.name) }
        case .codec: Codec.allCases.map { Value(word: $0.name) }
        case .project: Self.projects.map { Value(number: $0) }
        case .rate: rates.map { Value(number: $0) }
        case .shutter: Self.angles.map { Value(number: $0, digits: $0 == $0.rounded() ? 0 : 1, unit: "°") }
        case .index: indices.map { Value(number: $0) }
        case .balance: Self.kelvins.map { Value(number: $0, isKelvin: true) }
        case .look: ["None|look", "Warm|look", "Cold|look", "Black and white"].map { Value(word: $0) }
        case .burn, .zebra: ["Off", "On"].map { Value(word: $0) }
        case .view: ["Picture", "False colour", "Sharp edges"].map { Value(word: $0) }
        case .squeeze: ["1×", "1.5×", "2×"].map { Value(figure: $0) }
        case .lines: ["1.78", "1.85", "2.39"].map { Value(figure: $0) }
        case .clock: ["Runs while recording", "Runs like a clock", "Follows the sound recorder"].map { Value(word: $0) }
        case .input: ["Line", "Microphone"].map { Value(word: $0) }
        case .phantom: ["Off", "On"].map { Value(word: $0) }
        case .format: ["Nothing|card", "Card A", "Card B"].map { Value(word: $0) }
        }
    }

    public struct Value: Hashable, Sendable {
        let word: String?
        let number: Double?
        let digits: Int
        let unit: String
        var isKelvin = false

        init(word: String) { (self.word, number, digits, unit) = (word, nil, 0, "") }
        init(figure: String) { (word, number, digits, unit) = (nil, nil, 0, figure) }
        init(number: Double, digits: Int = 0, unit: String = "", isKelvin: Bool = false) { (word, self.number, self.digits, self.unit, self.isKelvin) = (nil, number, digits, unit, isKelvin) }

        public var said: String { if isKelvin, let number { return say("\(Int(number)) K") }; return word?.said ?? number.map { numeral($0, digits: digits, unit: unit) } ?? numerals(unit) }
    }

    enum Codec: CaseIterable {
        case raw, master, compact

        var name: String {
            switch self {
            case .raw: "Raw"
            case .master: "Master quality"
            case .compact: "Compact"
            }
        }

        /// Bits for every point of every picture.
        var bits: Double {
            switch self {
            case .raw: 12
            case .master: 5
            case .compact: 0.6
            }
        }
    }

    static let projects: [Double] = [24, 25, 30]
    static let angles: [Double] = [45, 90, 144, 172.8, 180, 216, 270, 300, 356]
    static let kelvins: [Double] = [2000, 2800, 3200, 4300, 5600, 6500, 8000]
}

/// A camera as somebody has left it.
public struct CameraSetup: Hashable, Sendable {
    public typealias Setting = CameraMenu.Setting

    public let menu: CameraMenu
    private var picks: [Setting: Int] = [:]
    /// What the camera changed by itself, because the last choice did not leave it another way.
    public private(set) var gaveWay: Setting?
    /// Lines that were changed, for whoever counts them.
    public private(set) var changes = 0

    public init(_ menu: CameraMenu) {
        self.menu = menu
        let usual: [Setting: Int] = [
            .size: menu.id == "s35" ? 1 : 0, .codec: 1, .project: 0, .rate: 0, .shutter: CameraMenu.angles.firstIndex(of: 180)!, .index: menu.indices.firstIndex(of: menu.bases[0])!, .balance: CameraMenu.kelvins.firstIndex(of: 3200)!,
            .look: 0, .burn: 0, .view: 0, .zebra: 0, .squeeze: 0, .lines: 1, .clock: 0, .input: 0, .phantom: 0, .format: 0,
        ]
        picks = usual
    }

    public subscript(_ setting: Setting) -> Int { picks[setting] ?? 0 }
    public func value(_ setting: Setting) -> CameraMenu.Value { menu.values(setting)[self[setting]] }

    /// Turns one line to another value. A real camera gives way somewhere else when it has to, and says so.
    public mutating func set(_ setting: Setting, _ pick: Int) {
        let pick = min(max(pick, 0), menu.values(setting).count - 1)
        guard self[setting] != pick else { return }
        gaveWay = nil
        changes += 1
        picks[setting] = pick
        if setting == .size, rate > most { picks[.rate] = menu.rates.lastIndex { $0 <= most } ?? 0; gaveWay = .rate }
        if setting == .rate, rate > most, let size = menu.sizes.indices.first(where: { menu.sizes[$0].most >= rate }) { picks[.size] = size; gaveWay = .size }
        // Whoever changes the project means the sensor as well, as long as nothing was meant to be slow.
        if setting == .project, rate < 48, rate != project { picks[.rate] = menu.rates.firstIndex(of: project) ?? self[.rate]; gaveWay = .rate }
    }

    /// How a story begins: the camera as the last crew gave it back.
    mutating func leave(_ setting: Setting, at pick: Int) { picks[setting] = min(max(pick, 0), menu.values(setting).count - 1) }

    // MARK: What it comes to

    private var most: Double { menu.sizes[self[.size]].most }
    public var width: Int { menu.sizes[self[.size]].width }
    public var height: Int { menu.sizes[self[.size]].height }
    public var rate: Double { menu.rates[self[.rate]] }
    public var project: Double { CameraMenu.projects[self[.project]] }
    public var angle: Double { CameraMenu.angles[self[.shutter]] }
    public var index: Double { menu.indices[self[.index]] }
    public var kelvin: Double { CameraMenu.kelvins[self[.balance]] }
    var codec: CameraMenu.Codec { .allCases[self[.codec]] }
    /// How many times slower than life.
    public var slowness: Double { rate / project }
    /// Minutes that fit on an empty card.
    public var minutes: Double {
        let gigabytes = Double(width * height) * codec.bits * rate / 8 / 1e9
        return menu.card / gigabytes / 60
    }

    /// The pulsing of lamps on this mains, 0 for none.
    public func flicker(mains: Double) -> Double { Exposure.flicker(shutterAngle: angle, frameRate: rate, mains: mains, lampDepth: 0.9) }
}

/// Something that has to be set before the next take, told by whoever needs it.
public struct MenuTask: Hashable, Identifiable, Sendable {
    public struct Goal: Hashable, Sendable {
        public let text: String
        /// Where to look for it.
        public let setting: CameraSetup.Setting
        let check: @Sendable (CameraSetup) -> Bool

        init(_ text: String, _ setting: CameraSetup.Setting, _ check: @escaping @Sendable (CameraSetup) -> Bool) { (self.text, self.setting, self.check) = (text, setting, check) }
        public func isMet(_ setup: CameraSetup) -> Bool { check(setup) }
        public static func == (a: Goal, b: Goal) -> Bool { a.text == b.text }
        public func hash(into hasher: inout Hasher) { hasher.combine(text) }
    }

    public let id: String
    /// Whose voice it is, by role.
    public let role: String
    public let call: String
    public let goals: [Goal]
    /// What it was about, for afterwards.
    public let lesson: String
    let needs: [CameraSetup.Setting]
    let start: [(CameraSetup.Setting, @Sendable (CameraMenu) -> Int)]
    let suits: @Sendable (CameraMenu) -> Bool

    init(_ id: String, _ role: String, _ call: String, _ goals: [Goal], lesson: String, start: [(CameraSetup.Setting, @Sendable (CameraMenu) -> Int)] = [], suits: @escaping @Sendable (CameraMenu) -> Bool = { _ in true }) {
        (self.id, self.role, self.call, self.goals, self.lesson, self.start, self.suits) = (id, role, call, goals, lesson, start, suits)
        needs = goals.map(\.setting) + start.map(\.0)
    }

    /// Who is on the radio, and in what mood.
    public var voice: (name: String, feeling: String) {
        switch role {
        case "gaffer": ("viktor", "suspicious")
        case "director": ("frank", "excited")
        case "producer": ("anna", "determined")
        case "colorist", "dit": ("leo", "amused")
        case "sound": ("helen", "determined")
        case "operator", "focus": ("theo", "nervous")
        default: ("nora", "neutral")
        }
    }

    /// The call without its quotation marks.
    public var words: String { Caller.quotes(in: call.said(in: Wording.language)).joined(separator: " ") }

    public static func == (a: MenuTask, b: MenuTask) -> Bool { a.id == b.id }
    public func hash(into hasher: inout Hasher) { hasher.combine(id) }

    public func setup(_ menu: CameraMenu) -> CameraSetup {
        var setup = CameraSetup(menu)
        for (setting, pick) in start { setup.leave(setting, at: pick(menu)) }
        return setup
    }

    public func isDone(_ setup: CameraSetup) -> Bool { goals.allSatisfy { $0.isMet(setup) } }

    /// The tasks that this camera can be asked for.
    public static func all(for menu: CameraMenu) -> [MenuTask] { all.filter { task in Set(task.needs).isSubset(of: Set(menu.settings)) && task.suits(menu) } }

    /// A day with a camera: a few tasks in an order of its own.
    public static func day(_ menu: CameraMenu, seed: Int) -> [MenuTask] {
        var dice = Dice(seed: UInt64(truncatingIfNeeded: seed &* 61 &+ menu.id.count))
        return Array(all(for: menu).shuffled(using: &dice).prefix(5))
    }

    public static func record(_ menu: String) -> String { "house.menu.\(menu)" }

    public static let helpCost = 15

    /// `misses` are the times that somebody called the camera ready when it was not.
    public static func score(misses: Int, helps: Int, changes: Int, goals: Int) -> Int { max(0, 100 - misses * 20 - helps * helpCost - min(max(0, changes - goals * 3) * 2, 20)) }

    static let all = [
        MenuTask("tubes", "gaffer", "“The office has old tubes, on fifty hertz. On your monitor they pulse. I cannot change two hundred tubes before lunch.”", [
            Goal("The light stands still", .shutter) { $0.flicker(mains: 50) < 0.02 }, Goal("Still 24 pictures a second", .project) { $0.project == 24 && $0.rate == 24 },
        ], lesson: "These lamps go bright and dark a hundred times a second. At 172.8 degrees every picture takes in exactly two of these waves."),
        MenuTask("slow", "director", "“When she lets go of the letter, I want it to fall four times slower. And I want to see every fibre of the paper.”", [
            Goal("At least four times slower", .rate) { $0.slowness >= 4 },
            Goal("The largest picture that is still fast enough", .size) { setup in setup.height == setup.menu.sizes.filter { $0.most >= setup.project * 4 }.map(\.height).max() },
        ], lesson: "The sensor has to be read before the next picture comes. The faster it goes, the fewer points it can manage.", start: [(.size, { $0.sizes.count - 1 })]),
        MenuTask("candle", "dp", "“One candle, and nothing else. I would rather have it clean than bright, but at the lower base we see nothing at all.”", [
            Goal("The upper base of the sensor", .index) { $0.index == $0.menu.bases.last }, Goal("The candle stays warm: 2800 or 3200 kelvin", .balance) { (2800 ... 3200).contains($0.kelvin) },
        ], lesson: "Between its two bases a camera only turns up the noise. At the upper one it changes to another circuit, and the shadows are clean again.", start: [(.balance, { _ in 4 })], suits: { $0.bases.count > 1 }),
        MenuTask("look", "colorist", "“They want to see it in black and white on the set. Fine. But if I get it in black and white, I am going home.”", [
            Goal("Black and white on the monitor", .look) { $0[.look] == 3 }, Goal("Nothing baked into the file", .burn) { $0[.burn] == 0 }, Goal("Raw, or master quality", .codec) { $0[.codec] < 2 },
        ], lesson: "A look on the monitor is an opinion. A look in the file is a fact.", start: [(.burn, { _ in 1 }), (.codec, { _ in 2 })]),
        MenuTask("concert", "producer", "“She sings for fifty minutes, without a break and only once. Nobody changes a card while she is singing.”", [
            Goal("Fifty minutes on one card", .codec) { $0.minutes >= 50 }, Goal("4K, or more", .size) { $0.width >= 3840 }, Goal("In the speed of life", .rate) { $0.rate == $0.project },
        ], lesson: "Size, speed and quality all pay with the same card. When two of them are fixed, the third has to give.", start: [(.codec, { _ in 0 }), (.rate, { $0.rates.firstIndex(of: 50)! })]),
        MenuTask("sync", "sound", "“Two cameras, one recorder, and nobody has clapped. If your clock is not mine, the editor will be looking for lips for a week.”", [
            Goal("The clock of the recorder", .clock) { $0[.clock] == 2 }, Goal("25 pictures a second, as agreed", .project) { $0.project == 25 && $0.rate == 25 },
        ], lesson: "Both machines count the same time at the same speed. The editor presses one button, and everything falls into place."),
        MenuTask("mute", "sound", "“My microphone hangs on your camera, and it is dead. It is a good one: it wants its forty-eight volts.”", [
            Goal("A microphone, not a mixing desk", .input) { $0[.input] == 1 }, Goal("48 volts for it", .phantom) { $0[.phantom] == 1 },
        ], lesson: "Condenser microphones live on this current. Old ribbon microphones can die of it, so ask before you switch it on."),
        MenuTask("cards", "dit", "“Card A lies on one drive, card B on two. We need an empty one, now.”", [
            Goal("Only the card with two copies", .format) { $0[.format] == 2 },
        ], lesson: "One copy is no copy. The day that a drive falls down is always the day with only one."),
        MenuTask("scope", "operator", "“They have put the old anamorphic lens on. Everybody looks like a candle, and I have no idea where the picture ends.”", [
            Goal("Faces as wide as they are", .squeeze) { $0[.squeeze] == 2 }, Goal("The lines of the widescreen", .lines) { $0[.lines] == 2 }, Goal("As much height as the sensor has", .size) { $0[.size] == 0 },
        ], lesson: "The lens squeezes twice as much width onto the sensor. That is why it needs a tall picture, and a monitor that stretches it again.", start: [(.size, { $0.sizes.count - 1 })], suits: { $0.sizes[0].height * 3 >= $0.sizes[0].width * 2 - 200 }),
        MenuTask("window", "dp", "“The sky behind her is going to burn, and nobody sees it on that pretty picture. Show me numbers, not feelings.”", [
            Goal("The exposure in colours", .view) { $0[.view] == 1 }, Goal("Stripes where it burns", .zebra) { $0[.zebra] == 1 }, Goal("Daylight is white: 5600 kelvin", .balance) { $0.kelvin == 5600 },
        ], lesson: "The picture on a monitor changes with the sun on its glass. False colour and zebra measure the file, and they never lie."),
        MenuTask("focus", "focus", "“Wide open, and she is walking towards me. Give me the edges, or give me another job.”", [
            Goal("The sharp edges light up", .view) { $0[.view] == 2 }, Goal("Every movement as the eye knows it: 180 degrees", .shutter) { $0.angle == 180 },
        ], lesson: "Peaking draws a line wherever the picture is sharp. It is an aid for the eye, not a promise: the tape measure is always right.", start: [(.shutter, { _ in 1 })]),
    ]
}
