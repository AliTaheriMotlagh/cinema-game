import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// What it takes to shoot a film for real, worked out from the one on the stage: every setup, lamp, day and person, and
/// what will not work. The times are those of a small crew that knows its job; nothing here is a price.
public struct ProductionPlan: Sendable {
    /// How the camera gets through a shot.
    public enum Move: String, Codable, Sendable {
        case still, pan, travel

        public var name: String {
            switch self {
            case .still: "Holds still"
            case .pan: "Pans and tilts"
            case .travel: "Travels"
            }
        }

        /// Minutes from “cut” on the last setup until this one is ready to roll.
        var minutes: Int {
            switch self {
            case .still: 20
            case .pan: 25
            case .travel: 45
            }
        }
    }

    /// One place for the camera, with its lens on it.
    public struct Setup: Hashable, Identifiable, Sendable {
        public var id: String { "\(scene).\(shot)" }
        public var scene: Int
        /// As the clapper loader writes it: 2B is the second setup of scene 2.
        public var number: String
        public var shot: String
        public var name: String
        public var angle: AutoCrew.Angle?
        public var size: ShotSize?
        public var lens: Double
        public var height: Double
        public var distance: Double?
        public var stop: Double
        public var filter: Double
        /// What is sharp, in metres from the lens.
        public var sharp: ClosedRange<Double>
        public var move: Move
        public var support: CameraSupport
        public var favours: String?
        /// Seconds of it in the finished film.
        public var seconds: Double
        /// The moment of the scene that shows it best.
        public var time: Double
        public var minutes: Int
        public var faceStops: Double?
    }

    public struct Lamp: Hashable, Identifiable, Sendable {
        public var id: String { fixture.id }
        public var fixture: Fixture
        public var count: Int
    }

    public struct Scene: Hashable, Identifiable, Sendable {
        public enum Light: String, Sendable { case day, dusk, night }

        public var id: String
        public var index: Int
        public var heading: String
        public var place: String
        public var set: String
        public var isExterior: Bool
        public var light: Light
        public var seconds: Double
        public var people: [String]
        public var setups: [Setup]
        public var lamps: [Lamp]
        public var minutes: Int

        public var watts: Double { lamps.reduce(0) { $0 + $1.fixture.watts * Double($1.count) } }
        /// Current at 230 volts.
        public var amperes: Double { watts / 230 }
    }

    /// A piece of a scene on a day of the calendar.
    public struct Slot: Hashable, Sendable {
        public var scene: Int
        public var minutes: Int
        /// The scene started on an earlier day.
        public var isRest: Bool
    }

    public struct Day: Hashable, Identifiable, Sendable {
        public var id: Int { number }
        public var number: Int
        public var place: String
        public var light: Scene.Light
        public var slots: [Slot]
        /// When the crew arrives and when it goes home, in hours of the clock. Past midnight the count goes on.
        public var call: Double
        public var wrap: Double

        public var minutes: Int { slots.reduce(0) { $0 + $1.minutes } }
    }

    public struct Warning: Hashable, Identifiable, Sendable {
        public enum Weight: Int, Sendable { case stops, costs, mind }

        public var id: String
        public var weight: Weight
        public var scene: Int?
        public var title: Phrase
        public var advice: Phrase
    }

    public var scenes: [Scene]
    public var days: [Day]
    public var warnings: [Warning]
    /// Days on which each character is needed.
    public var calls: [String: [Int]]
    /// Heads on the set, actors not counted: as many as there are, or as many as it takes.
    public var crew: Int
    /// As many as it takes to work at the speed of the plan.
    public var needed: Int

    public var setups: [Setup] { scenes.flatMap(\.setups) }
    public var seconds: Double { scenes.map(\.seconds).reduce(0, +) }
    public var places: [String] { scenes.reduce(into: []) { if !$0.contains($1.place) { $0.append($1.place) } } }
    /// Every lamp to order: the most that any scene needs at once.
    public var lamps: [Lamp] {
        var most: [String: Lamp] = [:]
        for lamp in scenes.flatMap(\.lamps) where lamp.count > most[lamp.id]?.count ?? 0 { most[lamp.id] = lamp }
        return most.values.sorted { ($0.fixture.watts, $0.id) > ($1.fixture.watts, $1.id) }
    }

    /// A day is ten hours. One of them is lunch, and one goes on arriving and packing up.
    public static let workingDay = 480
    /// How long the last light is good for.
    public static let duskLight = 40
    /// More setups than this is a day that somebody will talk about for years.
    public static let manySetups = 14

    public init(_ film: FilmProject, manifests: (String) -> SetManifest?, people: (Int, Double) -> People) {
        let kit = film.own?.kit
        scenes = film.scenes.enumerated().compactMap { i, work in manifests(work.state.set).map { Self.scene(film, i, work, manifest: $0) { people(i, $0) } } }
        let hasRails = scenes.flatMap(\.setups).contains { $0.move == .travel }, most = scenes.map { $0.lamps.reduce(0) { $0 + $1.count } }.max() ?? 0
        needed = 8 + (hasRails ? 1 : 0) + (most > 4 ? 1 : 0) + (scenes.contains { $0.isExterior } ? 1 : 0)
        crew = kit?.crew ?? needed
        let pace = Kit.pace(crew: kit?.crew, needed: needed)
        if pace > 1 {
            for i in scenes.indices {
                for k in scenes[i].setups.indices { scenes[i].setups[k].minutes = Int((Double(scenes[i].setups[k].minutes) * pace / 5).rounded(.up)) * 5 }
                scenes[i].minutes = scenes[i].setups.reduce(0) { $0 + $1.minutes }
            }
        }
        days = Self.schedule(scenes, workingDay: kit?.workingDay ?? Self.workingDay)
        calls = [:]
        for day in days { for letter in Set(day.slots.flatMap { [scenes] in scenes[$0.scene].people }) { calls[letter, default: []].append(day.number) } }
        warnings = Self.check(film, scenes: scenes, days: days, calls: calls, needed: needed, people: people)
    }

    // MARK: Scenes and setups

    private static func scene(_ film: FilmProject, _ index: Int, _ work: SceneWork, manifest: SetManifest, people: (Double) -> People) -> Scene {
        let page = work.script, isDark = page.mood == .night || page.mood == .tense
        let light: Scene.Light = manifest.isExterior && (17.3 ... 19).contains(page.hour) ? .dusk : isDark || !(6 ... 19).contains(page.hour) ? .night : .day
        var counts: [String: Int] = [:]
        for lamp in work.state.lights where lamp.isOn { counts[lamp.fixture, default: 0] += 1 }
        let lamps = counts.map { Lamp(fixture: .named($0), count: $1) }.sorted { ($0.fixture.watts, $0.id) > ($1.fixture.watts, $1.id) }

        // What is in the film, and what the player went out to get.
        var setups: [Setup] = work.shots.compactMap { shot in
            let uses = work.cuts.indices.filter { work.cuts[$0].shot == shot.id }
            guard !uses.isEmpty || shot.isPlayers else { return nil }
            func end(_ k: Int) -> Double { k + 1 < work.cuts.count ? work.cuts[k + 1].time : work.range.upperBound }
            let seconds = uses.reduce(0) { $0 + end($1) - work.cuts[$1].time }
            let longest = uses.max { end($0) - work.cuts[$0].time < end($1) - work.cuts[$1].time }
            let time = longest.map { (work.cuts[$0].time + end($0)) / 2 } ?? min(1.5, (work.performance?.duration ?? 3) / 2)
            let camera = shot.take.camera(at: time), now = people(time), who = shot.angle?.favours ?? now.min { simd_distance($0.value.eyes, camera.position) < simd_distance($1.value.eyes, camera.position) }?.key
            let subject = who.flatMap { now[$0] }, move = shot.take.move, sharp = camera.depthOfField
            return Setup(
                scene: index, number: "", shot: shot.id, name: shot.name, angle: shot.angle, size: subject?.framed(by: camera)?.shotSize, lens: camera.focalLength, height: Double(camera.position.y),
                distance: subject.map { Double(simd_distance($0.eyes, camera.position)) }, stop: camera.exposure.tStop, filter: camera.exposure.neutralDensity, sharp: sharp.near ... max(sharp.near, min(sharp.far, 999)),
                move: move.travel > 0.45 ? .travel : move.peakTurn > 6 ? .pan : .still, support: camera.support, favours: shot.angle?.favours, seconds: seconds, time: time, minutes: 0, faceStops: shot.faceStops
            )
        }
        // The wide first, while everybody is fresh and nothing is hidden. Then one side of the room, and then the other.
        func order(_ s: Setup) -> (Int, Int, Double) { (s.favours == nil ? 0 : s.favours == "a" ? 1 : 2, s.angle == .closeA || s.angle == .closeB ? 1 : 0, -s.seconds) }
        setups.sort { order($0) < order($1) }
        let takes = Double(5) * ((work.performance?.duration ?? page.length) + 60) / 60, isLit = !lamps.isEmpty
        for i in setups.indices {
            setups[i].number = "\(index + 1)" + String(UnicodeScalar(UInt8(65 + min(i, 25))))
            let isTurned = i > 0 && isLit && setups[i].favours != nil && setups[i].favours != setups[i - 1].favours
            let ready = i == 0 ? 45 + 6 * lamps.reduce(0) { $0 + $1.count } : setups[i].move.minutes + (isTurned ? 15 : 0)
            setups[i].minutes = Int(((Double(ready) + takes) * (manifest.isExterior && light == .night ? 1.2 : 1) / 5).rounded(.up)) * 5
        }
        return Scene(
            id: work.scene, index: index, heading: page.title, place: page.place.flatMap { $0.isEmpty ? nil : $0 } ?? manifest.name, set: page.set, isExterior: manifest.isExterior, light: light,
            seconds: work.performance == nil ? page.length : work.length, people: page.people, setups: setups, lamps: lamps, minutes: setups.reduce(0) { $0 + $1.minutes }
        )
    }

    // MARK: Days

    /// Everything in one place on one day, by the same light. Scenes that share a place are shot together, whatever their order in the film.
    private static func schedule(_ scenes: [Scene], workingDay: Int) -> [Day] {
        var groups: [(place: String, light: Scene.Light, scenes: [Int])] = []
        // Inside, the hour is only a question of lamps.
        func light(_ s: Scene) -> Scene.Light { s.isExterior ? s.light : .day }
        for s in scenes {
            if let g = groups.firstIndex(where: { $0.place == s.place && $0.light == light(s) }) { groups[g].scenes.append(s.index) } else { groups.append((s.place, light(s), [s.index])) }
        }
        // Outside first: when it rains, there is still a room to go to. Nights last, so that nobody has to turn round twice.
        func weight(_ g: (place: String, light: Scene.Light, scenes: [Int])) -> Int { g.light == .night ? 3 : g.light == .dusk ? 2 : scenes[g.scenes[0]].isExterior ? 0 : 1 }
        var days: [Day] = []
        for group in groups.enumerated().sorted(by: { (weight($0.element), $0.offset) < (weight($1.element), $1.offset) }).map(\.element) {
            let most = group.light == .dusk ? duskLight : workingDay
            var slots: [Slot] = [], left = most
            func close() {
                guard !slots.isEmpty else { return }
                let start: Double = group.light == .night ? 18 : group.light == .dusk ? 14 : 8
                let used = Double(slots.reduce(0) { $0 + $1.minutes }) / 60
                days.append(Day(number: days.count + 1, place: group.place, light: group.light, slots: slots, call: start, wrap: start + (group.light == .dusk ? 5.5 : used + 1 + (used > 5 ? 1 : 0))))
                slots = []
                left = most
            }
            for i in group.scenes {
                var rest = scenes[i].minutes, isRest = false
                // A scene that would be cut in two waits for the morning, unless it is longer than any day.
                if rest > left, rest <= most { close() }
                while rest > 0 {
                    if left < 30 { close() }
                    let part = min(rest, left)
                    slots.append(Slot(scene: i, minutes: part, isRest: isRest))
                    (rest, left, isRest) = (rest - part, left - part, true)
                }
            }
            close()
        }
        return days
    }

    // MARK: What will not work

    private static func check(_ film: FilmProject, scenes: [Scene], days: [Day], calls: [String: [Int]], needed: Int, people: (Int, Double) -> People) -> [Warning] {
        let kit = film.own?.kit
        var out: [Warning] = []
        func warn(_ id: String, _ weight: Warning.Weight, _ scene: Int? = nil, _ title: Phrase, _ advice: Phrase) { out.append(Warning(id: scene.map { "\(id).\($0)" } ?? id, weight: weight, scene: scene, title: title, advice: advice)) }

        if film.own?.change?.allSatisfy(\.isWhitespace) == true {
            warn("change", .stops, nil, "Nobody can say yet what is different at the end of this film.", "Write one sentence about it with your idea. Every scene has to earn its place against that sentence.")
        }
        if let crew = kit?.crew, crew < needed {
            warn("crew", .costs, nil, "The shots in this plan keep \(needed) people busy, and you are \(crew).", "Everything takes longer, and the days above count with it. Or put the camera on a tripod and light once for two setups.")
        }
        for scene in scenes {
            let work = film.scenes[scene.index], page = work.script, n = scene.index + 1, i = scene.index, location = film.own?.location(page.set)
            if page.isBlank, page.beats.count < 3 { warn("blank", .stops, i, "Scene \(n) has nothing in it yet.", "Write what they say, or what they do while they say nothing.") }
            else if page.beats.contains(where: { if case let .line(text) = $0.kind { text.allSatisfy(\.isWhitespace) } else { false } }) { warn("line", .stops, i, "In scene \(n) somebody has a line that nobody has written.", "Write it, or make it a look. An actor who does not know will ask on the day.") }
            if page.aim?.allSatisfy(\.isWhitespace) == true { warn("aim", .costs, i, "Scene \(n) has no job.", "Say in one sentence what has changed when it is over. If nothing has, save the money and cut it.") }
            if !page.isBlank, page.people.count > 1 {
                let acting = Critics.judgeActing(work)
                if acting.score < 0.45 { warn("acting", .costs, i, "Scene \(n): \(acting.note)", "Go through it line by line, in Direction, and give each of them something to want from the other.") }
            }
            if scene.seconds > 100, scene.setups.count < 4, !page.beats.contains(where: { if case .walk = $0.kind { true } else { false } }) {
                warn("still", .mind, i, "Scene \(n) stays where it is for \(Int(scene.seconds)) seconds.", "Give somebody a reason to get up, or find one more angle that shows something new.")
            }

            if scene.light == .dusk, scene.minutes > duskLight {
                let evenings = (scene.minutes + duskLight - 1) / duskLight
                warn("dusk", .stops, i, "Scene \(n) needs \(scene.minutes) minutes of a light that lasts about \(duskLight).", "Come back on \(evenings) evenings, or shoot only the wide in the last light and the faces before it, with a lamp for the sun.")
            }
            if !scene.isExterior, scene.light == .night { warn("black", .mind, i, "Scene \(n) is night, and it is inside.", "Black cloth over the windows, and you can shoot it after breakfast. Put a lamp outside for the street.") }
            if !scene.isExterior, scene.light == .day { warn("sun", .mind, i, "In scene \(n) the sun moves and your scene does not.", "Shoot everything that sees the window in one go, or put a daylight lamp outside it and hang a cloth over the sky.") }

            if scene.isExterior, scene.watts > 0 {
                warn("power", .stops, i, "Scene \(n) needs \(Int(scene.watts)) watts, and there is no socket out there.", "A quiet generator, sixty metres of cable to keep it away from the microphone, and one person who looks after both.")
            } else if scene.amperes > (location?.amperes ?? 16) * 0.8 {
                warn("power", .stops, i, "Scene \(n) draws \(Int(scene.amperes.rounded(.up))) amperes, and the fuse gives \(Int(location?.amperes ?? 16)).", "Find the fuse box on the first visit. Share the lamps out over circuits, or order smaller ones that eat less.")
            }

            let walks = page.beats.contains { if case .walk = $0.kind { true } else { false } }
            for setup in scene.setups {
                let depth = setup.sharp.upperBound - setup.sharp.lowerBound
                if depth < 0.13, setup.move != .still || walks { warn("focus.\(setup.shot)", .costs, i, "In setup \(setup.number) only \(Int((depth * 100).rounded())) centimetres are sharp, and something moves.", "Tape marks on the floor, measure them, and give the focus puller a rehearsal. Or bring more light and close the iris.") }
                if let stops = setup.faceStops, stops < -3.2 { warn("dark.\(setup.shot)", .costs, i, "In setup \(setup.number) the face is \(-stops, digits: 1) stops under.", "Bring the key closer before you open the iris. In the grade you would find noise, and no face.") }
                if let stops = setup.faceStops, stops > 1.6 { warn("bright.\(setup.shot)", .costs, i, "In setup \(setup.number) the face is \(stops, digits: 1) stops over.", "A filter on the lens, or a silk over the actor. What has burnt out never comes back.") }
            }
            if let kit {
                for (lens, setups) in Dictionary(grouping: scene.setups, by: \.lens).sorted(by: { $0.key < $1.key }) {
                    guard let mine = kit.substitute(for: lens), let first = setups.first else { continue }
                    let far = first.distance.map { $0 * mine / lens } ?? 2
                    warn("lens.\(Int(lens))", .costs, i, "Setup \(first.number) was made with a \(Int(lens)) mm lens, and you have none.", "With your \(Int(mine)) mm the camera stands \(far, digits: 1) metres from the face. Try it in Camera, because the room behind the face changes too.")
                }
                let missing = scene.lamps.reduce(0) { $0 + kit.missing($1) }
                if missing > 0 { warn("lamps", .stops, i, "Scene \(n) is lit with \(missing) lamps more than you have.", "Rent them, or take the lamps out in Lighting until it still looks right with yours. A window and a white sheet are a lamp too.") }
                if let limit = kit.sensitivity, work.state.camera.exposure.exposureIndex > limit * 1.05 {
                    warn("noise.iso", .costs, i, "Scene \(n) is exposed for ISO \(Int(work.state.camera.exposure.exposureIndex)), and your camera is good up to \(Int(limit)).", "More light, a wider iris, or a shot that may be darker. Noise cannot be graded away.")
                }
            }
            if let location { check(location, scene, work, n, warn: { warn($0, $1, i, $2, $3) }) }
            if crosses(work, people: { people(i, $0) }) { warn("axis", .costs, i, "In scene \(n) a cut crosses the line.", "Move one of the two cameras, or shoot a neutral frame from the middle of the line and put it in between.") }

            if page.weather == .wet || page.weather == nil && ["alley", "roof"].contains(page.set) { warn("wet", .costs, i, "Scene \(n) plays on wet ground.", "A tank or forty buckets, a drain that works, and dry shoes for everybody. Wet it again before every take, or the cuts will show.") }
            if page.weather == .mist { warn("mist", .costs, i, "There is mist in scene \(n).", scene.isExterior ? "A smoke machine with a long hose, a day without wind, and a call to the fire brigade before a neighbour makes it." : "A haze machine, somebody who keeps the level the same from take to take, and a word with whoever owns the smoke alarm.") }
            if location.map({ $0.pieces.contains { $0.prop == "fire" } }) ?? (page.set == "desert"), work.state.practicals["fire"]?.isOn != false, !work.state.struck.contains("fire") { warn("fire", .stops, i, "There is an open fire in scene \(n).", "A permit, two extinguishers, and one person who does nothing else but watch it.") }
            if scene.isExterior, location.map({ $0.pieces.contains { $0.prop == "car" } }) ?? ["alley", "desert"].contains(page.set), !work.state.struck.contains("covered car") { warn("car", .mind, i, "There is a car in scene \(n).", "Whose is it, who may drive it, is it insured, and where is the second key?") }
            if scene.isExterior { warn("noise", .mind, i, "Scene \(n) is outside, and so is everybody else.", "Stand there for ten minutes at the same hour on the same day of the week, with headphones on, before you sign for the place.") }
            if walks, !page.isBlank { warn("walk", .mind, i, "Somebody walks and talks in scene \(n).", "Put a radio microphone on them, and walk the boom's way before you lay the rail.") }
            if page.weather == .wet, !page.people.isEmpty { warn("clothes", .costs, i, "Clothes get wet in scene \(n).", "Two of everything they wear, three if they fall. And a warm room with a door that shuts.") }
        }
        for day in days {
            let count = day.slots.reduce(0) { n, slot in n + scenes[slot.scene].setups.count * slot.minutes / max(scenes[slot.scene].minutes, 1) }
            if count > manySetups { warn("many.\(day.number)", .stops, nil, "Day \(day.number) has \(count) setups.", "Twelve is a good day, and fifteen is a heroic one. Decide now which three you can do without.") }
        }
        for (one, two) in zip(days, days.dropFirst()) where one.light == .night && two.light != .night { warn("rest", .stops, nil, "Day \(two.number) follows a night.", "People need eleven hours between going home and coming back. Put a day off in between.") }
        for (letter, on) in calls.sorted(by: { $0.key < $1.key }) {
            guard let first = on.first, let last = on.last, last - first + 1 - on.count > 1 else { continue }
            warn("wait.\(letter)", .mind, nil, "\(film.script.character(letter)) waits \(last - first + 1 - on.count) days between two scenes.", "Move a day, or pay for the hotel. Good actors have other work.")
        }
        return out.enumerated().sorted { ($0.element.weight.rawValue, $0.offset) < ($1.element.weight.rawValue, $1.offset) }.map(\.element)
    }

    /// What only shows once a scene stands in a real room.
    private static func check(_ place: Location, _ scene: Scene, _ work: SceneWork, _ n: Int, warn: (String, Warning.Weight, Phrase, Phrase) -> Void) {
        if !place.isOutside, place.height < 2.5, work.state.lights.contains(where: { $0.isOn && $0.position.y > place.height - 0.35 }) {
            warn("ceiling", .costs, "The ceiling in scene \(n) is \(Double(place.height), digits: 2) metres high, and a lamp hangs just under it.", "A head on a stand needs forty centimetres above it, and it gets hot. Use a small panel with a clamp, or bounce a lamp off the ceiling.")
        }
        if !place.isOutside, !place.opensUp {
            // A lens that somebody chose in a room without space for it.
            let tight = scene.setups.filter { $0.angle == .master && $0.lens < 22 }
            if let setup = tight.first { warn("tight", .costs, "In scene \(n) the wide only fits with a \(Int(setup.lens)) mm lens.", "Everything near the edge bends, and faces first. Look for a door you can shoot through, or tell the scene without a wide.") }
            if scene.setups.contains(where: { $0.move == .travel }), min(place.width, place.depth) < 3.2 { warn("rails", .costs, "There is a travelling shot in scene \(n), and the room is \(Double(min(place.width, place.depth)), digits: 1) metres wide.", "Rails take a metre and a half, and somebody has to push. Carry the camera, or put it on something with wheels that is already in the room.") }
        }
        if scene.light == .day {
            let hours = place.sunlit(), hour = work.script.hour
            if !place.isOutside, let range = hours.first(where: { $0.contains(hour) }) {
                warn("beam", .mind, "In scene \(n) the sun itself comes through the window, from \(clock(range.lowerBound)) to \(clock(range.upperBound)).", "It is the best lamp there is, and it leaves on its own. Shoot what it falls on first.")
            }
        }
        for mark in place.marks where work.script.marks.values.contains(mark.id) {
            if let piece = place.pieces.first(where: { place.covers($0, mark.position.x, mark.position.z) && Prop.named($0.prop)?.stands == .floor && $0.prop != "rug" }) {
                warn("stands.\(mark.id)", .costs, "In scene \(n) somebody stands inside the furniture: \(Prop.named(piece.prop)?.name ?? "").", "Move the mark or the furniture in the floor plan.")
            }
        }
    }

    private static func clock(_ hour: Double) -> String { let minutes = Int((hour * 60).rounded()); return numerals(String(format: "%d:%02d", minutes / 60, minutes % 60)) }

    /// Whether any cut of a scene jumps to the other side of the two people in it.
    static func crosses(_ work: SceneWork, people: (Double) -> People) -> Bool {
        zip(work.cuts, work.cuts.dropFirst()).contains { one, two in
            guard let a = work.shot(one.shot), let b = work.shot(two.shot) else { return false }
            let now = people(two.time)
            guard let p = now["a"], let q = now["b"] else { return false }
            func flat(_ v: SIMD3<Float>) -> SIMD2<Double> { SIMD2(Double(v.x), Double(v.z)) }
            func side(_ shot: Shot) -> Int { Coverage.side(ofLineFrom: flat(p.eyes), to: flat(q.eyes), camera: flat(shot.take.camera(at: two.time).position)) }
            return side(a) * side(b) < 0
        }
    }
}
