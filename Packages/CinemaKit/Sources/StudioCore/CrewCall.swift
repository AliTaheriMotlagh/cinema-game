import FilmScience
import Foundation
import SoundLab
import StageModel
import simd

/// Reads light meters on a set. The renderer answers in the app; tests can answer by hand.
public typealias MeterReader = (Setup, _ poses: [String: BodyPose], _ people: People) -> [String: MeterResult]

/// The whole crew at work on one scene: rehearse, light, expose, cover and cut.
public struct CrewCall: Sendable {
    public let troupe: Troupe
    public let manifest: SetManifest

    public init(troupe: Troupe, manifest: SetManifest) {
        self.troupe = troupe
        self.manifest = manifest
    }

    public func poses(_ state: StageState, _ performance: Performance, at time: Double) -> [String: BodyPose] {
        troupe.poses(state.actors, performance: performance, time: time)
    }

    /// Whoever has a part. The crew frames and lights them, and nobody in the background.
    public func people(_ state: StageState, _ poses: [String: BodyPose]) -> People {
        var out: People = [:]
        for actor in state.actors where !actor.isExtra { if let pose = poses[actor.id], let rig = troupe.rigs[actor.cast] { out[actor.id] = rig.landmarks(pose) } }
        return out
    }

    public func people(_ state: StageState, _ performance: Performance, at time: Double) -> People { people(state, poses(state, performance, at: time)) }

    /// Plays the script. Recorded lines set their own length, and in a silent film the cards do.
    public func rehearse(_ work: SceneWork, recordings: [Int: PerformanceBuilder.Recording] = [:]) -> Performance {
        let cues = work.cues(manifest: manifest), staging = Staging.of(work.script.id)
        var builder = PerformanceBuilder(
            actors: work.state.actors, isFemale: Dictionary(CastMember.all.flatMap { one in Act.all(of: one.id).map { ($0, one.isFemale) } }, uniquingKeysWith: { a, _ in a }), recordings: work.isSilent ? work.cardLengths(cues) : recordings,
            intensity: Float(work.intensity)
        )
        (builder.marks, builder.rests, builder.treads) = (work.script.marks, staging.rests, manifest.treads)
        builder.extras = Dictionary(uniqueKeysWithValues: staging.extras.map { ($0.id, $0.acts) })
        builder.companions = Dictionary(uniqueKeysWithValues: staging.extras.filter { !$0.steps.isEmpty }.map { ($0.id, $0.steps.compactMapValues(manifest.mark)) })
        return builder.build(cues)
    }

    /// The moment a gaffer lights for: everyone has reached their last mark.
    public func lightingMoment(_ performance: Performance) -> Double {
        performance.tracks.values.flatMap(\.moves).map(\.end).max().map { min($0 + 0.3, performance.duration) } ?? min(1.5, performance.duration)
    }

    /// Where the cameras of a real film stood, seen from the two, when its light is to come for them. Nil where the crew
    /// decides, and where the film looks from all sides.
    private func filmFront(_ work: SceneWork, _ people: People) -> SIMD3<Float>? {
        guard let original = work.script.original, original.isLitForViews, case let views = original.views, !views.isEmpty, let a = people["a"], let b = people["b"] else { return nil }
        let out = AutoCrew.across(a, b), middle = (a.eyes + b.eyes) / 2
        let sum = views.map { view in
            let way = SIMD3(view.eye.x - middle.x, 0, view.eye.z - middle.z)
            return way / max(simd_length(way), 0.01)
        }.reduce(SIMD3(), +) / Float(views.count)
        guard simd_length(sum) > 0.6 else { return nil }
        // Square to the line between the two. Only where one stands before the other is it the way of the camera itself.
        let side = simd_dot(simd_normalize(sum), out)
        return abs(side) > 0.5 ? out * (side > 0 ? 1 : -1) : simd_normalize(sum)
    }

    /// Lights the set for the scene's mood and sets the exposure from a meter.
    public func light(_ work: inout SceneWork, meter: MeterReader) {
        guard let play = work.performance else { return }
        let time = lightingMoment(play), poses = poses(work.state, play, at: time), people = people(work.state, poses)
        let isDay = manifest.isExterior && (6 ... 17.9).contains(work.state.atmosphere.hour), isMeasured = manifest.id.isMeasuredSet
        let isDaylit = AutoCrew.daylight(in: manifest) != nil && (6 ... 17.3).contains(work.state.atmosphere.hour)
        let stock = AutoCrew.stock(for: work.script, manifest: manifest), under = isDaylit && [.tense, .night].contains(work.script.mood) ? -1.9 : -0.9
        work.state.lights = []
        work.state.camera.exposure = stock.exposure
        work.state.camera.whiteBalance = stock.whiteBalance
        func read() -> Double? {
            let meters = meter(Setup(state: work.state), poses, people)
            let reading = StageReading(state: work.state, people: people, meters: meters)
            guard let first = Metric.faceStops("a").value(reading) else { return nil }
            // Whoever sits with their back to the window counts too, or there is only an outline of them.
            guard work.script.mood == .day, !manifest.isExterior, let second = Metric.faceStops("b").value(reading), first - second > 1 else { return first }
            return (first + second) / 2
        }
        // Set the stop for the place first, then bring lamps that belong with it.
        if isDay {
            for _ in 0 ..< 2 { if let stops = read() { work.state.camera.exposure = AutoCrew.expose(work.state.camera.exposure, faceStops: stops, target: -0.3) } }
        } else {
            if work.script.mood == .day || isMeasured, let stops = read(), stops > under + 0.1 || isDaylit {
                work.state.camera.exposure = AutoCrew.expose(work.state.camera.exposure, faceStops: stops, target: under)
                // What the window doesn't give comes from lamps, and not from a noisy picture.
                work.state.camera.exposure.exposureIndex = min(work.state.camera.exposure.exposureIndex, 800)
            }
            AutoCrew.light(&work.state, people: people, manifest: manifest, mood: work.script.mood, isDaylit: isDaylit, isFrugal: work.page != nil, front: filmFront(work, people))
            // Somebody whose lamp stands behind a wall is still in the dark. Then the lamp walks round to the other side.
            func faces() -> [String: Double] {
                let reading = StageReading(state: work.state, people: people, meters: meter(Setup(state: work.state), poses, people))
                return people.keys.reduce(into: [:]) { $0[$1] = Metric.faceStops($1).value(reading) }
            }
            let first = faces(), dark = Set(first.filter { $0.value < AutoCrew.keyStops(work.script.mood) - 1.8 }.keys)
            if !dark.isEmpty {
                let before = work.state.lights
                AutoCrew.light(&work.state, people: people, manifest: manifest, mood: work.script.mood, isDaylit: isDaylit, isFrugal: work.page != nil, front: filmFront(work, people), turned: dark)
                let second = faces()
                if dark.reduce(0, { $0 + (second[$1] ?? -9) - (first[$1] ?? -9) }) < 0.5 * Double(dark.count) { work.state.lights = before }
            }
            if let stops = read(), stops > (manifest.isExterior ? -0.4 : 0.5) { work.state.camera.exposure = AutoCrew.expose(work.state.camera.exposure, faceStops: stops, target: manifest.isExterior && work.script.mood == .warm ? -0.6 : 0) }
        }
        if work.script.original != nil, !manifest.isExterior { lightTheWait(&work, isDaylit: isDaylit, meter: meter) }
        if let wish = work.script.original?.brightness, let stops = read() { work.state.camera.exposure = AutoCrew.expose(work.state.camera.exposure, faceStops: stops, target: wish) }
        // Whoever lurks in the background gets a small lamp when everything else is set, and stays darker than the people the scene is about.
        for extra in Staging.of(work.script.id).extras {
            guard let azimuth = extra.lamp, let actor = work.state.actor(extra.id), let pose = poses[extra.id], let person = troupe.rigs[actor.cast]?.landmarks(pose) else { continue }
            work.state.lights.append(Gaffer.lamp("auto.\(extra.id)", "Small lamp", "pocket", on: person, azimuth: azimuth, elevation: 24, distance: 2.6, stops: -0.7, camera: work.state.camera, beam: 34))
        }
        // Nobody saw the colour of the light in a black and white film. Whoever wants to see one of them in colour wants to see skin.
        // Far from white a meter reads a little wrong, so it is read once more after the first correction.
        for _ in 0 ..< (work.script.source != nil ? 2 : 0) {
            let reading = StageReading(state: work.state, people: people, meters: meter(Setup(state: work.state), poses, people))
            let shifts = people.keys.sorted().compactMap { Metric.warmth($0).value(reading) }
            guard let warmest = shifts.max() else { break }
            // Between the two of them, and nobody turns orange because the other one stands at a window.
            let mean = shifts.reduce(0, +) / Double(shifts.count), wanted = min(work.script.mood == .warm ? 16.0 : 6, 24 - (warmest - mean))
            work.state.camera.whiteBalance = AutoCrew.balance(work.state.camera.whiteBalance, warmth: mean, target: wanted)
        }
        // The camera of the film comes last: it sees the same light with other numbers.
        work.loadCamera()
        work.isLitByPlayer = false
    }

    /// The lamps stand where everybody ends up. Somebody who has waited at the door for half of the scene, while the film looked at them, needs one for that place as well.
    private func lightTheWait(_ work: inout SceneWork, isDaylit: Bool, meter: MeterReader) {
        guard let play = work.performance else { return }
        let home = people(work.state, play, at: lightingMoment(play)), step = 0.5, moments = Array(stride(from: 0, to: play.duration, by: step))
        for id in home.keys.sorted() {
            guard let track = play.tracks[id], let there = home[id] else { continue }
            let places = moments.map { (time: $0, at: track.place(at: $0).position) }.filter { simd_length(SIMD2($0.at.x - there.feet.x, $0.at.z - there.feet.z)) > 1.1 }
            // The place where they stay the longest, and for how long.
            func company(_ one: SIMD3<Float>) -> [Double] { places.filter { simd_distance($0.at, one) < 0.35 }.map(\.time) }
            guard let stay = places.map({ company($0.at) }).max(by: { $0.count < $1.count }), Double(stay.count) * step > 5 else { continue }
            let poses = poses(work.state, play, at: stay[stay.count / 2]), people = people(work.state, poses), before = work.state.lights
            func brightness() -> Double { Metric.faceStops(id).value(StageReading(state: work.state, people: people, meters: meter(Setup(state: work.state), poses, people))) ?? -9 }
            guard brightness() < AutoCrew.keyStops(work.script.mood) - 0.6 else { continue }
            let tries = [Set<String>(), [id]].compactMap { turned -> (lamp: FilmLight, stops: Double)? in
                var state = work.state
                AutoCrew.light(&state, people: people, manifest: manifest, mood: work.script.mood, isDaylit: isDaylit, isFrugal: work.page != nil, front: filmFront(work, people), turned: turned)
                guard var lamp = state.lights.first(where: { $0.id == "auto.key.\(id)" }) else { return nil }
                (lamp.id, lamp.name) = ("auto.wait.\(id)", "Lamp for the wait")
                work.state.lights = before + [lamp]
                defer { work.state.lights = before }
                return (lamp, brightness())
            }
            guard let best = tries.max(by: { $0.stops < $1.stops }) else { continue }
            work.state.lights.append(best.lamp)
            guard best.stops < AutoCrew.keyStops(work.script.mood) - 0.6, let face = people[id] else { continue }
            // Somebody with their back to a window: what the crew puts up for the other one is a fill for them. They get a soft lamp of their own, where nobody stands before it.
            let soft = [38.0, -38, 58, -58].map { azimuth -> (lamp: FilmLight, stops: Double) in
                var lamp = Gaffer.lamp("auto.wait.\(id)", "Lamp for the wait", "softbox", on: face, azimuth: azimuth, elevation: 24, distance: 1.9, stops: AutoCrew.keyStops(work.script.mood) - 0.3, camera: work.state.camera)
                lamp.kelvin = best.lamp.kelvin
                work.state.lights = before + [lamp]
                defer { work.state.lights = before + [best.lamp] }
                return (lamp, brightness())
            }
            if let soft = soft.max(by: { $0.stops < $1.stops }), soft.stops > best.stops + 0.3 { work.state.lights = before + [soft.lamp] }
        }
    }

    /// Everything from an empty stage to a scene that plays.
    public func complete(_ work: inout SceneWork, meter: MeterReader) {
        let play = work.performance ?? rehearse(work)
        work.performance = play
        if work.needsLight { light(&work, meter: meter) }
        cover(&work)
        if work.cuts.isEmpty { work.cuts = cut(work) }
        measure(&work, meter: meter)
    }

    /// Fills in the angles nobody has shot.
    public func cover(_ work: inout SceneWork) {
        guard let play = work.performance else { return }
        let state = work.state
        // One pass over the performance serves every angle.
        let step = 0.1, count = Int((play.duration / step).rounded(.up)) + 1
        let all = (0 ... count).map { people(state, play, at: Double($0) * step) }
        for angle in AutoCrew.Angle.allCases where !work.shots.contains(where: { $0.angle == angle && !$0.isPlayers }) {
            work.shots.append(AutoCrew.shoot(angle, state: state, performance: play, manifest: manifest, rule: work.rule) { all[min(count, Int(($0 / step).rounded()))] })
        }
        // A scene from a real film is shot from where its camera stood as well, unless the film is made by a rule of its own.
        guard work.rule == nil, let original = work.script.original, !work.shots.contains(where: { $0.id.hasPrefix(Original.mark) }) else { return }
        work.shots += AutoCrew.shoot(original, state: state, performance: play)
    }

    /// The crew's own edit: as the film was cut, where a scene comes from one. A camera that cannot follow anybody may lose them, so then somebody looks at every picture first.
    public func cut(_ work: SceneWork) -> [Cut] {
        if let original = work.script.original, case let cuts = AutoCrew.edit(like: original, work), !cuts.isEmpty { return cuts }
        guard work.rule == .still, let play = work.performance else { return AutoCrew.edit(work) }
        return AutoCrew.edit(work) { people(work.state, play, at: $0) }
    }

    /// Reads the light on the faces each used shot favours.
    public func measure(_ work: inout SceneWork, meter: MeterReader) {
        guard let play = work.performance else { return }
        for i in work.shots.indices where work.cuts.contains(where: { $0.shot == work.shots[i].id }) {
            let time = work.cuts.filter { $0.shot == work.shots[i].id }.map(\.time).max().map { min($0 + 0.8, play.duration) } ?? 1
            let poses = poses(work.state, play, at: time), people = people(work.state, poses)
            var state = work.state
            state.camera = work.shots[i].take.camera(at: time)
            let reading = StageReading(state: state, people: people, meters: meter(Setup(state: state), poses, people))
            let who = work.shots[i].angle?.favours ?? "a"
            work.shots[i].faceStops = Metric.faceStops(who).value(reading)
            work.shots[i].contrast = Metric.contrast(who).value(reading)
        }
    }

    /// Steps, room and effects for a scene, placed where they happen.
    public func foley(_ work: SceneWork) -> [(time: Double, seed: UInt64)] {
        guard let play = work.performance else { return [] }
        return play.tracks.values.flatMap { troupe.footsteps($0) }.sorted().enumerated().map { ($1, UInt64($0 + 1)) }
    }
}
