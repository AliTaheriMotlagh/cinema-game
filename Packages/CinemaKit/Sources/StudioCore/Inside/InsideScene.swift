import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// A scene of a film for somebody who walks into it and wants to know why it is the way it is. It keeps the scene as it was made
/// here, and turns a version of it into a camera, lamps, a sky and a print.
public struct InsideScene: Sendable {
    public let work: SceneWork
    public let story: Story
    /// The set with everything round it on which somebody can walk about.
    public let manifest: SetManifest
    /// The scene lit as our crew lit it, with its lamps inside the room.
    public let film: StageState
    let grade: Grade
    /// Everybody with a part when they have reached their last mark. Lamps are set for that moment.
    let home: People
    /// The one picture that shows the most of everybody, for whoever wants no cuts.
    let wide: CameraState
    /// From where the audience would look at the set.
    private var front: SIMD3<Float> { wide.position }
    /// Whom the film looks at the longest.
    private let main: String
    let props: Props
    /// The same scene, played smaller and bigger. Every word comes at the same moment, so one can go from one to the other in the middle of a sentence.
    private let plays: [String: Performance]
    /// Where those stand who belong to the picture and have no words.
    private let bystanders: [SIMD3<Float>]

    /// `film` is the scene with its shots and cuts, rehearsed and lit. `state` has its lamps where they fit into the hall, and `moments` is where everybody
    /// is all through the play.
    public init(_ film: SceneWork, story: Story, state: StageState, manifest: SetManifest, home: People, moments: [People] = [], grade: Grade? = nil) {
        (work, self.story, self.manifest, self.home) = (film, story, manifest, home)
        plays = Self.levels.compactMapValues { level in film.performance.map { Self.played($0, level) } }
        var state = state
        state.set = manifest.id
        self.film = state
        self.grade = grade ?? Grade(look: story.look, lookStrength: story.source == nil ? 0.85 : 1)
        props = Props(manifest, without: state.struck.union(FloorPlan.struck(manifest)))
        bystanders = film.state.actors.filter(\.isExtra).map(\.position)
        let end = film.performance?.duration ?? 0
        func seconds(_ part: String) -> Double {
            film.cuts.enumerated().reduce(0) { $0 + (film.shot($1.element.shot)?.angle?.favours == part ? ($1.offset + 1 < film.cuts.count ? film.cuts[$1.offset + 1].time : end) - $1.element.time : 0) }
        }
        main = home.keys.sorted().max { seconds($0) < seconds($1) } ?? "a"
        // The film’s own cameras and the crew’s master, and whichever of them loses nobody.
        let views = film.shots.filter { $0.angle == .master || $0.id.hasPrefix(Original.mark) }.map { $0.take.camera(at: 0) }, seen = moments.isEmpty ? [home] : moments
        wide = views.max { a, b in seen.reduce(0) { $0 + Self.worth(a, $1, manifest) } < seen.reduce(0) { $0 + Self.worth(b, $1, manifest) } } ?? state.camera
    }

    /// From a scene that is lit and rehearsed: the crew shoots every angle of it, and the cuts are those of the film. Its lamps stand in the hall already.
    public init(film work: SceneWork, story: Story, manifest: SetManifest, call: CrewCall) {
        var film = work
        call.cover(&film)
        if film.cuts.isEmpty { film.cuts = call.cut(film) }
        let play = film.performance ?? call.rehearse(film)
        film.performance = play
        let moments = (0 ..< 9).map { call.people(film.state, play, at: play.duration * (Double($0) + 0.5) / 9) }
        self.init(film, story: story, state: film.state, manifest: manifest, home: call.people(film.state, play, at: call.lightingMoment(play)), moments: moments)
    }

    /// How much a picture shows of everybody: 1 when all the faces are there, large enough and turned to us.
    private static func worth(_ camera: CameraState, _ people: People, _ manifest: SetManifest) -> Float {
        let lens = CameraGeometry(camera)
        let each = people.map { id, one -> Float in
            guard let eyes = lens.project(one.eyes)?.frame, let top = lens.project(one.headTop)?.frame, let chin = lens.project(one.chin)?.frame,
                  (0.05 ... 0.95).contains(eyes.x), (0.04 ... 0.9).contains(eyes.y), !AutoCrew.isBlocked(from: camera.position, to: one.eyes, manifest) else { return 0 }
            let turned = simd_dot(one.facing, simd_normalize(camera.position - one.eyes)), size = Float(chin.y - top.y)
            // Somebody at the very edge is half gone.
            let edge = Float(min(1, min(eyes.x, 1 - eyes.x) / 0.16))
            return edge * min(1, max(0, size) / 0.11) * (0.35 + 0.65 * max(0, min(1, turned + 0.45))) * (people.contains { $0.key != id && isNear($0.value.eyes, to: camera.position, one.eyes) } ? 0.15 : 1)
        }
        return (each.min() ?? 0) * 0.7 + each.reduce(0, +) / Float(max(1, each.count)) * 0.3
    }

    /// How big they play it, next to how it is in the film.
    static let levels: [String: Double] = ["smaller": 0.4, "bigger": 1.6]

    /// The same feelings, smaller or bigger, at the same moments.
    private static func played(_ play: Performance, _ level: Double) -> Performance {
        var out = play
        for part in out.tracks.keys { for i in out.tracks[part]!.moods.indices { out.tracks[part]!.moods[i].strength *= Float(level) } }
        return out
    }

    /// What the actors do in this version.
    public func play(_ version: Version) -> Performance? { plays[version[.acting]] ?? work.performance }

    /// The people with a part, by the order of the page.
    public var parts: [String] { home.keys.sorted() }

    /// Who speaks at a moment, or has spoken last.
    public func speaker(at time: Double) -> String {
        let lines = work.performance?.lines ?? [], one = (lines.last { $0.line.time - 0.25 <= time } ?? lines.first)?.actor ?? main
        return parts.contains(one) ? one : main
    }

    /// Whom the picture is about at a moment: the one somebody has chosen, or else whomever the cuts go to.
    public func subject(_ version: Version, at time: Double) -> String {
        if let about = version.about, home[about] != nil { return about }
        let speaker = speaker(at: time)
        switch version[.cuts] {
        case "never": return main
        case "speaker": return speaker
        case "listener": return parts.first { $0 != speaker } ?? speaker
        case "fast": return Self.round[Self.beat(at: time)].favours.flatMap { home[$0] == nil ? nil : $0 } ?? speaker
        default: return work.cut(at: time).flatMap { work.shot($0.shot)?.angle?.favours }.flatMap { home[$0] == nil ? nil : $0 } ?? speaker
        }
    }

    /// Where the cuts go when somebody cuts all the time.
    private static let round: [AutoCrew.Angle] = [.closeA, .closeB, .master, .overA, .closeB, .insert, .overB, .closeA, .master, .closeB]
    private static func beat(at time: Double) -> Int { Int(max(0, time) / 0.9) % round.count }
    static func angle(at time: Double) -> AutoCrew.Angle { round[beat(at: time)] }
    /// The sun shines on the scene itself, so no lamp has a chance.
    public var isSunny: Bool { manifest.isExterior && (6 ... 17.9).contains(work.script.hour) }

    // MARK: Where the film stood

    /// A place where the camera of the film stood, and what one learns there.
    public struct Place: Hashable, Identifiable, Sendable {
        /// The number of the view.
        public let id: Int
        public let name: String
        public let eye: SIMD3<Float>
        /// Every time that the film goes there for a reason.
        public let visits: [Visit]
    }

    public struct Visit: Hashable, Sendable {
        /// Seconds of the play from which and until which one sees this picture.
        public let from: Double
        public let to: Double
        public let why: String
    }

    /// Every place of the film camera from which there is something to learn, in the order in which the film gets there.
    public var places: [Place] {
        guard let original = work.script.original, let play = work.performance else { return [] }
        var visits: [Int: [Visit]] = [:], order: [Int] = []
        for cut in original.cuts {
            guard let why = cut.why, let stage = original.time(of: cut.at, in: play), let i = work.cuts.lastIndex(where: { $0.shot == "\(Original.mark)\(cut.view)" && abs($0.time - stage) < 0.5 }) else { continue }
            let from = work.cuts[i].time, end = i + 1 < work.cuts.count ? work.cuts[i + 1].time : work.range.upperBound
            if visits[cut.view] == nil { order.append(cut.view) }
            // Nobody stands there for a minute.
            visits[cut.view, default: []].append(Visit(from: from, to: min(end, from + 14), why: why))
        }
        return order.map { Place(id: $0, name: original.views[$0].name, eye: original.views[$0].eye, visits: visits[$0] ?? []) }
    }

    // MARK: What there is to choose from

    /// The ways at a station. The first one leaves it as it is in the film.
    public func variations(_ station: Variation.Station) -> [Variation] {
        let others: [Variation] = switch station {
        case .light: Variation.light
        case .camera: Variation.camera.filter { parts.count > 1 || !["shoulder", "eyes"].contains($0.way) }
        case .lens: Variation.lens
        case .move: Variation.move
        case .hour: Variation.hour.filter(isNews)
        case .print: story.prints.dropFirst().map { Variation(.print, $0.id, $0.name, $0.why) }
        case .acting: Variation.acting
        case .cuts: Variation.cuts.filter { parts.count > 1 || $0.way != "listener" }
        }
        return [asItIs(station)] + others
    }

    public func variation(_ station: Variation.Station, _ way: String) -> Variation? { variations(station).first { $0.way == way } }

    /// An hour or a kind of weather that the film has already is no other way to do it.
    private func isNews(_ one: Variation) -> Bool {
        let hour = work.script.hour, air = work.state.atmosphere
        return switch one.way {
        case "fog": manifest.isExterior && air.haze < 0.6
        case "smoke": !manifest.isExterior && air.haze < 0.6
        case "rain": manifest.isExterior && air.wetness < 0.75
        // In a cellar it is always the same time of day.
        case "night": (6 ... 18.4).contains(hour) && (manifest.isExterior || window != nil)
        case "dusk": manifest.isExterior && (6 ... 17.9).contains(hour)
        default: Self.sky[one.way].map { abs(self.hour(altitude: $0.altitude, isMorning: $0.isMorning) - hour) > 1.6 && (manifest.isExterior || window != nil) } ?? false
        }
    }

    private func asItIs(_ station: Variation.Station) -> Variation {
        switch station {
        case .light: Variation(.light, Version.film, "As our crew lit it", Self.reasons[isSunny ? .day : work.script.mood, isSunny])
        case .camera: Variation(.camera, Version.film, "As in the film", "Here stood the camera of the film. Walk over to it, look through it, and ask yourself what you would lose from anywhere else.")
        case .lens: Variation(.lens, Version.film, "The lens of the film", "Most of the time a film takes a lens that nobody notices. The room looks as large as it is, and the people look as they do from across a table.")
        case .move: Variation(.move, Version.film, "It stands still", "The camera stays on its legs and lets the actors do the moving. That says something too: stay here, and look.")
        case .hour: Variation(.hour, Version.film, "The hour of the film", "The script says when it is. Somebody has thought about that: light tells the time before anybody says a word.")
        case .print: story.prints.first.map { Variation(.print, Version.film, $0.name, $0.why) } ?? Variation(.print, Version.film, "The look of the film", "The colours that the film was given in the end.")
        case .acting: Variation(.acting, Version.film, "As our actors play it", "They do something to each other with every line. What you see in their faces is only what is left of it.")
        case .cuts: Variation(.cuts, Version.film, "The cuts of the film", "Watch when the camera jumps to another place. Each time somebody has decided that you have seen enough there.")
        }
    }

    // MARK: From a version to a picture

    /// The sky for a time of day: how high the sun is, on which side of noon, how many clouds there are, and how a crew would light a room then.
    private static let sky: [String: (altitude: Double, isMorning: Bool, cloud: Double, mood: AutoCrew.Mood)] = [
        "morning": (13, true, 0.15, .day), "noon": (90, true, 0.05, .day), "evening": (7, false, 0.2, .warm), "dusk": (-3, false, 0.45, .night), "night": (-60, false, 0.3, .night),
    ]

    /// Where no walls stand round the people, there is a lot of sky in the picture, and it gives more light.
    private var isOpen: Bool { manifest.isExterior && ["desert", "roof"].contains(work.script.set.setFamily) }

    /// When the sun has that height over this set, by the clock of the sun.
    private func hour(altitude: Double, isMorning: Bool) -> Double {
        let sun = manifest.sun ?? SunModel(), altitude = manifest.isExterior && altitude < 0 ? altitude < -10 ? (isOpen ? -9 : -5.4) : isOpen ? altitude - 2.4 : altitude : altitude
        if altitude >= 90 { return 12.3 }
        if altitude <= -60 { return 22.5 }
        let hours = isMorning ? Array(stride(from: 4.0, through: 12, by: 0.05)) : stride(from: 12.0, through: 21.5, by: 0.05).reversed()
        return hours.first { sun.position(hour: $0).altitude >= altitude } ?? (isMorning ? 7.3 : 17.5)
    }

    /// A version as it can be shot. Whoever wants to see what one lamp does has to wait until the sun has gone.
    public func settled(_ version: Version) -> Version {
        guard version[.light] != Version.film, isSunny, !["dusk", "night"].contains(version[.hour]) else { return version }
        var out = version
        out[.hour] = "dusk"
        return out
    }

    /// What the camera and the lab need for this version at a moment of the play. `people` is where everybody is right now, and
    /// `marks` where they were when their lamps were set, so that no lamp runs after somebody who only leans over.
    public func setup(_ version: Version, at time: Double, people: People, marks: People? = nil, exposure: ExposureSettings? = nil) -> Setup {
        let version = settled(version)
        var state = film
        air(version[.hour], &state)
        if let exposure { state.camera.exposure = exposure }
        if version[.light] != Version.film { light(version, on: marks ?? people, &state) }
        state.camera = moved(camera(version, at: time, people: people, stock: state.camera), version, at: time, people: people, marks: marks)
        var look = grade
        if version[.print] != Version.film { (look.look, look.lookStrength) = (version[.print], 1) }
        return Setup(state: state, grade: look)
    }

    /// How bright the faces are to be when somebody has changed the light of the place itself, in stops from middle grey. Nil where the lamps are set
    /// for the picture anyway, or where nobody has touched them.
    public func wish(_ version: Version) -> Double? {
        guard version[.light] == Version.film else { return nil }
        return switch version[.hour] {
        case "night": -1.1
        // With the sun behind somebody the ground is already white when their face is still dark.
        case "morning" where isOpen: -1.8
        case "morning", "evening": manifest.isExterior ? -0.9 : 0
        case "dusk": -0.6
        case "noon": -0.2
        // Clouds have come before the sun, and somebody opens the iris.
        case "fog", "rain": isSunny ? -0.2 : nil
        default: nil
        }
    }

    /// When the picture jumps, in seconds of the play.
    func jumps(_ version: Version) -> [Double] {
        var last = picture(version, at: work.range.lowerBound)
        return stride(from: work.range.lowerBound, through: work.range.upperBound, by: 0.1).filter { time in
            let now = picture(version, at: time)
            defer { last = now }
            return now != last
        }
    }

    /// Something on the set stands between two places.
    func isCovered(_ from: SIMD3<Float>, _ to: SIMD3<Float>) -> Bool { props.block(from, to) }

    /// Who is not in the picture, because we look out of their eyes.
    public func hidden(_ version: Version, at time: Double) -> Set<String> {
        guard version[.camera] == "eyes", parts.count > 1 else { return [] }
        let subject = subject(version, at: time)
        return Set(parts.filter { $0 != subject })
    }

    /// Walls that are rolled away for this camera. From inside the room the fourth one belongs into the picture.
    public func struck(for camera: CameraState) -> Set<String> {
        guard let hall = manifest.hall else { return [] }
        return camera.position.z < hall.roomHigh.z && camera.forward.z > -0.35 ? [] : FloorPlan.struck(manifest)
    }

    // MARK: Hour and air

    private func air(_ way: String, _ state: inout StageState) {
        switch way {
        case "fog": (state.atmosphere.haze, state.atmosphere.cloud) = (0.95, max(state.atmosphere.cloud, 0.75))
        case "smoke": state.atmosphere.haze = 0.8
        case "rain": (state.atmosphere.wetness, state.atmosphere.cloud) = (1, max(state.atmosphere.cloud, 0.7))
        default:
            guard let sky = Self.sky[way] else { return }
            relight(&state, way, hour: hour(altitude: sky.altitude, isMorning: sky.isMorning), cloud: sky.cloud, mood: sky.mood)
        }
    }

    /// The same scene at another hour, as our crew would light it then.
    private func relight(_ state: inout StageState, _ way: String, hour: Double, cloud: Double, mood: AutoCrew.Mood) {
        var page = work.script
        (page.hour, page.mood) = (hour, mood)
        let stock = AutoCrew.stock(for: page, manifest: manifest), isDay = ["morning", "noon", "evening"].contains(way), wasDay = (6 ... 17.9).contains(state.atmosphere.hour)
        (state.atmosphere.hour, state.atmosphere.cloud) = (hour, cloud)
        if manifest.isExterior {
            state.lights = []
            if isDay {
                // Set for a face in the shade: about half of what the sky gives.
                let shade = SunModel.skyIlluminance(altitude: (manifest.sun ?? SunModel()).position(hour: hour).altitude) * 0.5
                state.camera.exposure = AutoCrew.expose(stock.exposure, faceStops: log2(shade / Gaffer.lux(stops: 0, camera: CameraState(exposure: stock.exposure))), target: -0.7)
                state.camera.whiteBalance = way == "evening" ? 4900 : way == "morning" ? 5300 : 5600
            } else {
                // The sky is blue and the lamps are yellow, and the film stock is somewhere between them.
                (state.camera.exposure, state.camera.whiteBalance) = (ExposureSettings(tStop: 2.8, exposureIndex: 800, neutralDensity: 0), way == "dusk" ? 4300 : 3500)
                state.atmosphere.haze = max(state.atmosphere.haze, 0.3)
                AutoCrew.light(&state, people: home, manifest: manifest, mood: mood)
            }
        } else if isDay, wasDay {
            // The lamps of the crew step back, and the sun of the studio comes in: a strong lamp on a stand behind the window.
            let share = way == "noon" ? 0.4 : way == "morning" ? 0.5 : 0.35
            // By day nobody has their lamps on.
            for lamp in manifest.practicals where !lamp.isWindow { state.practicals[lamp.id, default: PracticalSetting()].dimmer *= 0.3 }
            for i in state.lights.indices { state.lights[i].dimmer *= state.lights[i].id == "auto.fill" ? min(1, share * 2) : share * (state.lights[i].id.hasPrefix("auto.back") ? 0.5 : 1) }
        } else {
            state.camera.exposure = stock.exposure
            // By night the lamps are white, and whatever comes in through the window is blue.
            state.camera.whiteBalance = isDay ? 5400 : 3400
            AutoCrew.light(&state, people: home, manifest: manifest, mood: mood, isDaylit: isDay)
            state.lights = state.lights.map(inside)
        }
        if let sun = sun(way, camera: state.camera) { state.lights.append(sun) }
    }

    /// The largest window of a room.
    private var window: Practical? { manifest.isExterior ? nil : manifest.practicals.filter(\.isWindow).max { $0.width * $0.height < $1.width * $1.height } }

    /// The middle between the faces.
    private var middle: SIMD3<Float> {
        let faces = home.values.map(\.eyes)
        return faces.isEmpty ? film.camera.position + film.camera.forward * 2 : faces.reduce(.zero, +) / Float(faces.count)
    }

    /// The lamp that plays the sun, or the moon.
    static let sun = "inside.sun"

    /// A studio has no sun, and between high walls the low one never gets down to anybody. So a crew brings its own: a lamp as big as a barrel, behind the
    /// window or up on a lift, high or low as the hour wants it. By night it is the moon.
    private func sun(_ way: String, camera: CameraState) -> FilmLight? {
        let middle = middle, isDay = ["morning", "noon", "evening"].contains(way)
        var place: SIMD3<Float>, target = middle
        if let window {
            let up: Float = (isDay ? way == "noon" ? 48 : 15 : 34) * .pi / 180, out = -window.direction
            // On the line from the faces through the window, as far as the frame lets it shine in.
            var to = SIMD3(window.position.x - middle.x, 0, window.position.z - middle.z)
            to = simd_length(to) > 0.05 ? simd_normalize(to) : out
            let across = simd_cross(SIMD3(0, 1, 0), out), off = min(0.85, max(-0.85, atan2(simd_dot(to, across), simd_dot(to, out))))
            to = out * cos(off) + across * sin(off)
            let far: Float = 3.3
            (place, target) = (window.position + to * far * cos(up) + SIMD3(0, far * sin(up), 0), window.position)
        } else {
            // The sun itself does it at noon, and wherever nothing stands in its way.
            guard manifest.isExterior, !isDay || way != "noon" && work.script.set.setFamily != "desert" else { return nil }
            let up: Float = (isDay ? 21 : 40) * .pi / 180
            var round: Float
            if isDay {
                let sun = (manifest.sun ?? SunModel()).position(hour: hour(altitude: Self.sky[way]?.altitude ?? 10, isMorning: way == "morning")), azimuth = Float((sun.azimuth - (manifest.facing ?? 0)) * .pi / 180)
                round = atan2(sin(azimuth), -cos(azimuth))
            } else {
                // Behind the people and a little to the side: everybody gets an edge, and the ground shines.
                round = atan2(middle.x - front.x, middle.z - front.z) + 0.6
            }
            // A sun that somebody has in the back all the time helps nobody.
            place = middle
            var best = -Float.infinity
            let low: SIMD3<Float> = manifest.low + 0.2, top: SIMD3<Float> = simd_max(manifest.high, manifest.low + 4.4) - 0.2
            for turn: Float in [0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2] {
                let around: Float = round + turn, to = SIMD3<Float>(sin(around) * cos(up), sin(up), cos(around) * cos(up))
                var reach: Float = 7.5, there: SIMD3<Float> = middle + to * reach
                while reach > 2.4, simd_distance(simd_clamp(there, low, top), there) > 0.05 {
                    reach -= 0.3
                    there = middle + to * reach
                }
                // It is there to be seen on somebody, so no wall may stand before it.
                let lit: Int = home.values.count(where: { !props.block(there, $0.eyes) })
                let worth: Float = min(reach, 5) * 0.4 + Float(lit) * 1.5 - abs(turn) * 0.7
                if worth > best { (best, place) = (worth, there) }
            }
            if place == middle { return nil }
        }
        var lamp = FilmLight(id: Self.sun, name: isDay ? "Sun" : "Moon", fixture: "daylight4k", position: place, target: target, kelvin: 5600, beam: window == nil ? (isDay ? 34 : 58) : 36)
        lamp.kelvin = way == "noon" ? 5600 : way == "morning" ? 4700 : way == "evening" ? 3100 : 7500
        let stops = way == "noon" ? 2.0 : way == "morning" ? 1.6 : way == "evening" ? 2.1 : way == "dusk" ? -1.6 : window == nil ? -0.4 : 0.6
        // Outside it has to be as strong as the sky, so four of them hang there side by side.
        lamp.dimmer = min(window == nil ? 4 : 1, max(0.002, Gaffer.lux(stops: stops, camera: camera) / max(lamp.illuminance(at: Double(simd_distance(place, middle))), 1e-3)))
        return lamp
    }

    /// A lamp that fits under the ceiling and between the walls.
    private func inside(_ lamp: FilmLight) -> FilmLight {
        guard let hall = manifest.hall else { return lamp }
        var out = lamp
        out.position = simd_clamp(lamp.position, hall.roomLow + 0.12, hall.roomHigh - 0.12)
        return SetDay.hung(out, hall, on: home.values.map(\.eyes))
    }

    // MARK: Light

    /// What the names of the lamps begin with that somebody moves about. After it comes the part that each of them is for.
    public static let key = "inside.key."

    /// From where the camera looks at somebody most of the time. A lamp is set for one place of the camera, and does not run after every cut.
    private func viewpoint(of part: String, _ version: Version, _ people: People) -> SIMD3<Float> {
        if let face = people[part], let stand = Self.stands[version[.camera]] { return self.place(stand, on: face, past: people.first { $0.key != part }?.value, base: film.camera).position }
        switch version[.cuts] {
        case "never": return wide.position
        case "speaker", "listener", "fast": return people[part].map { place(Self.close, on: $0, past: people.first { $0.key != part }?.value, base: film.camera).position } ?? wide.position
        default: return (work.cuts.compactMap { work.shot($0.shot) }.first { $0.angle?.favours == part } ?? work.cuts.first.flatMap { work.shot($0.shot) })?.take.camera(at: 0).position ?? wide.position
        }
    }

    /// One lamp for each face does it all, and the others make room for it.
    private func light(_ version: Version, on marks: People, _ state: inout StageState) {
        let way = version[.light], isKind = way == "front"
        draw(curtains: isKind ? 0.5 : 0.08, &state)
        state.lights = state.lights.compactMap { lamp in
            // Whoever lurks in the background keeps their own, and a little of the soft one stays, or the walls would be gone.
            let share: Double = lamp.id.hasPrefix("auto.key.") || lamp.id.hasPrefix("auto.back.") || lamp.id.hasPrefix("auto.wait.") || lamp.id == Self.sun && !manifest.isExterior ? 0 : lamp.id == "auto.fill" ? (isKind ? 1 : 0.12) : 0.5
            guard share > 0 else { return nil }
            var weak = lamp
            weak.dimmer *= share
            return weak
        }
        if way == Variation.hand { return state.lights += [held(version.lamp, marks, state.camera)].compactMap(\.self) }
        for (id, face) in marks.sorted(by: { $0.key < $1.key }).prefix(2) {
            state.lights.append(lamp(way, for: id, on: face, past: marks.filter { $0.key != id }.map(\.value), seenFrom: viewpoint(of: id, version, marks), camera: state.camera))
        }
    }

    /// The lamp in the hand of the player. It points at whoever is nearer, and it is never turned up or down: whoever wants more light has to go closer.
    public static let held = "hand.inside"

    private func held(_ place: SIMD3<Float>?, _ marks: People, _ camera: CameraState) -> FilmLight? {
        guard let first = marks.min(by: { $0.key < $1.key })?.value else { return nil }
        // Until somebody has gone somewhere, it stands beside the nose of the first one.
        let nose = atan2(first.facing.x, first.facing.z) + 0.8, at = place ?? first.eyes + SIMD3(sin(nose) * 1.5, 0.1, cos(nose) * 1.5)
        let face = marks.values.min { simd_distance($0.eyes, at) < simd_distance($1.eyes, at) } ?? first, isWarm = camera.whiteBalance < 4600
        var lamp = FilmLight(id: Self.held, name: "The lamp", fixture: isWarm ? "fresnel650" : "daylight1200", position: at, target: face.eyes, kelvin: isWarm ? 3200 : 5600, beam: 50)
        lamp.dimmer = min(1, max(0.002, Gaffer.lux(stops: 0.4, camera: camera) / max(lamp.illuminance(at: 1.5), 1e-3)))
        // It may leave the room, as its owner may. Then the walls are in its way, as they would be.
        if let hall = manifest.hall { lamp.position = simd_clamp(lamp.position, hall.low + 0.12, hall.high - 0.12) }
        lamp.aim(at: face.eyes)
        return lamp
    }

    /// Cloth before the windows, and the lamps of the room turned down: otherwise nobody sees what one lamp does.
    private func draw(curtains share: Double, _ state: inout StageState) {
        for lamp in manifest.practicals {
            var setting = state.practicals[lamp.id] ?? PracticalSetting()
            setting.dimmer *= lamp.isWindow ? share : 0.3
            state.practicals[lamp.id] = setting
        }
        if !manifest.isExterior { state.atmosphere.cloud = 1 }
    }

    /// Where the lamp for a face stands, for each way.
    private func lamp(_ way: String, for part: String, on face: Landmarks, past others: [Landmarks], seenFrom eye: SIMD3<Float>, camera: CameraState) -> FilmLight {
        // Which way round the face the camera stands, in degrees from the nose.
        let nose = atan2(Double(face.facing.x), Double(face.facing.z)), there = atan2(Double(eye.x - face.eyes.x), Double(eye.z - face.eyes.z))
        let to = (there - nose).remainder(dividingBy: 2 * .pi) * 180 / .pi, hand: Double = to >= 0 ? 1 : -1, isWarm = camera.whiteBalance < 4600
        let hard = isWarm ? "fresnel650" : "daylight1200", isSeated = face.eyes.y - face.feet.y < 1.38

        /// The lamp there, and how far that is from where it was wanted.
        func make(_ fixture: String, _ azimuth: Double, _ elevation: Double, _ distance: Double, _ stops: Double, beam: Double? = nil) -> (lamp: FilmLight, cost: Float) {
            var lamp = Gaffer.lamp(Self.key + part, "Key \(part.uppercased())", fixture, on: face, azimuth: azimuth, elevation: elevation, distance: distance, stops: stops, camera: camera, kelvin: isWarm ? 3200 : 5600, beam: beam)
            let wanted = lamp.position
            lamp = inside(lamp)
            if manifest.hall == nil { lamp.position = simd_clamp(lamp.position, manifest.low, manifest.high) }
            lamp.position.y = max(0.22, lamp.position.y)
            lamp.aim(at: face.eyes)
            let gap = simd_distance(wanted, lamp.position)
            // A wall has pushed it nearer or further away, and the face is to be as bright as before.
            if gap > 0.05 {
                lamp.dimmer = 1
                lamp.dimmer = min(1, max(0.002, Gaffer.lux(stops: stops, camera: camera) / max(lamp.illuminance(at: Double(simd_distance(lamp.facePosition, face.eyes))), 1e-3)))
            }
            var cost = gap * 1.6
            if props.block(lamp.position, face.eyes) { cost += 3 }
            // A wall can push a lamp from the front so far to the side that it is none any more.
            if way == "front", simd_dot(simd_normalize(SIMD2(lamp.position.x - face.eyes.x, lamp.position.z - face.eyes.z)), simd_normalize(SIMD2(face.facing.x, face.facing.z))) < 0.15 { cost += 2 }
            for other in others {
                if Self.isNear(other.eyes, to: lamp.position, face.eyes) || Self.isNear(other.chest, to: lamp.position, face.eyes) { cost += 2 }
                // What is an edge for one of them must not be the sun in the eyes of the other.
                if way != "front", beam != nil, simd_dot(simd_normalize(other.eyes - lamp.position), lamp.direction) > Float(cos(lamp.beam * 0.42 * .pi / 180)) { cost += way == "behind" ? 1.2 : 0.35 }
            }
            return (lamp, cost)
        }
        /// The best of several places. The first ones are liked more.
        func best(_ tries: [(azimuth: Double, elevation: Double)], _ make: (Double, Double) -> (lamp: FilmLight, cost: Float)) -> FilmLight {
            let all = tries.enumerated().map { i, place -> (lamp: FilmLight, cost: Float) in
                let one = make(place.azimuth, place.elevation)
                return (one.lamp, one.cost + Float(i) * 0.06)
            }
            return all.min { $0.cost < $1.cost }!.lamp
        }
        let round: [Double] = [0, 12, -12, 24, -24, 36, -36]
        switch way {
        // Half of what the camera sees. The half with the nose, if there is a choice.
        case "side": return best([hand, -hand].flatMap { side in round.map { (to - 90 * side + $0, 10) } }) { make(hard, $0, $1, 1.8, 0.3, beam: 42) }
        // On a table, when somebody sits at one, and else nearly on the floor.
        case "below": return best((isSeated ? [-26.0, -21, -32] : [-50.0, -42, -34]).flatMap { up in [0.0, 22, -22, 40, -40].map { (min(35, max(-35, to * 0.6)) + $0, up) } }) { make(hard, $0, $1, isSeated ? 0.95 : 1.15, 0.3, beam: 48) }
        // A wall behind somebody leaves no room for a stand, so the lamp hangs over the edge of it.
        case "behind": return best([34.0, 48, 60, 70].flatMap { up in [24.0, -24, 44, -44].map { (to + 180 - $0 * hand, up) } }) { make(hard, $0, $1, 1.9, 1.5, beam: 32) }
        case "above": return best([(to * 0.5, 64), (to * 0.5 + 15, 64), (to * 0.5 - 15, 64), (to * 0.5, 56)]) { make(hard, $0, $1, 1.35, 0.7, beam: 48) }
        // Where a wall is near, it comes nearer as well, and hangs a little higher.
        default: return best([8.0, 15].flatMap { up in round.map { (min(50, max(-50, to)) + $0, up) } }) { make("softbox", $0, $1, $1 > 10 ? 1.15 : 1.9, 0.3) }
        }
    }

    // MARK: Camera

    /// How somebody stands a camera: how many heads fit into the picture, how far over the eyes it is, the lens, and the tilt.
    private struct Stand {
        var heads: Double
        var raise: Float = 0
        var lens: Double
        var eyes = SIMD2(0.5, 0.38)
        var roll: Float = 0
        /// From where one sees the set, and not only somebody in it.
        var isOfThePlace = false
    }

    private static let stands: [String: Stand] = [
        "low": Stand(heads: 4.6, raise: -0.95, lens: 32, eyes: SIMD2(0.5, 0.36)), "high": Stand(heads: 5.4, raise: 1.25, lens: 32, eyes: SIMD2(0.5, 0.42)),
        "near": Stand(heads: 1.3, lens: 75, eyes: SIMD2(0.5, 0.42)), "far": Stand(heads: 13, raise: 0.1, lens: 24, eyes: SIMD2(0.5, 0.42), isOfThePlace: true),
        "tilted": Stand(heads: 4, raise: -0.25, lens: 32, roll: 0.24),
    ]
    /// The picture that everybody knows from television: head and shoulders.
    private static let close = Stand(heads: 2.2, lens: 60, eyes: SIMD2(0.5, 0.4))

    /// The number of the picture that one sees at a moment. When it changes, the camera jumps, and otherwise it stays with whom it looks at.
    public func picture(_ version: Version, at time: Double) -> Int {
        // From one’s own place one only jumps to somebody else.
        if version[.camera] != Version.film {
            guard version.about == nil else { return 0 }
            return switch version[.cuts] {
            case "never": 0
            case "fast": Self.beat(at: time) + Int(max(0, time) / 0.9) / Self.round.count * Self.round.count
            case "speaker", "listener": talk(at: time)
            default: work.cuts.filter { $0.time <= time }.reduce(into: (0, "")) { let one = subject(version, at: $1.time + 0.01); if one != $0.1 { $0 = ($0.0 + 1, one) } }.0
            }
        }
        return switch version[.cuts] {
        case "never": 0
        case "fast": Int(max(0, time) / 0.9)
        case "speaker", "listener": talk(at: time)
        default: work.cuts.filter { $0.time <= time }.count
        }
    }

    /// How often somebody else has begun to speak until now.
    private func talk(at time: Double) -> Int {
        (work.performance?.lines ?? []).filter { $0.line.time - 0.25 <= time }.reduce(into: (0, "")) { if $1.actor != $0.1 { $0 = ($0.0 + 1, $1.actor) } }.0
    }

    /// A camera sees a face: nothing stands between them, nobody either, and it is not the back of a head.
    private func sees(_ camera: CameraState, _ face: Landmarks, past other: Landmarks?) -> Bool {
        guard let at = CameraGeometry(camera).project(face.eyes)?.frame, (0.04 ... 0.96).contains(at.x), (0.02 ... 0.95).contains(at.y) else { return false }
        return !props.block(camera.position, face.eyes) && passes(camera.position, face.eyes) && simd_dot(face.facing, simd_normalize(camera.position - face.eyes)) > 0.1
            && !(other.map { Self.isNear($0.eyes, to: camera.position, face.eyes) || Self.isNear($0.chest, to: camera.position, face.eyes) } ?? false)
    }

    /// The camera at a moment, by whichever cuts somebody wants. `cut` is the moment that says which picture is on, when it is not the one that is looked at.
    private func shot(_ version: Version, _ way: String, about: String, at time: Double, cut: Double, people: People) -> CameraState? {
        func take(_ angle: AutoCrew.Angle) -> CameraState? { work.shot("auto.\(angle.rawValue)")?.take.camera(at: time) }
        func close(_ part: String) -> CameraState? {
            guard let face = people[part] else { return nil }
            let other = people.first { $0.key != part }?.value
            if let c = take(part == "b" ? .closeB : .closeA), sees(c, face, past: other) { return c }
            return place(Self.close, on: face, past: other, base: film.camera)
        }
        switch way {
        case "never": return wide
        case "speaker", "listener": return close(about)
        case "fast":
            let angle = Self.angle(at: cut)
            if let part = angle.favours { return angle == .closeA || angle == .closeB ? close(part) : take(angle).flatMap { c in people[part].flatMap { sees(c, $0, past: nil) ? c : nil } } ?? close(part) }
            return angle == .master ? wide : take(angle).flatMap { c in people.values.allSatisfy { sees(c, $0, past: nil) } ? c : nil } ?? wide
        default:
            let own = work.cut(at: cut).flatMap { work.shot($0.shot) }?.take.camera(at: time)
            // Whoever wants to stay with one of them gets the picture of the film that shows this one, and a new one only when there is none.
            guard let part = version.about, let face = people[part] else { return own }
            let other = people.first { $0.key != part }?.value
            if let own, sees(own, face, past: other) { return own }
            func size(_ camera: CameraState) -> Double { face.framed(by: camera)?.headHeight ?? 0 }
            let views = work.shots.filter { $0.id.hasPrefix(Original.mark) }.map { ($0.take.camera(at: time), $0.angle?.favours == part) }.filter { sees($0.0, face, past: other) }
            return views.max { (size($0.0) + ($0.1 ? 1 : 0)) < (size($1.0) + ($1.1 ? 1 : 0)) }?.0 ?? close(part)
        }
    }

    /// Where the camera of a version is at a moment, and what it looks at. With `cut` it stays with the picture that is on at that moment.
    func camera(_ version: Version, at time: Double, cut: Double? = nil, people: People, stock: CameraState) -> CameraState {
        let cut = cut ?? time, about = subject(version, at: cut), way = version[.camera], other = people.first { $0.key != about }?.value
        var c = shot(version, version[.cuts], about: about, at: time, cut: cut, people: people) ?? shot(version, Version.film, about: about, at: time, cut: cut, people: people) ?? stock
        (c.exposure, c.whiteBalance) = (stock.exposure, stock.whiteBalance)
        guard let face = people[about] else { return c }
        if way == "shoulder", other != nil {
            let base = c, angle: AutoCrew.Angle = about == "b" ? .overB : .overA
            c = AutoCrew.camera(angle, base: base, people: people, manifest: manifest)
            // With a wall right behind that shoulder there would be nothing else in the picture.
            if let other, simd_distance(c.position, other.eyes) < 0.62 { c = AutoCrew.camera(angle, base: base, people: people, manifest: manifest, lens: 32) }
            c.roll = 0
        } else if way == "eyes", let other {
            let gap = face.eyes - other.eyes, near = simd_length(gap), to = gap / max(near, 0.01), aside = simd_normalize(simd_cross(SIMD3(0, 1, 0), to))
            c.focalLength = 32
            // Two people on one sofa are nearer to each other than any lens likes to be, and a door may stand between them.
            let steps: [SIMD2<Float>] = [[0, 0], [0, 0.2], [0, -0.2], [0.3, 0], [0.3, 0.3], [0.3, -0.3], [0.6, 0], [0.6, 0.35], [0.6, -0.35], [0.3, 0.55], [0.3, -0.55], [0.9, 0]]
            let places: [SIMD3<Float>] = steps.map { step in
                let on: SIMD3<Float> = to * min(0.08 + step.x, near - 0.7), beside: SIMD3<Float> = aside * step.y
                return other.eyes + on + beside
            }
            // A door is out of the way only when it hides neither side of the face.
            func isFree(_ place: SIMD3<Float>) -> Bool { [Float(0), 0.16, -0.16].allSatisfy { !props.block(place, face.eyes + aside * $0) } }
            c.position = places.first(where: isFree) ?? places.first { !props.block($0, face.eyes) } ?? places[0]
            Operator.compose(&c, on: face.eyes, at: SIMD2(0.5, 0.42))
            c.focusDistance = Operator.focusDistance(c, to: face.eyes)
        } else if let stand = Self.stands[way] {
            c = place(stand, on: face, past: other, base: c)
        }
        return switch version[.lens] {
        case "wide": changed(c, to: 20, on: face, past: other)
        case "long": changed(c, to: 110, on: face, past: other)
        default: c
        }
    }

    /// Another lens on the same camera. It moves until the face is as large as before and in the same place, so that all one sees is what the lens does to the rest.
    private func changed(_ camera: CameraState, to lens: Double, on face: Landmarks, past other: Landmarks?) -> CameraState {
        var c = camera
        let eyes = CameraGeometry(camera).project(face.eyes)?.frame ?? SIMD2(0.5, 0.4), back = camera.position - face.eyes, far = Double(simd_length(back))
        let wish = max(0.42, far * lens / camera.focalLength), to = back / Float(max(far, 0.01))
        var best = camera.position, least = Float.infinity
        for turn in [Float(0), 0.15, -0.15, 0.3, -0.3, 0.5, -0.5] {
            for share in [Float(1), 0.86, 0.72, 0.6, 0.5, 0.42] {
                let way = simd_quatf(angle: turn, axis: SIMD3(0, 1, 0)).act(to), want = face.eyes + way * Float(wish) * share, place = fitted(want)
                var cost = abs(turn) * 1.2 + (1 - share) * 1.5 + simd_distance(want, place) * 2 + crowded(place, face.eyes)
                if props.block(place, face.eyes) || !passes(place, face.eyes) { cost += 4 }
                cost += hides(other, from: place, face.eyes)
                if cost < least { (best, least) = (place, cost) }
                if lens < camera.focalLength { break }
            }
        }
        c.position = best
        c.focalLength = min(150, max(14, camera.focalLength * Double(simd_distance(best, face.eyes)) / max(far, 0.01)))
        let roll = camera.roll
        Operator.compose(&c, on: face.eyes, at: eyes)
        c.roll = roll
        c.focusDistance = Operator.focusDistance(c, to: face.eyes)
        return c
    }

    /// Stands the camera where the head has its size, and looks for another place when a wall, a table or somebody else is in the way.
    private func place(_ stand: Stand, on face: Landmarks, past other: Landmarks?, base: CameraState) -> CameraState {
        var c = base
        (c.focalLength, c.roll) = (stand.lens, 0)
        let size = Double(simd_distance(face.headTop, face.chin)), far = size * stand.heads / (2 * tan(c.verticalFieldOfView / 2))
        let toward = atan2(Double(front.x - face.eyes.x), Double(front.z - face.eyes.z)), nose = atan2(Double(face.facing.x), Double(face.facing.z))
        let off = (toward - nose).remainder(dividingBy: 2 * .pi), hand: Double = off >= 0 ? 1 : -1
        // A little off the nose, because nobody likes to be stared at, and on the side from which the set was built to be seen. Whoever wants to see the
        // place stands where the audience would, and only never behind a back.
        let start = stand.isOfThePlace ? nose + min(1.2, max(-1.2, off)) : nose
        let turns: [Double] = stand.isOfThePlace ? [0, 12, -12, 24, -24, 38, -38, 54, -54] : [32, 20, 45, 8, 58, -12, -30, 72, -45, -60, 88, -78].map { $0 * hand }
        var best = c.position, least = Float.infinity
        for (i, turn) in turns.enumerated() {
            for share in [Float(1), 0.8, 0.6, 0.4, 0.2] {
                let up = Double(stand.raise * share), level = max(0.32, (far * far - up * up).squareRoot()), way = start + turn * .pi / 180
                let want = face.eyes + SIMD3(Float(sin(way) * level), Float(up), Float(cos(way) * level)), place = fitted(want)
                var cost = Float(i) * 0.09 + (stand.raise == 0 ? 0 : (1 - share) * 0.5) + simd_distance(want, place) * 0.9 + crowded(place, face.eyes)
                if props.block(place, face.eyes) || !passes(place, face.eyes) { cost += 4 }
                // Behind a table a face without a body looks like a joke.
                if stand.heads > 2, props.block(place, simd_mix(face.chest, face.chin, SIMD3(repeating: 0.35))) { cost += 1.6 }
                cost += hides(other, from: place, face.eyes)
                // A wall has pushed it round to where one sees only hair.
                if simd_dot(simd_normalize(SIMD3(place.x - face.eyes.x, 0, place.z - face.eyes.z)), simd_normalize(SIMD3(face.facing.x, 0, face.facing.z))) < 0.05 { cost += 1.5 }
                if cost < least { (best, least) = (place, cost) }
                if stand.raise == 0 { break }
            }
        }
        c.position = best
        // A wall has stopped it: a shorter lens gives the head its size back.
        let got = Double(simd_distance(best, face.eyes))
        if abs(got - far) > far * 0.03 { c.focalLength = min(150, max(16, stand.lens * got / far)) }
        Operator.compose(&c, on: face.eyes, at: stand.eyes)
        c.roll = stand.roll
        c.focusDistance = Operator.focusDistance(c, to: face.eyes)
        return c
    }

    /// How badly the other one is in the way: in front of the face, or right where the camera wants to stand.
    func hides(_ other: Landmarks?, from place: SIMD3<Float>, _ face: SIMD3<Float>) -> Float {
        guard let other else { return 0 }
        let isBetween = [other.eyes, other.chest, other.hips].contains { Self.isNear($0, to: place, face) }, gap = simd_length(SIMD2(place.x - other.chest.x, place.z - other.chest.z))
        return (isBetween ? 2.5 : 0) + (gap < 0.5 && place.y < other.headTop.y + 0.1 ? 3 : 0)
    }

    /// A camera neither stands in somebody from the background nor right in front of their nose.
    private func crowded(_ place: SIMD3<Float>, _ face: SIMD3<Float>) -> Float {
        bystanders.reduce(0) { sum, one in
            let gap = simd_length(SIMD2(place.x - one.x, place.z - one.z)), isInTheWay = [Float(1), 1.5].contains { Self.isNear(one + SIMD3(0, $0, 0), to: place, face) }
            return sum + (gap < 0.8 ? 3 : 0) + (isInTheWay ? 1.5 : 0)
        }
    }

    /// Somebody is so near to the line that they would be in the way.
    private static func isNear(_ point: SIMD3<Float>, to a: SIMD3<Float>, _ b: SIMD3<Float>) -> Bool {
        let way = b - a, share = min(1, max(0, simd_dot(point - a, way) / max(simd_length_squared(way), 1e-4)))
        return share < 0.92 && simd_distance(point, a + way * share) < 0.3
    }

    /// Where a camera has room: in the set, or in the hall before it, where the fourth wall has been rolled away.
    func fitted(_ place: SIMD3<Float>) -> SIMD3<Float> {
        guard let hall = manifest.hall, place.z > manifest.high.z - 0.35 else {
            let low = manifest.low + SIMD3(0.35, 0.22, 0.35), high = manifest.high - SIMD3(0.35, 0.12, 0.35)
            return simd_clamp(place, simd_min(low, high), high)
        }
        let low = SIMD3(hall.roomLow.x + 0.4, 0.22, manifest.high.z - 0.35), high = SIMD3(hall.roomHigh.x - 0.4, 3.2, hall.high.z - 0.5)
        return simd_clamp(place, low, high)
    }

    /// From the hall one looks through the opening, and not through a side wall or over the top.
    func passes(_ place: SIMD3<Float>, _ face: SIMD3<Float>) -> Bool {
        guard let hall = manifest.hall, place.z > hall.roomHigh.z, face.z < hall.roomHigh.z else { return true }
        let share = (place.z - hall.roomHigh.z) / (place.z - face.z), at = place + (face - place) * share
        return at.x > hall.roomLow.x + 0.2 && at.x < hall.roomHigh.x - 0.2 && at.y < hall.roomHigh.y - 0.15
    }
}

/// What stands about on a set, ready for a question that is asked a few hundred times in a row: does it stand in the way?
struct Props: Sendable {
    private let boxes: [(back: simd_float4x4, low: SIMD3<Float>, high: SIMD3<Float>, centre: SIMD3<Float>, reach: Float)]

    /// What holds the walls from behind, and what hangs round the set. Its box goes round the whole room.
    private static let outside: Set<String> = ["flats", "cloth", "ground", "ceiling"]

    init(_ manifest: SetManifest, without struck: Set<String>) {
        boxes = manifest.instances.compactMap { one in
            let mesh = manifest.meshes[one.mesh], size = mesh.high - mesh.low, t = one.transform
            guard size.max() < 7, t.count == 16, !struck.contains(one.item), !Self.outside.contains(one.item), !one.item.hasPrefix("hall ") else { return nil }
            let matrix = simd_float4x4(SIMD4(t[0], t[1], t[2], t[3]), SIMD4(t[4], t[5], t[6], t[7]), SIMD4(t[8], t[9], t[10], t[11]), SIMD4(t[12], t[13], t[14], t[15]))
            let middle = matrix * SIMD4((mesh.low + mesh.high) / 2, 1), scale = max(simd_length(matrix.columns.0), simd_length(matrix.columns.1), simd_length(matrix.columns.2))
            return (matrix.inverse, mesh.low, mesh.high, SIMD3(middle.x, middle.y, middle.z), simd_length(size) / 2 * scale)
        }
    }

    /// Something stands between a lens or a lamp and a face.
    func block(_ from: SIMD3<Float>, _ to: SIMD3<Float>) -> Bool {
        let line = to - from, long = max(simd_length_squared(line), 1e-6)
        return boxes.contains { one in
            let share = min(1, max(0, simd_dot(one.centre - from, line) / long))
            guard simd_distance_squared(from + line * share, one.centre) < one.reach * one.reach else { return false }
            let p = one.back * SIMD4(from, 1), q = one.back * SIMD4(to, 1), start = SIMD3(p.x, p.y, p.z), way = SIMD3(q.x, q.y, q.z) - start
            // Several chairs in one piece have a box round all of them. Whoever stands inside of it with somebody else sees them well.
            func isInside(_ p: SIMD3<Float>) -> Bool { all(p .>= one.low) && all(p .<= one.high) }
            if isInside(start), isInside(start + way) { return false }
            let t1 = (one.low - start) / way, t2 = (one.high - start) / way, enter = simd_min(t1, t2).max(), leave = simd_max(t1, t2).min()
            return enter < leave && leave > 0 && enter < 0.95
        }
    }
}

private extension [InsideScene.Hour: String] {
    subscript(_ mood: AutoCrew.Mood, _ isSunny: Bool) -> String { self[isSunny ? .sun : mood == .day ? .day : mood == .warm ? .warm : .dark] ?? "" }
}

extension InsideScene {
    enum Hour { case sun, day, warm, dark }

    /// Why our crew lit it like this. Only the crew can say so, because nobody has written down how the film did it.
    fileprivate static let reasons: [Hour: String] = [
        .sun: "The sun does it, and nobody has to carry it. Nobody can move it either. So the crew turns the actors until their eyes are right, or waits.",
        .day: "A soft lamp for each face, a weak one that fills the shadows, and one from behind for the hair. You are not supposed to notice any of them.",
        .warm: "Warm lamps, as if they stood in the room, and soft shadows. Nobody here has anything to fear, or so you think.",
        .dark: "One lamp for each face, from the side that the camera does not see. So a dark half looks at you. An edge on the hair keeps the head off the black wall.",
    ]
}
