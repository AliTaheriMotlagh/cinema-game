import CoreGraphics
import FilmScience
import Foundation
import Metal
import simd
import SoundLab
import StageEngine
import StageModel
import StudioCore

/// Photographs lessons and scenes on a Mac, exactly as the app does on a phone. Used by `stageshot` and the tests.
public final class StageBench {
    public let content: StageContent
    public let renderer: StageRenderer
    private var troupes: [Set<String>: Troupe] = [:]

    public struct Report {
        public var setup: Setup
        public var reading: StageReading
        public var results: [(goal: Goal, result: Goal.Result)]
        public var image: CGImage
        public var isWon: Bool { results.allSatisfy(\.result.isMet) }
    }

    public init(quality: RenderQuality = .balanced) throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw CocoaError(.featureUnsupported) }
        content = StageContent(device: device, folder: StageContent.locate())
        renderer = try StageRenderer(content: content, quality: quality)
    }

    public func troupe(_ cast: [String]) throws -> Troupe {
        let key = Set(cast)
        if let ready = troupes[key] { return ready }
        let made = try Troupe(content: content.folder, cast: Array(key))
        troupes[key] = made
        return made
    }

    public func poses(_ actors: [ActorState], emotion: Emotion = .neutral, performance: Performance? = nil, time: Double = 2) throws -> [String: BodyPose] {
        let play = performance ?? .waiting(actors, isFemale: { CastMember.named($0).isFemale }, emotion: emotion)
        return try troupe(actors.map(\.cast)).poses(actors, performance: play, time: time)
    }

    public func people(_ actors: [ActorState], poses: [String: BodyPose]) throws -> People {
        let rigs = try troupe(actors.map(\.cast)).rigs
        var people: People = [:]
        for actor in actors { if let rig = rigs[actor.cast], let pose = poses[actor.id] { people[actor.id] = rig.landmarks(pose) } }
        return people
    }

    public func open(_ lesson: StageLesson, solved: Bool) throws -> (Setup, People, [String: BodyPose]) {
        var setup = lesson.start
        var poses = try poses(setup.state.actors)
        var people = try people(setup.state.actors, poses: poses)
        lesson.prepare(&setup, people)
        if solved {
            lesson.solve(&setup, people)
            poses = try self.poses(setup.state.actors)
            people = try self.people(setup.state.actors, poses: poses)
        }
        return (setup, people, poses)
    }

    public func rehearse(_ lesson: StageLesson, solved: Bool, width: Int = 480, view: Monitor.View = .graded) throws -> Report {
        let (setup, people, poses) = try open(lesson, solved: solved)
        let image = try photograph(setup, people: people, poses: poses, width: width, view: view)
        var reading = StageReading(state: setup.state, people: people, meters: renderer.meters, scope: renderer.scope)
        reading.grade = setup.grade
        reading.key = setup.key
        reading.practicals = try content.manifest(setup.state.set).practicals
        return Report(setup: setup, reading: reading, results: lesson.goals.map { ($0, $0.check(reading)) }, image: image)
    }

    public func photograph(_ setup: Setup, people: People, poses: [String: BodyPose], time: Double = 2, width: Int = 480, view: Monitor.View = .graded, samples: Int = 1, hidesGear: Bool = false) throws -> CGImage {
        var frame = StageFrame(state: setup.state, poses: poses, time: time)
        frame.grade = setup.grade
        frame.key = setup.key
        frame.plate = setup.plate
        frame.meters = StageReading.meterRequests(people)
        frame.monitor.view = view
        frame.hidesGear = hidesGear
        let height = Int((Double(width) / setup.camera.aspect.rawValue / 2).rounded()) * 2
        return try renderer.still(frame, width: width, height: height, samples: samples)
    }

    /// A picture that belongs to a question.
    public func photograph(_ still: SpotLesson.Still, width: Int = 480) throws -> CGImage {
        var setup = still.setup
        let poses = try poses(setup.state.actors, emotion: still.emotion), people = try people(setup.state.actors, poses: poses)
        still.frame(&setup, people)
        return try photograph(setup, people: people, poses: poses, width: width, hidesGear: true)
    }

    /// Meters on the real set.
    public func meter(_ setup: Setup, _ poses: [String: BodyPose], _ people: People) -> [String: MeterResult] {
        _ = try? photograph(setup, people: people, poses: poses, width: 192)
        return renderer.meters
    }

    /// One moment of a lesson that plays by itself.
    public struct Moment {
        public var time: Double
        public var image: CGImage
        /// How much the picture round what the player has to watch changes when that actor is taken out of it, 0...1.
        public var presence: Double
    }

    /// A continuous lesson as a perfect hand plays it, photographed at a few moments, in seconds after its beginning.
    public func take(_ follow: FollowLesson, at times: [Double], width: Int = 480) throws -> [Moment] {
        let (call, work, play, _) = try lit(follow.scene, dress: follow.dress), base = work.state.camera, first = follow.start(in: play)
        var session = FollowSession(lesson: follow, performance: play, base: base, people: call.people(work.state, play, at: first))
        let gain = pow(session.camera.exposure.tStop / base.exposure.tStop, 2)
        return try times.map { first + $0 }.filter { $0 < session.span.upperBound }.map { t -> Moment in
            let poses = call.poses(work.state, play, at: t), people = call.people(work.state, poses), hand = session.ideal(at: t, people: people)
            session.play(time: t, x: hand.x, y: hand.y, people: people)
            var camera = session.camera
            camera.exposure.exposureIndex *= gain
            let subject = session.subject(at: t)
            return try moment(t, work.state, camera, poses, people, of: subject, at: people[subject]?.eyes, width: width)
        }
    }

    /// A walk as the foley artist sees it, photographed on every footfall.
    public func walk(_ cue: CueLesson, width: Int = 480) throws -> [Moment] {
        guard case let .footsteps(id) = cue.moments else { return [] }
        let (call, work, play, _) = try lit(cue.scene, dress: cue.dress)
        let shot = AutoCrew.shoot(.master, state: work.state, performance: play, manifest: call.manifest) { call.people(work.state, play, at: $0) }
        return try cue.times(in: play, troupe: call.troupe).map { t -> Moment in
            let poses = call.poses(work.state, play, at: t), people = call.people(work.state, poses)
            var camera = shot.take.camera(at: t)
            if let person = people[id] { Operator.watchFeet(&camera, of: person) }
            return try moment(t, work.state, camera, poses, people, of: id, at: people[id].map { ($0.feet + $0.hips) / 2 }, width: width)
        }
    }

    /// What the player sees at every moment of a timed lesson, from the camera that belongs there.
    public func moments(_ cue: CueLesson, from angle: AutoCrew.Angle, width: Int = 480) throws -> [(time: Double, image: CGImage)] {
        let (call, work, play, _) = try lit(cue.scene, dress: cue.dress)
        let shot = AutoCrew.shoot(angle, state: work.state, performance: play, manifest: call.manifest) { call.people(work.state, play, at: $0) }
        return try cue.times(in: play, troupe: call.troupe).map { t in
            let poses = call.poses(work.state, play, at: t)
            var setup = Setup(state: work.state)
            setup.camera = shot.take.camera(at: t)
            return try (t, photograph(setup, people: call.people(work.state, poses), poses: poses, time: t, width: width, hidesGear: true))
        }
    }

    /// A scene that the crew has rehearsed and lit, for somebody who wants to play it on the floor.
    public func rehearsal(_ id: String) throws -> SceneWork { try lit(id, dress: { _, _ in }).work }

    /// A day on the set of a scene, with everybody in their place.
    public func day(_ scene: String, cast: String, seed: UInt64 = 1) throws -> SetDay {
        let film = try rehearsal(scene), set = film.state.set, name = try FloorPlan.set(set, manifest: content.manifest(set)), manifest = try content.manifest(name)
        let ground = try Ground(content.built(name), struck: FloorPlan.struck(manifest).union(film.state.struck), standing: FloorPlan(manifest).footprints)
        var day = try SetDay(film: film, story: .of(scene), cast: cast, manifest: manifest, ground: ground, troupe: troupe(SetDay.bodies(for: film.script, cast: cast)), seed: seed)
        day.surfaces = try Surfaces(content.built(name), struck: FloorPlan.struck(manifest).union(film.state.struck), round: day.heart)
        return day
    }

    /// A scene for somebody who walks into it, on the set with the hall round it and with all of its shots.
    public func inside(_ id: String) throws -> InsideScene {
        let day = try day(id, cast: "frank"), call = try self.call(day.film)
        return InsideScene(film: day.film, story: day.story, manifest: day.world.manifest, call: call)
    }

    /// What somebody on the floor sees, or the film camera when there is no eye. `monitor` is where its picture lies on the glass.
    public func photograph(_ day: SetDay, from eye: CameraState?, monitor: FrameWindow? = nil, width: Int = 640, warmUp: Int = 1) throws -> CGImage {
        let aspect = (eye ?? day.world.camera).aspect.rawValue
        return try renderer.still(frame(of: day, from: eye, monitor: monitor), width: width, height: Int((Double(width) / aspect / 2).rounded()) * 2, warmUp: warmUp)
    }

    /// Everything that is on the set right now, as the renderer wants it.
    public func frame(of day: SetDay, from eye: CameraState?, monitor: FrameWindow? = nil) -> StageFrame {
        let world = day.world
        var frame = StageFrame(state: world.state(like: day.film.state), poses: world.poses, time: world.time)
        frame.crew = world.floor.people.map(\.state)
        frame.dressing = world.shown + world.marks
        frame.exhibits = world.carried
        if let boom = world.boom { frame.microphone = .init(position: boom.tip, target: boom.target, end: boom.end) }
        frame.meters = world.meterRequests
        frame.rails = world.rails
        frame.viewer = eye
        if let eye, let me = world.people[FloorWorld.player]?.eyes { (frame.clearance, frame.followed) = (simd_distance(eye.position, me) + 0.1, FloorWorld.player) }
        frame.hidesGear = eye == nil
        frame.isCut = true
        (frame.darkest, frame.watched) = (world.darkest, world.watched)
        if eye != nil, let film = world.monitor(like: day.film.state) {
            var feed = StageFrame.Feed(camera: film.camera, struck: film.struck, place: world.isFeedWanted ? monitor : nil)
            (feed.grade, feed.hidden, feed.dressing) = (world.look?.grade ?? .neutral, world.unseen, world.photograph)
            frame.feed = feed
        }
        // Whoever looks through the film camera sees what the film shows, in its colours and without anybody who works there.
        if let look = world.look, eye == nil || look.isEverywhere { frame.grade = look.grade }
        if eye == nil {
            frame.crew.removeAll { world.unseen.contains($0.id) }
            frame.state.actors.removeAll { world.unseen.contains($0.id) }
        }
        frame.showsCamera = !world.isCameraHidden
        return frame
    }

    private func lit(_ id: String, dress: (inout StageState, People) -> Void) throws -> (call: CrewCall, work: SceneWork, play: Performance, opening: People) {
        let (call, script, play) = try scene(id)
        var work = script
        call.light(&work, meter: { self.meter($0, $1, $2) })
        let opening = call.people(work.state, play, at: 0)
        dress(&work.state, opening)
        return (call, work, play, opening)
    }

    private func moment(
        _ time: Double, _ state: StageState, _ camera: CameraState, _ poses: [String: BodyPose], _ people: People, of subject: String, at place: SIMD3<Float>?, width: Int
    ) throws -> Moment {
        var setup = Setup(state: state)
        setup.camera = camera
        func picture(_ poses: [String: BodyPose]) throws -> (image: CGImage, scope: ScopeImage?) {
            let image = try photograph(setup, people: people, poses: poses, time: time, width: width, hidesGear: true)
            return (image, renderer.scope)
        }
        let with = try picture(poses), without = try picture(poses.filter { $0.key != subject })
        guard let place, let middle = CameraGeometry(camera).project(place)?.frame, let a = with.scope, let b = without.scope else {
            return Moment(time: time, image: with.image, presence: 0)
        }
        var sum = 0.0, count = 0.0
        for y in 0 ..< a.height where abs((Double(y) + 0.5) / Double(a.height) - Double(middle.y)) < 0.12 {
            for x in 0 ..< ScopeImage.width where abs((Double(x) + 0.5) / Double(ScopeImage.width) - Double(middle.x)) < 0.05 {
                let i = (y * ScopeImage.width + x) * 4
                for k in 0 ..< 3 { sum += abs(Double(a.graded[i + k]) - Double(b.graded[i + k])) / 255 }
                count += 3
            }
        }
        return Moment(time: time, image: with.image, presence: sum / max(count, 1))
    }

    public func call(_ work: SceneWork) throws -> CrewCall {
        try CrewCall(troupe: troupe(work.state.actors.map(\.cast)), manifest: content.manifest(work.state.set))
    }

    /// A scene with its first cast, rehearsed and ready to play.
    public func scene(_ id: String) throws -> (call: CrewCall, work: SceneWork, performance: Performance) {
        let script = ScriptScene.named(id), manifest = try content.manifest(script.set)
        let actors = script.actors(cast: ScriptScene.defaultCast[id] ?? [:], manifest: manifest)
        var work = SceneWork(scene: id, state: StageState(set: script.set, camera: AutoCrew.stock(for: script), actors: actors, practicals: script.practicals, atmosphere: script.atmosphere(), struck: script.struck))
        let call = try self.call(work), play = call.rehearse(work)
        work.performance = play
        return (call, work, play)
    }

    /// A film made entirely by the crew.
    public func film(_ story: Story, rule: Rule? = nil) throws -> FilmProject {
        var film = FilmProject(story: story) { try? self.content.manifest($0) }
        film.obey(rule)
        for i in film.scenes.indices {
            let crew = try call(film.scenes[i])
            crew.complete(&film.scenes[i], meter: { self.meter($0, $1, $2) })
        }
        return film
    }

    /// One frame of a film as the audience sees it, or nil when there is no picture.
    public func frame(_ film: FilmProject, at time: Double, width: Int = 480) throws -> CGImage? {
        guard case let .scene(index, t, _, _) = film.moment(at: time) else { return nil }
        return try frame(film.scenes[index], at: t, grade: film.shown, width: width)
    }

    /// One picture of a scene that has been cut, at a time of its performance.
    public func frame(_ work: SceneWork, at t: Double, grade: Grade = Grade(), width: Int = 480) throws -> CGImage? {
        guard let shot = work.cut(at: t).flatMap({ work.shot($0.shot) }), let play = work.performance else { return nil }
        let call = try self.call(work)
        var setup = Setup(state: work.state, grade: grade)
        setup.camera = shot.take.camera(at: t)
        let poses = call.poses(work.state, play, at: t)
        return try photograph(setup, people: call.people(work.state, poses), poses: poses, time: t, width: width, hidesGear: true)
    }

    public func judge(_ film: FilmProject, sound: SoundLab.Reel.Report? = nil) throws -> FilmReport {
        let calls = try film.scenes.map { try self.call($0) }
        return Critics.judge(film, sound: sound) { i, t in calls[i].people(film.scenes[i].state, film.scenes[i].performance!, at: t) }
    }
}
