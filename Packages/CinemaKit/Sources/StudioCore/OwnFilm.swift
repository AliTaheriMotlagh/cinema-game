import FilmScience
import Foundation
import SoundLab
import StageModel
import Wording

/// What kind of film it is going to be. It sets the light, the colour and the music to begin with; all of them can be changed.
public enum Tone: String, Codable, CaseIterable, Identifiable, Sendable {
    case drama, crime, thriller, comedy, romance, ghost

    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .drama: "Drama"
        case .crime: "Noir"
        case .thriller: "Thriller"
        case .comedy: "Comedy"
        case .romance: "Love story"
        case .ghost: "Ghost story"
        }
    }

    var look: String {
        switch self {
        case .drama, .comedy: "meadow"
        case .crime: "ember"
        case .thriller, .ghost: "harbour"
        case .romance: "postcard"
        }
    }

    var music: ScoreSettings {
        switch self {
        case .drama: ScoreSettings(tempo: 62, minor: 0.5, tension: 0.1, density: 0.35, seed: 31)
        case .crime: ScoreSettings(tempo: 64, minor: 0.9, tension: 0.4, density: 0.3, seed: 32)
        case .thriller: ScoreSettings(tempo: 76, minor: 0.95, tension: 0.65, density: 0.3, seed: 33)
        case .comedy: ScoreSettings(tempo: 104, minor: 0.05, tension: 0, density: 0.45, seed: 34)
        case .romance: ScoreSettings(tempo: 68, minor: 0.25, tension: 0.05, density: 0.4, seed: 35)
        case .ghost: ScoreSettings(tempo: 56, minor: 0.75, tension: 0.45, density: 0.2, seed: 36)
        }
    }
}

/// What lies on the ground and hangs in the air.
public enum Weather: String, Codable, CaseIterable, Identifiable, Sendable {
    case dry, wet, mist

    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .dry: "Dry"
        case .wet: "After rain"
        case .mist: "Mist"
        }
    }
}

public extension Story {
    /// The letters that stand for the characters of a film somebody writes here.
    static let letters = ["a", "b", "c", "d"]
    static let mostScenes = 10
    static let mostBeats = 30

    /// Whether the player wrote it.
    var isOwn: Bool { faces != nil }

    /// Whether anybody in it speaks Persian.
    var isPersian: Bool {
        scenes.contains { scene in scene.beats.contains { if case let .line(text) = $0.kind { text.unicodeScalars.contains { (0x0600 ... 0x06FF).contains($0.value) } } else { false } } }
    }

    /// An empty script with two people and one room in it, so that there is something to look at from the first minute.
    static func blank(title: String) -> Story {
        var story = Story(id: "own", title: title, logline: "", genre: Tone.drama.name, parts: ["a": "", "b": ""], scenes: [], look: Tone.drama.look)
        story.tone = .drama
        story.change = ""
        story.faces = ["a": "mara", "b": "sam"]
        story.scenes = [story.nextScene()]
        return story
    }

    /// Changes the kind of film, and with it the look it starts from.
    mutating func set(_ tone: Tone) {
        self.tone = tone
        genre = tone.name
        look = tone.look
    }

    /// The music an editor lays under the pictures until the composer arrives.
    var music: ScoreSettings { tone?.music ?? FilmProject.temporaryMusic(for: id) }

    /// A new page after the last one: the same place, the same people, an hour later.
    func nextScene() -> ScriptScene {
        let last = scenes.last, who = parts.keys.sorted()
        var page = ScriptScene(
            id: UUID().uuidString, set: last?.set ?? "living", heading: "", action: "", hour: last.map { min($0.hour + 1, 23.5) } ?? 10, mood: last?.mood ?? .day,
            marks: last?.marks ?? ["a": "sofa", "b": "chair"], beats: [.init(part: "a", kind: .line(""), emotion: .neutral)], eyes: "a"
        )
        page.place = last?.place ?? ""
        page.aim = ""
        page.who = last?.who ?? ["a": who.first ?? "a"].merging(who.count > 1 ? ["b": who[1]] : [:]) { a, _ in a }
        if page.who?["b"] == nil { page.marks["b"] = nil }
        page.weather = last?.weather ?? .dry
        return page
    }

    /// Another person in the film, with a face nobody has yet.
    mutating func addPerson() {
        guard let letter = Self.letters.first(where: { parts[$0] == nil }) else { return }
        let taken = Set((faces ?? [:]).values)
        parts[letter] = ""
        faces?[letter] = CastMember.all.map(\.id).first { !taken.contains($0) } ?? "theo"
    }

    /// Writes somebody out of the film. Their lines go with them, and whoever is left takes their place in the scene.
    mutating func removePerson(_ letter: String) {
        guard parts.count > 1 else { return }
        parts[letter] = nil
        faces?[letter] = nil
        for i in scenes.indices { scenes[i].remove(letter, leaving: parts.keys.sorted()[0]) }
    }

    /// The measured place behind the name of a set, if it is one.
    func location(_ set: String) -> Location? { locations?.first { $0.id == set } }

    /// Takes in a location, new or changed, and moves the scenes that play there along with it.
    mutating func keep(_ location: Location) {
        var place = location
        place.tidy()
        guard let i = locations?.firstIndex(where: { $0.key == place.key }), let old = locations?[i] else {
            locations = (locations ?? []) + [place]
            return
        }
        locations?[i] = place
        let marks = place.marks.map(\.id)
        for k in scenes.indices where scenes[k].set == old.id {
            scenes[k].set = place.id
            // Whoever stood on a mark that is gone goes to the next free one.
            for (part, mark) in scenes[k].marks where !marks.contains(mark) { scenes[k].marks[part] = marks.first { !scenes[k].marks.values.contains($0) } ?? marks.first }
            for b in scenes[k].beats.indices { if case let .walk(mark) = scenes[k].beats[b].kind, !marks.contains(mark) { scenes[k].beats[b].kind = .walk(marks.last ?? "") } }
        }
    }

    /// Lets go of a location. Scenes that play there go back to an empty stage.
    mutating func drop(_ location: Location, for stage: SetManifest) {
        for k in scenes.indices where scenes[k].set == location.id { scenes[k].move(to: stage) }
        locations?.removeAll { $0.key == location.key }
    }

    /// How long the film will be, from the words alone.
    var length: Double { scenes.map(\.length).reduce(0, +) }
}

public extension ScriptScene {
    /// The first line of a page as a writer types it: inside or outside, where, and when.
    var slugline: String {
        let name = place.flatMap { $0.allSatisfy(\.isWhitespace) ? nil : $0 } ?? Self.setName(set).said
        let isOutside = set.isOpenAirSet
        return switch (isOutside, hour) {
        case (true, 6 ..< 17.3): say("EXT. \(name) — DAY")
        case (true, 17.3 ..< 19): say("EXT. \(name) — DUSK")
        case (true, _): say("EXT. \(name) — NIGHT")
        case (false, 6 ..< 17.3): say("INT. \(name) — DAY")
        case (false, 17.3 ..< 19): say("INT. \(name) — DUSK")
        case (false, _): say("INT. \(name) — NIGHT")
        }
    }

    /// What a scene is called wherever it has to be found again: on the page, on the slate and in the plan.
    var title: String { heading.isEmpty ? slugline : heading.said }

    /// What a set is good for, for somebody who is looking for a place and not for a set.
    static func setName(_ set: String) -> String {
        guard !set.isMeasuredSet else { return "Your location" }
        return switch set {
        case "office": "An office"
        case "alley": "A back street"
        case "living": "A living room"
        case "desert": "Open country"
        case "cafe": "A café"
        case "school": "A classroom"
        case "interview": "An interview room"
        case "ward": "A hospital corridor"
        case "yard": "An old courtyard"
        case "bureau": "A film company of 1933"
        case "parlour": "A house of 1933"
        case "cinema": "A picture house of 1933"
        case "vault": "A vault below the opera"
        case "castle": "A castle of 1931"
        case "tower": "A laboratory in a tower, 1931"
        case "premiere": "A premiere before a theatre, 1937"
        case "florist": "A flower shop at a street corner"
        case "roof": "A roof over the city"
        default: "An empty stage"
        }
    }

    static let sets = ["living", "office", "cafe", "school", "interview", "ward", "bureau", "parlour", "cinema", "vault", "castle", "tower", "yard", "florist", "premiere", "roof", "alley", "desert", "stage"]
}

public extension ScriptScene {
    /// Who of the film plays the first or second part here. The camera only ever deals with a and b.
    func character(_ part: String) -> String { who?[part] ?? part }

    /// The two in the scene, first the one in part a.
    var people: [String] { marks.keys.sorted().map(character) }

    /// Puts somebody into a part, or takes the second person out of the scene.
    mutating func cast(_ part: String, as letter: String?, on free: [String]) {
        var who = who ?? [:]
        guard let letter else {
            guard part == "b" else { return }
            who["b"] = nil
            marks["b"] = nil
            self.who = who
            beats.removeAll { $0.part == "b" }
            if beats.isEmpty { beats = [.init(part: "a", kind: .line(""), emotion: .neutral)] }
            if eyes == "b" { eyes = "a" }
            return
        }
        // Two people who change places take their lines with them.
        if let other = who.first(where: { $0.value == letter })?.key, other != part {
            who[other] = who[part]
            if who[other] == nil { return }
            for i in beats.indices { beats[i].part = beats[i].part == part ? other : part }
        }
        who[part] = letter
        if marks[part] == nil { marks[part] = free.first { mark in !marks.values.contains(mark) } ?? free.last }
        self.who = who
    }

    fileprivate mutating func remove(_ letter: String, leaving heir: String) {
        guard let part = who?.first(where: { $0.value == letter })?.key else { return }
        if part == "b" { cast("b", as: nil, on: []); return }
        beats.removeAll { $0.part == "a" }
        if let second = who?["b"] {
            who = ["a": second]
            marks = ["a": marks["b"] ?? marks["a"] ?? ""]
            for i in beats.indices { beats[i].part = "a" }
        } else {
            who = ["a": heir]
        }
        eyes = "a"
        if beats.isEmpty { beats = [.init(part: "a", kind: .line(""), emotion: .neutral)] }
    }

    /// Moves the scene somewhere else, onto marks that exist there.
    mutating func move(to manifest: SetManifest) {
        set = manifest.id
        let free = manifest.marks.map(\.id)
        for (i, part) in marks.keys.sorted().enumerated() where free.indices.contains(i) { marks[part] = free[i] }
        for i in beats.indices { if case let .walk(mark) = beats[i].kind, !free.contains(mark) { beats[i].kind = .walk(free.last ?? "") } }
    }

    /// Seconds the scene will last, before anybody has played it.
    var length: Double {
        beats.reduce(0.8) { total, beat in
            switch beat.kind {
            case let .line(text): total + LipSync.estimatedDuration(text, pace: beat.emotion.pace) + 0.35
            case let .pause(seconds): total + seconds
            case .walk: total + 2.5
            case .lookAway: total + 0.6
            }
        }
    }

    var words: Int { beats.reduce(0) { if case let .line(text) = $1.kind { $0 + text.split(whereSeparator: \.isWhitespace).count } else { $0 } } }

    /// Whether anybody says anything yet.
    var isBlank: Bool { words == 0 }

    /// Everything about a page that the crew has to know. The rest is only paper.
    internal var staging: [AnyHashable] { [set, hour, mood, marks, beats, who ?? [:], weather ?? .dry] }
}

public extension FilmProject {
    var isOwn: Bool { own != nil }

    /// Takes in a new draft. What the crew has done stays wherever the page did not touch it.
    mutating func rewrite(_ draft: Story, manifests: (String) -> SetManifest?) {
        guard draft != own else { return }
        let before = Dictionary(scenes.map { ($0.scene, $0) }, uniquingKeysWith: { a, _ in a }), rule = rule, package = package, tone = own?.tone, places = own?.locations ?? []
        let rebuilt = Set((draft.locations ?? []).filter { !places.contains($0) }.map(\.id))
        own = draft
        title = draft.title
        for part in draft.parts.keys where cast[part] == nil { cast[part] = draft.faces?[part] ?? "theo" }
        cast = cast.filter { draft.parts[$0.key] != nil }
        wardrobe = wardrobe.filter { draft.parts[$0.key] != nil }
        if tone != draft.tone {
            if !isPlayers(.colour) { grade = Grade(look: draft.look, lookStrength: 0.85) }
            if !isPlayers(.music) { music = draft.music }
        }
        scenes = draft.scenes.compactMap { page in
            guard let manifest = manifests(page.set) else { return nil }
            func key(_ set: String) -> Substring? { set.firstIndex(of: "~").map { set[$0...] } }
            guard var work = before[page.id], let old = work.page, old.set == page.set || key(old.set) != nil && key(old.set) == key(page.set) else { return scene(page, manifest: manifest, rule: rule, package: package) }
            work.page = page
            let isRebuilt = rebuilt.contains(page.set)
            guard old.staging != page.staging || isRebuilt else { return work }
            work.state.set = page.set
            if isRebuilt || old.marks != page.marks || old.who != page.who { work.state.actors = page.actors(cast: cast, manifest: manifest, wardrobe: wardrobe) }
            if old.hour != page.hour || old.mood != page.mood || old.weather != page.weather { work.state.atmosphere = page.atmosphere() }
            // Notes belong to lines, and the lines have moved.
            if old.beats.count != page.beats.count { work.reading = nil }
            if !work.isLitByPlayer {
                let stock = AutoCrew.stock(for: page, manifest: manifest)
                work.state.lights = []
                work.expose(stock.exposure, whiteBalance: stock.whiteBalance)
                work.loadCamera()
            }
            work.restage()
            return work
        }
        premiere = nil
    }

    internal func scene(_ page: ScriptScene, manifest: SetManifest, rule: Rule? = nil, package: CameraPackage? = nil) -> SceneWork {
        let state = StageState(
            set: page.set, camera: AutoCrew.stock(for: page, manifest: manifest), actors: page.actors(cast: cast, manifest: manifest, wardrobe: wardrobe), practicals: page.practicals, atmosphere: page.atmosphere(), struck: page.struck
        )
        var work = SceneWork(scene: page.id, state: state)
        if isOwn { work.page = page }
        work.rule = rule
        work.package = package
        work.loadCamera()
        return work
    }
}
