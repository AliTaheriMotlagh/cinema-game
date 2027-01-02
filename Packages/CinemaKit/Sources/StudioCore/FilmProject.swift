import FilmScience
import Foundation
import simd
import SoundLab
import StageModel
import Wording

/// One camera setup, shot for the length of its scene. Every take of a scene shares one performance, so any two cut together.
public struct Shot: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var angle: AutoCrew.Angle?
    public var take: CameraTake
    public var isPlayers: Bool
    /// Light on the favoured face when the shot was made, in stops from middle grey.
    public var faceStops: Double?
    public var contrast: Double?

    public init(id: String = UUID().uuidString, name: String, angle: AutoCrew.Angle?, take: CameraTake, isPlayers: Bool, faceStops: Double? = nil, contrast: Double? = nil) {
        self.id = id
        self.name = name
        self.angle = angle
        self.take = take
        self.isPlayers = isPlayers
        self.faceStops = faceStops
        self.contrast = contrast
    }
}

/// From `time` on, the film shows this shot.
public struct Cut: Codable, Hashable, Sendable {
    public var time: Double
    public var shot: String
    /// The shot goes on, and somebody has cut it in two all the same.
    public var isSplit: Bool?

    public init(time: Double, shot: String, isSplit: Bool? = nil) {
        self.time = time
        self.shot = shot
        self.isSplit = isSplit
    }
}

public struct SceneWork: Codable, Hashable, Identifiable, Sendable {
    public var id: String { scene }
    public var scene: String
    /// The dressed and lit set.
    public var state: StageState
    public var performance: Performance?
    public var intensity: Double = 1
    public var isLitByPlayer = false
    public var shots: [Shot] = []
    public var cuts: [Cut] = []
    /// Seconds of the performance that made it into the film.
    public var start = 0.4
    public var end: Double?
    /// Pieces of the performance that the editor has taken out, in order. See Cutting.swift.
    public var outs: [ClosedRange<Double>]?
    /// What the sound editor has done with the lines, the noises and the room. See SceneSound.swift.
    public var sound: SceneSound?
    /// Where the music of this scene begins and ends. Nil lets the music of the film go on under it.
    public var cue: MusicCue?
    /// The part through whom the scene is told. Nil leaves it to the script. See `eyes`.
    public var viewpoint: String?
    /// What the whole film has forbidden itself.
    public var rule: Rule?
    /// The camera that the whole film is shot with. Nil leaves it to the camera team. See CameraTest.swift.
    public var package: CameraPackage?
    /// What the director asked of the actors, line by line. Nil leaves them with the page.
    public var reading: Reading?
    /// The page itself, when the player wrote it.
    public var page: ScriptScene?
    /// The language the actors speak. Nil is English, as in every film from before they had a choice.
    public var tongue: Language?
    /// Whether the actors of a silent film are heard all the same. Nil leaves the words on cards. See Originals.swift.
    public var hasVoices: Bool?

    public init(scene: String, state: StageState) {
        self.scene = scene
        self.state = state
    }

    public var script: ScriptScene { page ?? .named(scene) }
    /// A line of the script as the actors say it. What a player wrote is said the way it was written.
    public func spoken(_ line: String) -> String { page == nil ? line.said(in: tongue ?? .english) : line }
    public var range: ClosedRange<Double> {
        let last = performance?.duration ?? 1, from = min(start, last - 0.5)
        return from ... max(from + 0.5, min(end ?? last, last))
    }

    public func shot(_ id: String) -> Shot? { shots.first { $0.id == id } }

    /// The cut on screen at a scene time.
    public func cut(at time: Double) -> Cut? { cuts.last { $0.time <= time + 1e-6 } ?? cuts.first }

    /// Inserts a cut. Cutting to the shot already on screen does nothing, and cuts that now repeat are removed.
    public mutating func cut(to shot: String, at time: Double) {
        guard self.shot(shot) != nil else { return }
        let t = min(max(time, range.lowerBound), range.upperBound)
        // A cut nearly on top of another replaces it. The one at a seam holds two pieces together and stays where it is.
        let kept = cuts.filter { abs($0.time - t) >= 0.2 || ($0.time != t && isSeam($0.time)) }
        cuts = kept
        cuts.append(Cut(time: cuts.isEmpty ? range.lowerBound : t, shot: shot))
        tidy()
    }

    public mutating func moveCut(_ index: Int, to time: Double) {
        guard cuts.indices.contains(index), index > 0 else { return }
        let low = cuts[index - 1].time + 0.25, high = (index + 1 < cuts.count ? cuts[index + 1].time : range.upperBound) - 0.25
        if low < high { cuts[index].time = min(max(time, low), high) }
    }

    public mutating func removeCut(_ index: Int) {
        guard cuts.count > 1, cuts.indices.contains(index) else { return }
        let from = cuts[index].time
        cuts.remove(at: index)
        if index == 0 { cuts[0].time = from }
        tidy()
    }

    /// Deletes a shot and any cut that used it.
    public mutating func removeShot(_ id: String) {
        shots.removeAll { $0.id == id }
        cuts.removeAll { $0.shot == id }
        tidy()
    }

    /// Whether two pieces of the performance meet here because the one between them was taken out.
    func isSeam(_ time: Double) -> Bool { outs?.contains { abs($0.upperBound - time) < 1e-4 } ?? false }

    mutating func tidy() {
        cuts.sort { $0.time < $1.time }
        var kept: [Cut] = []
        for c in cuts where kept.last?.shot != c.shot || c.isSplit == true || isSeam(c.time) { kept.append(c) }
        cuts = kept
    }
}

/// A film in the making. Nothing here is a picture: it is every decision, from which the picture is made.
public struct FilmProject: Codable, Hashable, Identifiable, Sendable {
    /// The jobs a film needs, in the order they happen.
    public enum Job: String, Codable, CaseIterable, Identifiable, Sendable {
        case casting, design, direction, lighting, camera, editing, sound, music, colour, release

        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .casting: "Casting"
            case .design: "Design"
            case .direction: "Direction"
            case .lighting: "Lighting"
            case .camera: "Camera"
            case .editing: "Editing"
            case .sound: "Sound"
            case .music: "Music"
            case .colour: "Colour"
            case .release: "Release"
            }
        }

        /// The roles whose credit this job earns.
        public var roles: [String] {
            switch self {
            case .casting: ["casting"]
            case .design: ["designer", "props", "costume"]
            case .direction: ["director"]
            case .lighting: ["gaffer", "dp"]
            case .camera: ["operator", "focus"]
            case .editing: ["editor"]
            case .sound: ["sounddesign", "foley"]
            case .music: ["composer"]
            case .colour: ["colorist"]
            case .release: ["marketing", "producer"]
            }
        }
    }

    public var id: UUID
    public var title: String
    public var story: String
    public var created: Date
    public var cast: [String: String]
    public var wardrobe: [String: RGB]
    public var scenes: [SceneWork]
    public var grade: Grade
    public var music: ScoreSettings
    public var mix: MixSettings
    /// Jobs the player did in person. The rest went to the crew.
    public var done: Set<Job>
    public var campaign: Campaign
    public var premiere: FilmReport?
    /// Film time of the frame on the poster. Nil until somebody chooses one.
    public var posterTime: Double?
    /// What the player said when the telephone rang, by job. Films from before the telephone have none.
    public var answers: [String: Int]?
    /// The script, when the player wrote it. See OwnFilm.swift.
    public var own: Story?
    /// What has been ticked off on the lists of the production plan.
    public var ticks: Set<String>?
    /// Whether the words stand under the picture. Nil shows them to whoever reads another language than the actors speak.
    public var hasSubtitles: Bool?
    /// Characters that the player has played in person, on the set to walk about on.
    public var acted: Set<String>?
    /// Another print of a real film than the one that was made. See Prints.swift.
    public var printID: String?

    public enum Campaign: String, Codable, CaseIterable, Sendable {
        case festival, internet, cinemas

        public var name: String { ["festival": "Festivals first", "internet": "Online trailer", "cinemas": "Wide in cinemas"][rawValue]! }
        public var note: String {
            switch self {
            case .festival: "Slow and proud. Good reviews count double."
            case .internet: "Fast and loud. A striking look counts double."
            case .cinemas: "Expensive. Sound and picture must both hold up."
            }
        }
    }

    public init(story: Story, title: String? = nil, manifests: (String) -> SetManifest?) {
        id = UUID()
        self.title = title ?? story.title
        self.story = story.id
        created = Date()
        own = story.isOwn ? story : nil
        cast = story.faces ?? ScriptScene.defaultCast[story.scenes[0].id] ?? ["a": "walter", "b": "ines"]
        wardrobe = [:]
        grade = Grade(look: story.look, lookStrength: story.source == nil ? 0.85 : 1)
        music = story.music
        mix = MixSettings()
        done = []
        campaign = .festival
        scenes = []
        scenes = story.scenes.compactMap { page in manifests(page.set).map { scene(page, manifest: $0) } }
        // A real film speaks its own language until somebody has it dubbed.
        if !story.isOwn { for i in scenes.indices { scenes[i].tongue = story.source?.language ?? Wording.language } }
    }

    /// The language of the film, or nil when the player wrote the lines: then they decide.
    public var tongue: Language? { own == nil ? scenes.first?.tongue ?? .english : nil }

    /// Has the film acted in another language. The mouths move differently, so nothing shot before can be used.
    public mutating func speak(_ language: Language) {
        guard let tongue, language != tongue else { return }
        for i in scenes.indices {
            scenes[i].tongue = language
            scenes[i].restage()
        }
        premiere = nil
    }

    /// Whether the words stand under the picture: when nobody decided, for whoever plays in another language than the actors.
    public var showsSubtitles: Bool { hasSubtitles ?? (tongue.map { $0 != Wording.language } ?? (Wording.language != .english || own?.isPersian == true)) }

    public var script: Story { own ?? .named(story) }
    /// Whether it still is what the script was: nobody has worked on it, decided anything or given it another name.
    public var isUntouched: Bool { !isOwn && done.isEmpty && decisions.isEmpty && premiere == nil && rule == nil && title == script.title && !scenes.contains { $0.shots.contains(where: \.isPlayers) } }

    /// Gives a part to someone else, everywhere. Performances must be rehearsed again.
    public mutating func recast(_ part: String, as face: String) {
        let member = CastMember.named(face).id
        guard cast[part] != member else { return }
        cast[part] = member
        own?.faces?[part] = member
        for i in scenes.indices where scenes[i].script.people.contains(part) {
            let wears = Staging.of(scenes[i].script.id).wears
            for k in scenes[i].state.actors.indices where scenes[i].script.character(scenes[i].state.actors[k].id) == part {
                scenes[i].state.actors[k].cast = Act.face(of: member, wearing: wears[scenes[i].state.actors[k].id])
            }
            scenes[i].performance = nil
            scenes[i].shots = []
            scenes[i].cuts = []
        }
        premiere = nil
    }

    /// Puts a scene into the film that was shot on the set to walk about on. The other scenes stay as they are, even when
    /// somebody else plays in them: it is not the first film in which a face changes.
    public mutating func insert(_ work: SceneWork, at index: Int, from footage: FloorPrint) {
        guard scenes.indices.contains(index) else { return }
        scenes[index] = work
        for actor in work.state.actors where !actor.isExtra { cast[work.script.character(actor.id)] = CastMember.named(actor.cast).id }
        if let part = footage.take.part { acted = (acted ?? []).union([work.script.character(part)]) }
        done.formUnion(footage.jobs)
        premiere = nil
    }

    public mutating func dress(_ part: String, in colour: RGB) {
        wardrobe[part] = colour
        for i in scenes.indices { for k in scenes[i].state.actors.indices where scenes[i].script.character(scenes[i].state.actors[k].id) == part { scenes[i].state.actors[k].wardrobe = colour } }
    }

    // MARK: The film as a timeline

    public static let titleLength = 4.0
    public static let gapLength = 0.6

    public enum Moment: Hashable, Sendable {
        case title(Double)
        case scene(index: Int, time: Double, shot: String, isCut: Bool)
        case black
        case credits(Double)
        case end
    }

    public var creditsLength: Double { 16 + Double(Role.all.count) * 0.55 }
    public var picturesLength: Double { scenes.map(\.length).reduce(0, +) + Double(scenes.count) * Self.gapLength }
    public var length: Double { Self.titleLength + picturesLength + creditsLength }

    /// Film time at which a scene starts.
    public func start(ofScene index: Int) -> Double {
        Self.titleLength + scenes.prefix(index).map { $0.length + Self.gapLength }.reduce(0, +)
    }

    /// What is on screen at a film time.
    public func moment(at time: Double) -> Moment {
        if time < Self.titleLength { return .title(max(0, time)) }
        var t = time - Self.titleLength
        for (i, scene) in scenes.enumerated() {
            if t < scene.length {
                let at = scene.stageTime(at: t)
                guard let cut = scene.cut(at: at) else { return .black }
                return .scene(index: i, time: at, shot: cut.shot, isCut: at - max(cut.isSplit == true ? 0 : cut.time, scene.pieceStart(at: at)) < 1.0 / 24)
            }
            t -= scene.length
            if t < Self.gapLength { return .black }
            t -= Self.gapLength
        }
        return t < creditsLength ? .credits(t) : .end
    }

    /// The words spoken at a film time, in lines short enough to read. In a silent film they stand on cards.
    public func subtitle(at time: Double) -> [String] {
        guard case let .scene(index, t, _, _) = moment(at: time), !scenes[index].isSilent, let lines = scenes[index].performance?.lines, let i = lines.lastIndex(where: { $0.line.time <= t }) else { return [] }
        let line = lines[i].line, end = min(line.time + max(line.duration, 1) + 0.5, i + 1 < lines.count ? lines[i + 1].line.time : .infinity)
        guard t < end else { return [] }
        let text = line.text.said, words = text.split(separator: " ")
        // Two lines of about the same length read better than a full one with a word left over.
        let limit = text.count > 46 ? max(30, text.count / 2 + 6) : 46
        return words.reduce(into: [String]()) { rows, word in
            if let last = rows.last, last.count + word.count < limit { rows[rows.count - 1] = last + " " + word } else { rows.append(String(word)) }
        }
    }

    public var isShot: Bool { !scenes.isEmpty && scenes.allSatisfy { scene in !scene.cuts.isEmpty && scene.performance != nil && scene.cuts.allSatisfy { scene.shot($0.shot) != nil } } }

    /// What the people in a scene are called in the story, by part. On a set that is what everybody calls them.
    public func names(in work: SceneWork) -> [String: String] {
        Dictionary(uniqueKeysWithValues: work.state.actors.filter { !$0.isExtra }.map { ($0.id, script.character(work.script.character($0.id))) })
    }

    /// Two columns for the end titles: the job, and who did it.
    public func credits(player: String, earned: Set<String>) -> [(role: Role, name: String)] {
        let byPlayer = Set(done.flatMap(\.roles)).union(isOwn ? ["story", "writer"] : [])
        return Role.all.map { role in
            if role.id == "actor" { return (role, cast.sorted { $0.key < $1.key }.map { acted?.contains($0.key) == true ? player : CastMember.named($0.value).name.said }.joined(separator: say(", "))) }
            return (role, byPlayer.contains(role.id) || (earned.contains(role.id) && Self.crewRoles.contains(role.id)) ? player : "The Company")
        }
    }

    /// Jobs without their own page in the film builder: whoever has learned them does them.
    static let crewRoles: Set<String> = {
        let covered = Set(Job.allCases.flatMap(\.roles))
        return Set(Role.all.map(\.id)).subtracting(covered).subtracting(["actor"])
    }()
}

public extension AutoCrew {
    /// Lens, stop and filters a camera team would load for a scene.
    static func stock(for scene: ScriptScene, manifest: SetManifest? = nil) -> CameraState {
        var c = CameraState(focalLength: 40, whiteBalance: 3600, aspect: scene.source?.aspect ?? .scope)
        c.exposure = ExposureSettings(tStop: 2.8, exposureIndex: 800, neutralDensity: 0)
        let family = scene.set.setFamily, isDay = (6 ... 17.3).contains(scene.hour), isOutside = scene.set.isOpenAirSet
        if let manifest, !isOutside, isDay, let light = daylight(in: manifest) {
            c.exposure = ExposureSettings(tStop: 4, exposureIndex: 800, neutralDensity: min(max((2 + log2(light / 0.13)).rounded(), 0), 6))
            // Light from a window is blue beside the sun, and a warm scene wants none of that.
            c.whiteBalance = scene.mood == .warm ? 6600 : scene.mood == .day ? 5800 : 5000
            return c
        }
        // A room of one's own by night is lit by its lamps, whatever stands in it.
        let isOwnNight = !isOutside && scene.place != nil && !isDay
        // Whoever plays a bright scene of their own in one of the studio's rooms wants its windows.
        let isBright = !isOutside && isDay && scene.mood == .day && scene.place != nil && !scene.set.isMeasuredSet
        switch isBright ? "living" : isOwnNight || scene.set.isMeasuredSet && !isOutside ? "room" : family {
        case "living":
            c.exposure = ExposureSettings(tStop: 4, exposureIndex: 800, neutralDensity: 2)
            c.whiteBalance = 5400
        case "desert":
            c.exposure = ExposureSettings(tStop: 4, exposureIndex: 400, neutralDensity: scene.hour > 18 ? 1 : 7)
            c.whiteBalance = scene.hour > 18 ? 4600 : 5600
        case "alley":
            c.exposure = ExposureSettings(tStop: isDay ? 4 : 2, exposureIndex: 800, neutralDensity: isDay ? 6 : 0)
            if isDay { c.whiteBalance = 5600 }
        case "cafe":
            if isDay { c.exposure = ExposureSettings(tStop: 4, exposureIndex: 800, neutralDensity: 2) }
            c.whiteBalance = isDay ? 5400 : 3300
        case "school":
            if isDay { c.exposure = ExposureSettings(tStop: 4, exposureIndex: 800, neutralDensity: 2) }
            c.whiteBalance = isDay ? 5400 : 3200
        case "ward": c.whiteBalance = 4000
        case "yard":
            let isLow = scene.hour < 8 || scene.hour > 16.4
            c.exposure = ExposureSettings(tStop: isDay && !isLow ? 4 : 2.8, exposureIndex: 800, neutralDensity: isDay && !isLow ? 6 : isDay && scene.hour < 12 ? 3 : 0)
            c.whiteBalance = isDay && !isLow ? 5600 : isDay && scene.hour < 12 ? 5200 : 4000
        case "roof", "florist":
            c.exposure = ExposureSettings(tStop: isDay ? 4 : 2, exposureIndex: 800, neutralDensity: isDay ? 6 : 0)
            if isDay { c.whiteBalance = 5600 }
        default: break
        }
        return c
    }

    /// How big the windows of a room somebody measured are for its floor. The studio's own sets are lit as they were built.
    static func daylight(in manifest: SetManifest) -> Double? {
        guard manifest.id.isMeasuredSet, !manifest.isExterior else { return nil }
        let glass = manifest.practicals.filter(\.isWindow).map { $0.width * $0.height }.reduce(0, +), floor = Double((manifest.high.x - manifest.low.x) * (manifest.high.z - manifest.low.z))
        return glass > 0.05 && floor > 0 ? glass / floor : nil
    }

    /// The white of a camera after a look at the light on the faces, so that skin looks like skin. `warmth` is what the meter
    /// says now, in mired, and `target` what it should say: a little warm is kind.
    static func balance(_ kelvin: Double, warmth: Double, target: Double) -> Double {
        guard abs(warmth - target) > 6 else { return kelvin }
        return min(10000, max(2200, 1e6 / max(1e6 / kelvin + warmth - target, 100)))
    }

    /// Corrects the exposure after a meter reading: glass first, then iris, then sensitivity.
    static func expose(_ e: ExposureSettings, faceStops: Double, target: Double = -0.1) -> ExposureSettings {
        var out = e
        var off = faceStops - target
        guard abs(off) > 0.15 else { return e }
        if off > 0 {
            let glass = min(7 - out.neutralDensity, off.rounded(.down))
            if glass > 0 { out.neutralDensity += glass; off -= glass }
            out.tStop = min(16, out.tStop * pow(2, off / 2))
        } else {
            let glass = min(out.neutralDensity, (-off).rounded(.up))
            if glass > 0 { out.neutralDensity -= glass; off += glass }
            let open = min(2 * log2(out.tStop / 1.8), max(0, -off))
            if open > 0 { out.tStop /= pow(2, open / 2); off += open }
            if off > 0 { out.tStop = min(16, out.tStop * pow(2, off / 2)) } else { out.exposureIndex = min(3200, out.exposureIndex * pow(2, -off)) }
        }
        return out
    }

    /// Shoots an angle for the whole scene: stands the camera, then follows the actors with a calm hand.
    static func shoot(_ angle: Angle, state: StageState, performance: Performance, manifest: SetManifest, rule: Rule? = nil, people: (Double) -> People) -> Shot {
        let first = people(0), lens = rule?.lens
        // Choose the side of the line once, and stay there.
        let side: Float? = if let a = first["a"], let b = first["b"] { self.side(a, b, manifest) } else { nil }
        func moments() -> [People] { stride(from: 0.0, through: performance.duration, by: 0.5).map(people) }
        func stand(_ now: People) -> CameraState { camera(angle, base: state.camera, people: now, manifest: manifest, side: side, lens: lens) }
        let take: CameraTake
        switch rule {
        case .still:
            var c = locked(angle, moments: moments(), manifest: manifest, stand: stand)
            take = CameraTake(base: c, recording: performance.duration) { t, _ in
                // The last thing that a camera assistant is still allowed to do.
                if let id = angle.favours, let person = people(t)[id] { c.focusDistance += (Operator.focusDistance(c, to: person.eyes) - c.focusDistance) * 0.14 }
                return c
            }
        case .apart where first.count > 1:
            let watched = moments(), partner = alone(angle) == "a" ? "b" : "a"
            // People walk faster than a camera follows. So every place is tried out, and the first in which nobody walks into the picture is taken.
            var best: (take: CameraTake, seen: Int)?
            for turn in turns where best?.seen != 0 {
                let take = follow(angle, performance: performance, hand: turn == nil ? 0.5 : nil, people: people) { single(angle, base: state.camera, people: $0, manifest: manifest, side: side, turn: turn) }
                let seen = watched.indices.count { i in
                    let c = take.camera(at: Double(i) * 0.5)
                    guard let other = watched[i][partner], let face = watched[i][alone(angle)] else { return false }
                    return shows(c, other) || isBlocked(from: c.position, to: face.eyes, manifest)
                }
                if seen < best?.seen ?? .max { best = (take, seen) }
            }
            take = best?.take ?? follow(angle, performance: performance, people: people, stand: stand)
        default: take = follow(angle, performance: performance, people: people, stand: stand)
        }
        return Shot(id: "auto.\(angle.rawValue)", name: name(angle, under: rule), angle: angle, take: take, isPlayers: false)
    }

    /// A camera that goes with the actors. `stand` says where it would like to be, `hand` how quickly it gets there.
    private static func follow(_ angle: Angle, performance: Performance, hand: Float? = nil, people: (Double) -> People, stand: (People) -> CameraState) -> CameraTake {
        let isStill = performance.tracks.values.allSatisfy(\.moves.isEmpty)
        // Whoever was filmed on a set to walk about on goes where they like. The legs stay where they are, and the head follows.
        let isOnLegs = isStill && performance.tracks.values.contains { $0.path != nil }
        let hand = hand ?? (isStill && !isOnLegs ? 0.035 : 0.14)
        var c = stand(people(0))
        return CameraTake(base: c, recording: performance.duration) { t, i in
            // Follow at ten readings a second; the smoothing hides the steps.
            guard i.isMultiple(of: 3) else { return c }
            let now = people(t), wanted = stand(now)
            var turn = (wanted.yaw - c.yaw).remainder(dividingBy: 2 * .pi)
            if !turn.isFinite { turn = 0 }
            c.yaw += turn * hand
            c.pitch += (wanted.pitch - c.pitch) * hand
            // Locked legs, and just enough pan to keep the eyes placed.
            if !isStill {
                c.position += (wanted.position - c.position) * hand
                c.focalLength += (wanted.focalLength - c.focalLength) * Double(hand)
            }
            if let id = angle.favours ?? (now["a"] == nil ? now.keys.first : "a"), let p = now[id] {
                let sharp = angle == .master || angle == .insert ? wanted.focusDistance : Operator.focusDistance(c, to: p.eyes)
                c.focusDistance += (sharp - c.focusDistance) * 0.4
            }
            return c
        }
    }

    /// The one place for a camera that may not follow: the frame that holds whoever it is for the longest.
    private static func locked(_ angle: Angle, moments: [People], manifest: SetManifest, stand: (People) -> CameraState) -> CameraState {
        let steps = max(1, moments.count / 16)
        var best = stand(moments.first ?? [:]), most = -1.0
        for i in Swift.stride(from: 0, to: moments.count, by: steps) {
            let view = stand(moments[i])
            var held = 0.0
            for now in moments {
                let wanted = angle.favours.map { [$0] } ?? now.keys.sorted()
                let isGood = wanted.allSatisfy { name in
                    guard let face = now[name], let seen = face.framed(by: view), seen.isInFront else { return false }
                    return (0.08 ... 0.92).contains(seen.eyes.x) && (0.1 ... 0.7).contains(seen.eyes.y) && !isBlocked(from: view.position, to: face.eyes, manifest)
                }
                if isGood { held += 1 }
            }
            // Of two frames that hold as long, the later one has everybody where they stay.
            if held >= most { (best, most) = (view, held) }
        }
        return best
    }

    /// A plain, honest edit: establish, then favour whoever carries the moment. The one whose scene it is also has the
    /// moments in which somebody else is talking. With `people` it also looks whether a picture has the face in it that it is for,
    /// and shows all of the room while somebody walks through it.
    static func edit(_ work: SceneWork, people: ((Double) -> People)? = nil) -> [Cut] {
        guard let play = work.performance, !work.shots.isEmpty else { return [] }
        func shows(_ shot: Shot, _ part: String?, _ time: Double) -> Bool {
            guard let people else { return true }
            return [0.4, 1.2].allSatisfy { later in
                let t = min(time + later, play.duration), now = people(t), camera = shot.take.camera(at: t), inside = 0.02 ... 0.98
                return (part.map { [$0] } ?? now.keys.sorted()).allSatisfy { name in
                    guard let face = now[name], let seen = face.framed(by: camera) else { return false }
                    return seen.isInFront && inside.contains(seen.eyes.x) && inside.contains(seen.eyes.y) && (part == nil || simd_dot(face.facing, simd_normalize(camera.position - face.eyes)) > 0)
                }
            }
        }
        func isWalking(_ time: Double) -> Bool {
            guard let people else { return false }
            let now = people(max(0, time)), later = people(min(play.duration, time + 0.6))
            return now.contains { name, person in later[name].map { simd_distance($0.chest, person.chest) > 0.3 } ?? false }
        }
        func pick(_ part: String?, tight: Bool, not previous: String?, at time: Double = 0) -> Shot? {
            let mine = work.shots.filter { $0.isPlayers }
            func fits(_ s: Shot) -> Bool { s.id != previous && s.angle?.favours == part && (part == nil || ((s.angle == .closeA || s.angle == .closeB) == tight)) && shows(s, part, time) }
            return mine.first(where: fits) ?? work.shots.first(where: fits) ?? work.shots.first { $0.id != previous && $0.angle?.favours == part && shows($0, part, time) }
        }
        var cuts: [Cut] = []
        let opening = pick(nil, tight: false, not: nil) ?? work.shots[0]
        cuts.append(Cut(time: work.range.lowerBound, shot: opening.id))
        let lines = play.lines
        for (i, item) in lines.enumerated() {
            let isLate = Double(i) >= Double(lines.count) * 0.55, isHeavy = item.line.duration > 3.2
            // Come in just before the line: the audience sees the thought first.
            let time = item.line.time - 0.3
            // Whoever walks needs a room to walk through.
            if isWalking(time), let last = cuts.last, time - last.time > 1.3, let wide = pick(nil, tight: false, not: last.shot, at: time) {
                cuts.append(Cut(time: time, shot: wide.id))
                continue
            }
            // The last thing they are told lands on the face it is meant for.
            if isLate, let eyes = work.eyes, item.actor != eyes, i == lines.lastIndex(where: { $0.actor != eyes }), let last = cuts.last, time - last.time > 1.3, i > 0, let shot = pick(eyes, tight: true, not: nil, at: time) {
                if shot.id != last.shot { cuts.append(Cut(time: time, shot: shot.id)) }
                continue
            }
            if let last = cuts.last, time - last.time > 1.3 || i == 0 && time - last.time > 0.9, let shot = pick(item.actor, tight: isLate, not: last.shot, at: time) {
                cuts.append(Cut(time: time, shot: shot.id))
            }
            if isHeavy, work.eyes != item.actor, let other = play.tracks.keys.first(where: { $0 != item.actor }), let last = cuts.last, let shot = pick(other, tight: isLate, not: last.shot, at: item.line.time + item.line.duration * 0.62) {
                let reaction = item.line.time + item.line.duration * 0.62
                if reaction - last.time > 1.3 { cuts.append(Cut(time: reaction, shot: shot.id)) }
            }
        }
        // Leave wide when there is time to breathe.
        if let last = lines.last, work.range.upperBound - (last.line.time + last.line.duration) > 1.4, let shot = pick(nil, tight: false, not: cuts.last?.shot) {
            cuts.append(Cut(time: last.line.time + last.line.duration + 0.5, shot: shot.id))
        }
        cuts = cuts.filter { work.range.contains($0.time) }
        return work.rule?.cuts.map { trimmed(cuts, to: $0, until: work.range.upperBound) } ?? cuts
    }
}
