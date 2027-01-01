import FilmScience
import Foundation
import simd
import StageBench
import StageModel
import StudioCore
import Testing
import Wording

/// A scene that somebody walks into and changes. Whatever the desk offers is there to be seen, does what the words under it say,
/// and answers the questions of the director in more than one way.
@Suite("Inside a scene", .serialized) struct InsideTests {
    /// A bench of its own, because the days of the other suites go on at the same time. Within this one the tests come one after another.
    private nonisolated(unsafe) static var bench: StageBench?
    private nonisolated(unsafe) static var scenes: [String: InsideScene] = [:]
    static let all = ScriptScene.onSet.map(\.id)
    static let films = Story.films.flatMap(\.scenes).map(\.id)

    static func openBench() throws -> StageBench {
        if let bench { return bench }
        let new = try StageBench(quality: .light)
        bench = new
        return new
    }

    static func open(_ id: String) throws -> InsideScene {
        if let ready = scenes[id] { return ready }
        let new = try openBench().inside(id)
        scenes[id] = new
        return new
    }

    static func troupe(_ inside: InsideScene) throws -> Troupe { try openBench().troupe(Array(Set(inside.film.actors.map(\.cast)))) }

    /// Everybody with a part at a few moments of the play, away from its very beginning and its very end.
    static func moments(_ inside: InsideScene, _ count: Int = 6) throws -> [(time: Double, people: People)] {
        let play = try #require(inside.work.performance), range = inside.work.range, call = try openBench().call(inside.work)
        return (0 ..< count).map { i in
            let time = range.lowerBound + (Double(i) + 0.5) / Double(count) * (range.upperBound - range.lowerBound)
            return (time, call.people(inside.work.state, play, at: time).filter { inside.parts.contains($0.key) })
        }
    }

    /// The film, about one of them, with one thing changed.
    static func version(_ station: Variation.Station, _ way: String, about: String? = nil) -> Version {
        var out = Version(about: about)
        out[station] = way
        return out
    }

    // MARK: The desk

    @Test("At every station there is more than one way, the first is the film, and each of them says why", arguments: all)
    func stations(_ id: String) throws {
        let inside = try Self.open(id)
        for station in Variation.Station.allCases {
            let ways = inside.variations(station)
            // In a room without a window it is always the same time of day, and only the air is left to change. A practice scene has one print.
            if station != .print || inside.story.source != nil { #expect(ways.count >= (station == .hour ? 2 : 3), "\(id) offers \(ways.count) ways for \(station)") }
            #expect(ways.first?.isFilm == true && ways.dropFirst().allSatisfy { !$0.isFilm } && Set(ways.map(\.id)).count == ways.count)
            for way in ways {
                #expect(inside.variation(station, way.way) == way && way.station == station)
                #expect(way.why.count > 40 && way.why.said(in: .persian) != way.why && way.name.said(in: .persian) != way.name, "\(way.id) in Persian")
            }
        }
    }

    @Test("Whoever chooses a camera of their own sees the face that the picture is about", arguments: all)
    func pictures(_ id: String) throws {
        let inside = try Self.open(id)
        for moment in try Self.moments(inside) {
            for part in inside.parts {
                for station in [Variation.Station.camera, .lens] {
                    for way in inside.variations(station).dropFirst() {
                        let version = Self.version(station, way.way, about: part), camera = inside.setup(version, at: moment.time, people: moment.people).camera
                        #expect(inside.subject(version, at: moment.time) == part)
                        let face = try #require(moment.people[part]), seen = try #require(face.framed(by: camera), "\(id) \(way.id): \(part) is behind the camera")
                        #expect((0.03 ... 0.97).contains(seen.eyes.x) && (0.02 ... 0.95).contains(seen.eyes.y), "\(id) \(way.id) at \(moment.time): the eyes of \(part) are at \(seen.eyes)")
                        #expect((14 ... 150).contains(camera.focalLength) && camera.position.y > 0.1, "\(way.id): \(camera.focalLength) mm at \(camera.position)")
                    }
                }
            }
        }
    }

    @Test("A lens changes the room and leaves the face as large as it was", arguments: films)
    func lenses(_ id: String) throws {
        let inside = try Self.open(id)
        for moment in try Self.moments(inside, 3) {
            for part in inside.parts {
                func size(_ way: String) throws -> Double { try #require(moment.people[part]?.framed(by: inside.setup(Self.version(.lens, way, about: part), at: moment.time, people: moment.people).camera)).headHeight }
                let film = try size(Version.film)
                for way in ["wide", "long"] {
                    let now = try size(way)
                    #expect((0.6 ... 1.7).contains(now / film), "\(id) \(way) at \(moment.time): the head of \(part) goes from \(film) to \(now)")
                }
            }
        }
    }

    @Test("A camera that moves keeps the face in the picture, and it moves without a jump", arguments: films)
    func moves(_ id: String) throws {
        let inside = try Self.open(id), range = inside.work.range, times = Array(stride(from: range.lowerBound + 0.05, to: range.upperBound, by: 0.1))
        let play = try #require(inside.work.performance), call = try Self.openBench().call(inside.work), marks = call.people(inside.work.state, play, at: range.lowerBound)
        // Everybody stands still, so that only the camera moves.
        func camera(_ way: String, _ time: Double) -> CameraState { inside.setup(Self.version(.move, way), at: time, people: marks, marks: marks).camera }
        for way in inside.variations(.move).dropFirst() {
            var largest: Float = 0, lost = 0, widest = 1.0, before: (camera: CameraState, picture: Int)?
            for time in times {
                let film = camera(Version.film, time), now = camera(way.way, time), picture = inside.picture(Version(), at: time), about = inside.subject(Version(), at: inside.piece(Version(), at: time).lowerBound + 0.02)
                largest = max(largest, simd_distance(film.position, now.position) + abs(film.yaw - now.yaw))
                if let before, before.picture == picture { #expect(simd_distance(before.camera.position, now.position) < 0.3, "\(id) \(way.way) jumps at \(time)") }
                before = (now, picture)
                guard way.way != "whip", let face = marks[about], let then = face.framed(by: film), (0.05 ... 0.95).contains(then.eyes.x), (0.05 ... 0.92).contains(then.eyes.y) else { continue }
                if let seen = face.framed(by: now), (0.02 ... 0.98).contains(seen.eyes.x), (0.02 ... 0.96).contains(seen.eyes.y) {
                    if way.way == "vertigo" { #expect((0.8 ... 1.25).contains(seen.headHeight / then.headHeight), "\(id): the face goes from \(then.headHeight) to \(seen.headHeight) at \(time)") }
                } else { lost += 1 }
                widest = min(widest, now.focalLength / film.focalLength)
            }
            #expect(lost == 0, "\(id) \(way.way) loses the face \(lost) times")
            #expect(largest > (way.way == "hand" ? 0.01 : 0.12), "\(id) \(way.way): nothing moves, only \(largest)")
            #expect((widest < 0.8) == (way.way == "vertigo"), "\(id) \(way.way): the lens goes to \(widest)")
        }
    }

    @Test("Smaller and bigger are the same words at the same moments, and other faces", arguments: all)
    func acting(_ id: String) throws {
        let inside = try Self.open(id), film = try #require(inside.play(Version())), small = try #require(inside.play(Self.version(.acting, "smaller"))), big = try #require(inside.play(Self.version(.acting, "bigger")))
        func strength(_ play: Performance) -> Float { play.tracks.values.flatMap(\.moods).reduce(0) { $0 + $1.strength } }
        #expect(film == inside.work.performance && strength(small) < strength(film) * 0.6 && strength(big) > strength(film) * 1.4)
        for other in [small, big] { #expect(other.duration == film.duration && other.lines.map(\.line.time) == film.lines.map(\.line.time)) }
        let kept = try inside.kept(Keepsake(version: Self.version(.acting, "bigger")), troupe: Self.troupe(inside))
        #expect(kept.performance == big && kept.intensity > inside.work.intensity * 1.4 && Self.version(.acting, "bigger").jobs == [.direction])
    }

    @Test("Every lamp that somebody chooses stands on the set, and on the side that its name says", arguments: all)
    func lamps(_ id: String) throws {
        let inside = try Self.open(id), hall = inside.manifest.hall, low = hall?.roomLow ?? inside.manifest.low, high = hall?.roomHigh ?? inside.manifest.high
        let floor = try Ground(Self.openBench().content.built(inside.work.state.set), cell: 0.04)
        for moment in try Self.moments(inside, 3) {
            for way in inside.variations(.light).dropFirst() where way.way != Variation.hand {
                let lamps = inside.setup(Self.version(.light, way.way), at: moment.time, people: moment.people).state.lights.filter { $0.id.hasPrefix(InsideScene.key) }
                #expect(Set(lamps.map(\.id)) == Set(inside.parts.map { InsideScene.key + $0 }), "\(id) \(way.id): \(lamps.map(\.id))")
                for lamp in lamps {
                    let part = String(lamp.id.dropFirst(InsideScene.key.count)), face = try #require(moment.people[part]), to = lamp.position - face.eyes
                    #expect(lamp.isOn && lamp.dimmer > 0 && lamp.position.y >= 0.15)
                    #expect((low.x - 0.05 ... high.x + 0.05).contains(lamp.position.x) && lamp.position.z > low.z - 0.05 && lamp.position.y < high.y + 0.4, "\(id) \(way.id): the lamp for \(part) stands at \(lamp.position) in a room from \(low) to \(high)")
                    let level = simd_length(SIMD2(to.x, to.z)), nose = SIMD2(face.facing.x, face.facing.z), before = simd_dot(SIMD2(to.x, to.z), simd_normalize(nose)) / max(level, 0.01)
                    switch way.way {
                    case "below": #expect(to.y < -0.15, "\(id): the lamp from below is \(to.y) over the eyes of \(part)")
                    case "above": #expect(to.y > level * 0.7, "\(id): the lamp from above is \(to.y) up and \(level) away")
                    // Before somebody who looks at a wall there is no room for a lamp.
                    case "front" where floor.view(at: SIMD2(face.eyes.x, face.eyes.z) + simd_normalize(nose) * 0.45) > 0.3: #expect(before > 0.05, "\(id): the lamp from the front stands beside \(part), at \(before)")
                    default: break
                    }
                }
            }
        }
    }

    @Test("A lamp in somebody's own hand goes where they go, and what it does comes from where it is", arguments: films)
    func carried(_ id: String) throws {
        let inside = try Self.open(id), moment = try Self.moments(inside, 3)[1], part = try #require(inside.parts.first), face = try #require(moment.people[part]).eyes
        var version = Self.version(.light, Variation.hand, about: part)
        /// The lamp at a place, and how much of somebody it hides. Nil where a wall has pushed it away.
        func put(_ place: SIMD3<Float>) throws -> (lamp: FilmLight, secret: Double)? {
            version.lamp = place
            let setup = inside.setup(version, at: moment.time, people: moment.people), lamps = setup.state.lights.filter { $0.id == InsideScene.held }, lamp = try #require(lamps.first)
            #expect(lamps.count == 1 && lamp.isOn && !setup.state.lights.contains { $0.id.hasPrefix(InsideScene.key) })
            guard simd_distance(lamp.position, place) < 0.05 else { return nil }
            return (lamp, inside.impression(setup, inside.settled(version), people: moment.people, about: part)[.secret])
        }
        let eye = inside.setup(version, at: moment.time, people: moment.people).camera.position - face, toward = simd_normalize(SIMD3(eye.x, 0, eye.z) + SIMD3(0, 0, 1e-4)), across = SIMD3(toward.z, 0, -toward.x)
        let front = try put(face + toward * 1.2), behind = try put(face - toward * 1.2)
        let sides: [(lamp: FilmLight, secret: Double)] = try [across, -across].compactMap { try put(face + $0 * 1.2) }
        for side in sides { if let front { #expect(front.secret < side.secret) }; if let behind { #expect(side.secret < behind.secret) } }
        // Nobody turns it up when its owner goes away.
        var places: [Double] = []
        for far in [Float(1), 1.4, 2, 2.6] { for way in [toward, across, -across, -toward] { if let lamp = try put(face + way * far)?.lamp { places.append(lamp.dimmer) } } }
        #expect(places.count > 3 && Set(places).count == 1, "\(id): \(places)")
        // Without a place it stands beside a nose, and whoever takes the scene home leaves it on a stand.
        version.lamp = nil
        let lamp = try #require(inside.setup(version, at: moment.time, people: moment.people).state.lights.first { $0.id == InsideScene.held })
        #expect(simd_distance(lamp.position, face) < 3)
        let home = try inside.kept(Keepsake(version: version), troupe: Self.troupe(inside))
        #expect(home.state.lights.contains { $0.id == InsideScene.key + Variation.hand } && !home.state.lights.contains { $0.id == InsideScene.held })
        version[.light] = "side"
        #expect(version == Self.version(.light, "side", about: part))
    }

    @Test("Whoever walks with the lamp in their hand sees it go along")
    func carrying() throws {
        var me = try Visitor("subject1")
        me.wait(14)
        me.pick("station.light", "way.light.hand", wait: 0.6)
        for _ in 0 ..< 2 {
            let from = me.day.world.place, lamp = try #require(me.day.world.lamps.first { $0.id == InsideScene.held })
            #expect(simd_distance(SIMD2(lamp.position.x, lamp.position.z), from) < 0.7)
            // Wherever there is room to go.
            for i in 0 ..< 12 where simd_distance(me.day.world.place, from) < 0.6 {
                let turn = Float(i) * 0.5
                me.day.act(.walk(from + SIMD2<Float>(sin(turn), cos(turn)) * 1.2))
                me.wait(2.5)
            }
            let now = try #require(me.day.world.lamps.first { $0.id == InsideScene.held })
            #expect(simd_distance(me.day.world.place, from) > 0.6 && simd_distance(now.position, lamp.position) > 0.3)
            #expect(simd_distance(SIMD2(now.position.x, now.position.z), me.day.world.place) < 0.7)
            let isBesideAnother = me.day.world.lamps.contains { $0.id != InsideScene.held && me.day.world.distance(to: $0.position) < 1.3 }
            #expect(isBesideAnother || me.day.prompt?.id != "desk.light", "The lamp in the hand asks to be moved")
        }
        me.pick("compare", wait: 0.5)
        #expect(!me.day.world.lamps.contains { $0.id == InsideScene.held })
    }

    @Test("What the desk says about a way is what the needles do", arguments: all)
    func needles(_ id: String) throws {
        let inside = try Self.open(id), troupe = try Self.troupe(inside)
        for part in inside.parts {
            func felt(_ station: Variation.Station, _ way: String) throws -> Impression { try #require(inside.feeling(Self.version(station, way, about: part), about: part, played: troupe), "\(id): \(part) is never seen with \(station).\(way)") }
            let film = try felt(.light, Version.film), low = try felt(.camera, "low"), high = try felt(.camera, "high"), near = try felt(.camera, "near"), far = try felt(.camera, "far")
            #expect(low[.strength] > 0.55 && low[.strength] > high[.strength] + 0.25, "\(id) \(part): from below \(low[.strength]), from above \(high[.strength])")
            #expect(high[.strength] < 0.4, "\(id) \(part): from above \(high[.strength])")
            #expect(near[.nearness] > 0.8 && far[.nearness] < 0.4, "\(id) \(part): near \(near[.nearness]), far \(far[.nearness])")
            let tilted = try felt(.camera, "tilted"), fast = try felt(.cuts, "fast")
            #expect(tilted[.unease] > film[.unease] + 0.2 && fast[.unease] > film[.unease] + 0.1, "\(id) \(part): the film \(film[.unease]), tilted \(tilted[.unease]), cut all the time \(fast[.unease])")
            let front = try felt(.light, "front"), side = try felt(.light, "side"), below = try felt(.light, "below"), behind = try felt(.light, "behind")
            #expect(front[.secret] < side[.secret] && side[.secret] < behind[.secret], "\(id) \(part): \(front[.secret]), \(side[.secret]), \(behind[.secret])")
            #expect(below[.unease] > front[.unease] + 0.3)
            for needle in Impression.Needle.allCases { for one in [film, low, high, near, far, front, side, below, behind] { #expect((0 ... 1).contains(one[needle])) } }
        }
    }

    // MARK: The director

    @Test("The director asks for something that the film does not do already, and there is always more than one way to it", arguments: all)
    func wishes(_ id: String) throws {
        let inside = try Self.open(id), troupe = try Self.troupe(inside), asked = inside.questions(played: troupe)
        #expect(asked.count >= 3 && Set(asked.map(\.id)).count == asked.count, "\(id) asks for \(asked.map(\.id))")
        // A film has its own wishes, out of its own story, and all of them are asked.
        if inside.story.source != nil { #expect(asked == InsideWish.of(inside.work.script) && asked.count == 4) }
        for wish in asked {
            let ways = inside.ways(to: wish, played: troupe, pairs: true)
            #expect(!ways.isMetByFilm && ways.isMetByRecipe, "\(id) \(wish.id): by the film \(ways.isMetByFilm), by whoever knows how \(ways.isMetByRecipe)")
            #expect(ways.single.count + ways.double.count >= 2, "\(id) \(wish.id) has only \(ways.single.count) and \(ways.double.count) ways")
            #expect(inside.parts.contains(wish.about) && wish.ask.said(in: .persian) != wish.ask, "\(wish.id) in Persian")
            #expect(inside.solution(to: wish).changed.count <= 2)
        }
    }

    // MARK: The film

    @Test("Where the camera of the film stood there is something to learn, and the picture shows it", arguments: films)
    func places(_ id: String) throws {
        let inside = try Self.open(id), range = inside.work.range, places = inside.places
        #expect(places.count >= 2 && Set(places.map(\.id)).count == places.count, "\(id) has \(places.count) places")
        for place in places {
            #expect(!place.visits.isEmpty && place.name.said(in: .persian) != place.name, "\(place.name)")
            for visit in place.visits {
                #expect(range.contains(visit.from) && visit.to > visit.from + 0.3 && visit.to <= range.upperBound + 0.01 && visit.why.said(in: .persian) != visit.why)
                // From there one sees the piece of the film that the words are about.
                let shot = try #require(inside.work.cut(at: (visit.from + visit.to) / 2).flatMap { inside.work.shot($0.shot) })
                #expect(simd_distance(shot.take.camera(at: visit.from).position, place.eye) < 1.3, "\(id): \(place.name) is not where the film is at \(visit.from)")
            }
        }
    }

    @Test("Nobody has their head in a wall while they play", arguments: all)
    func walls(_ id: String) throws {
        let bench = try Self.openBench(), (call, work, play) = try bench.scene(id), floor = try Ground(bench.content.built(work.state.set), struck: ["web", "small webs"], cell: 0.04)  // Count Dracula goes through a web
        for time in stride(from: 0.0, to: play.duration, by: 0.5) {
            for (part, body) in call.people(work.state, call.poses(work.state, play, at: time)) {
                let head = body.eyes - body.facing * 0.08, room = floor.view(at: SIMD2(head.x, head.z))
                // The Director beats his against the wall, until somebody comes in.
                let isBeating = id == "subject1" && part == "a" && time < 8
                #expect(room > (isBeating ? 0.015 : 0.07), "\(id): \(part) has \(room) m for the head after \(time) s, at \(head)")
            }
        }
    }

    // MARK: Hands

    /// Somebody who has just walked in. They stand still, and do nothing but touch the desk.
    private struct Visitor {
        var day: SetDay
        var lines: [String] = []
        var verdict: FloorVerdict?
        /// Where their eye looks. The game may turn it, and so may they.
        var yaw: Float = 0
        var pitch: Float = 0
        var game: InsideGame? { day.game as? InsideGame }

        init(_ id: String) throws {
            day = try InsideTests.openBench().day(id, cast: "theo")
            day.begin(with: FloorTask.inside.id)
            wait(0.5)
        }

        mutating func wait(_ seconds: Double) {
            for _ in 0 ..< Int((seconds * 30).rounded()) {
                for thing in day.step(1 / 30, lead: .init(), yaw: yaw, pitch: pitch) {
                    if case let .look(to, up) = thing { (yaw, pitch) = (to, up) }
                    if case let .speech(_, text, _, _) = thing { lines.append(text) }
                    if case let .verdict(verdict, _) = thing { self.verdict = verdict }
                }
            }
        }

        mutating func pick(_ ids: String..., wait seconds: Double = 1.6) {
            for id in ids { day.act(.pick(id)) }
            wait(seconds)
        }
    }

    // MARK: Taken home

    /// What somebody might have made: one thing changed, or several of them at once.
    private static func versions(_ inside: InsideScene) -> [Version] {
        var near = version(.camera, "near"), tall = version(.camera, "low", about: inside.parts.last), slow = version(.lens, "long")
        near[.light] = "side"
        tall[.hour] = "night"
        slow[.cuts] = "speaker"
        let all = [near, tall, slow, version(.camera, "shoulder"), version(.camera, "eyes"), version(.lens, "wide"), version(.cuts, "fast"), version(.cuts, "never"), version(.light, "below"), Version(about: "a")] + ["push", "vertigo", "circle", "hand", "whip"].map { version(.move, $0) }
        return all.filter { one in Variation.Station.allCases.allSatisfy { inside.variation($0, one[$0]) != nil } }
    }

    @Test("A version that somebody takes home shows what they saw on the set, from the first word to the last", arguments: all)
    func keeping(_ id: String) throws {
        let inside = try Self.open(id), troupe = try Self.troupe(inside), moments = try Self.moments(inside, 24), range = inside.work.range
        for version in Self.versions(inside) {
            let name = "\(id), \(version.changed.map { "\($0.rawValue).\(version[$0])" }.joined(separator: " and ")) \(version.about ?? "")", work = inside.kept(Keepsake(version: version), troupe: troupe)
            #expect(work.cuts.first?.time == range.lowerBound && work.cuts.allSatisfy { work.shot($0.shot) != nil && range.contains($0.time) } && zip(work.cuts, work.cuts.dropFirst()).allSatisfy { $0.time < $1.time }, "\(name): the cuts are out of order")
            #expect(work.shots.count >= inside.work.shots.count && work.performance == inside.work.performance && Set(work.shots.map(\.id)).count == work.shots.count, "\(name): something of the film is gone")
            #expect((work.state.lights != inside.work.state.lights) == (version[.light] != Version.film || version[.hour] != Version.film), "\(name): the lamps")
            var same = 0, lost: [String] = []
            for (time, people) in moments {
                let part = inside.subject(version, at: time), wanted = inside.setup(version, at: time, people: people).camera, shot = try #require(work.cut(at: time).flatMap { work.shot($0.shot) }), got = shot.take.camera(at: time)
                let there = people[part]?.framed(by: wanted), here = people[part]?.framed(by: got)
                // Between two places that are equally good the camera on the set may waver. The one at home stays where it is, as long as the head has its size.
                let isAsLarge = there.map { there in here.map { (0.55 ... 1.8).contains($0.headHeight / max(there.headHeight, 1e-4)) } ?? false } ?? false
                if isAsLarge || simd_distance(wanted.position, got.position) < 0.3 && abs(wanted.focalLength / got.focalLength - 1) < 0.12 { same += 1 }
                // Whoever was in the picture there is in it at home as well.
                if let there, (0.05 ... 0.95).contains(there.eyes.x), (0.05 ... 0.95).contains(there.eyes.y) {
                    guard let here, (0 ... 1).contains(here.eyes.x), (0 ... 1).contains(here.eyes.y) else { lost.append(String(format: "%.1f", time)); continue }
                }
            }
            // When the picture changes all the time, nobody can say which one it was.
            #expect(same >= (version[.cuts] == "fast" ? 12 : 19), "\(name): only \(same) of 24 pictures are what they were on the set")
            #expect(lost.count <= 2, "\(name): \(lost.count) of 24 pictures have lost them, at \(lost)")
            // A picture may jump when somebody has walked right before the lens, and not all the time.
            let jumps = zip(work.cuts, work.cuts.dropFirst().map(\.time) + [range.upperBound]).reduce(0) { sum, piece in
                guard let take = work.shot(piece.0.shot)?.take else { return sum }
                return sum + stride(from: piece.0.time + 0.1, to: piece.1 - 0.1, by: 1.0 / 30).count { simd_distance(take.camera(at: $0).position, take.camera(at: $0 + 1.0 / 30).position) > 0.3 }
            }
            #expect(Double(jumps) <= 1 + (range.upperBound - range.lowerBound) / 15, "\(name): the picture jumps \(jumps) times without a cut")
            let film = FilmProject(Keepsake(version: version), work, story: inside.story, title: "Mine") { try? Self.openBench().content.manifest($0) }
            #expect(film.scenes.contains(work) && film.title == "Mine" && film.done == version.jobs && !film.isUntouched, "\(name): the film has something else in it")
            #expect(film.tongue == work.tongue ?? .english, "\(name): they speak another language")
        }
    }

    @Test("Whoever touches the desk sees it at once, the film is one press away, and in the end all is as it was")
    func desk() throws {
        var me = try Visitor("subject1")
        let eyes = try #require(me.day.world.people["b"]?.eyes), before = try (camera: me.day.world.camera, look: #require(me.day.world.look))
        #expect(me.game?.board.isRunning == true && me.game?.board.open == nil && me.game?.board.changed.isEmpty == true && me.day.world.isFeedWanted)
        // From here on everybody knows what is wanted, and nobody says anything any more.
        for _ in 0 ..< 30 where me.game?.board.isHeard == false || me.day.world.isPerforming { me.wait(1) }
        // A station opens and closes with the same key.
        me.pick("station.camera", wait: 0.1)
        #expect(me.game?.board.open == .camera && me.game?.board.ways.count ?? 0 > 5 && me.game?.board.way?.isFilm == true)
        me.pick("reel.pause", "about.b", "way.camera.low")
        #expect(me.day.world.camera.position.y < eyes.y - 0.3 && me.game?.board.changed == [.camera] && me.game?.board.about == "b")
        #expect((me.day.world.gauges.first { $0.id == "strength" }?.value ?? 0) > 0.55)
        me.pick("compare")
        #expect(me.game?.board.isComparing == true && me.game?.board.way?.isFilm == true && me.game?.version[.camera] == "low")
        #expect(simd_distance(me.day.world.camera.position, before.camera.position) < 0.4, "The film is not back: \(me.day.world.camera.position) and \(before.camera.position)")
        me.pick("compare")
        #expect(me.game?.board.isComparing == false && me.day.world.camera.position.y < eyes.y - 0.3)
        // Colours are those of the picture, and only when somebody wants it those of the whole set.
        me.pick("way.print.meadow")
        #expect(me.day.world.look?.grade.look == "meadow" && me.day.world.look?.isEverywhere == false && me.game?.board.note != nil)
        me.pick("everywhere")
        #expect(me.day.world.look?.isEverywhere == true)
        let noon = me.day.world.lamps
        me.pick("way.light.below")
        #expect(me.day.world.lamps != noon && me.day.world.lamps.contains { $0.id.hasPrefix(InsideScene.key) && $0.position.y < eyes.y })
        // Nothing that is not on the desk does anything.
        let now = me.game?.version
        me.pick("way.light.nowhere", "way.nothing.film", "station.nothing", "nothing", wait: 0.2)
        #expect(me.game?.version == now)
        me.pick("reset")
        #expect(me.game?.version.isFilm == true && me.game?.version.about == nil && me.day.world.look?.grade == before.look.grade)
        me.day.stopTask()
        #expect(me.day.world.living == nil && me.day.world.look == nil && me.day.world.unseen.isEmpty && !me.day.world.isCameraHidden && me.day.world.tape.isEmpty && me.day.world.gauges.isEmpty)
    }

    @Test("Whoever opens the desk sees the scene, and nobody takes the eye out of their hand", arguments: films)
    func glancing(_ id: String) throws {
        var me = try Visitor(id)
        /// How far from the middle of the picture somebody's face is, in radians.
        func off(_ part: String) throws -> Float {
            let eye = Companion.place(behind: me.day.world.place, yaw: me.yaw, ground: me.day.world.floor.ground), to = try #require(me.day.world.people[part]).eyes
            return abs(Walker.difference(me.yaw, atan2(eye.x - to.x, eye.y - to.z)))
        }
        let usual = me.yaw
        // They have looked round, and now they open something.
        me.yaw = usual + 1.4
        me.wait(0.2)
        #expect(me.yaw == usual + 1.4, "\(id): the eye turns although nobody has touched the desk")
        me.pick("station.light", wait: 1.5)
        let game = try #require(me.game), about = try game.scene.subject(game.version, at: #require(me.day.world.living).time), gap = try off(about)
        #expect(gap < 0.4, "\(id): the face of \(about) is \(gap) away from the middle")
        // From one station to the next it stays where it is, and whoever turns it has it.
        me.yaw = usual - 1.4
        me.pick("station.camera", wait: 0.5)
        #expect(me.yaw == usual - 1.4)
        me.pick("station.camera", "station.lens", wait: 0.1)
        me.yaw += 0.3
        let mine = me.yaw
        me.wait(1)
        #expect(me.yaw == mine)
    }

    @Test("The scene is played round whoever walks in it: it stops, goes slowly, goes back and begins again")
    func tape() throws {
        var me = try Visitor("thousand1")
        func share() throws -> Double { try #require(me.day.world.living).share }
        let long = try #require(me.day.world.living).length, first = try share()
        me.wait(1)
        #expect(try share() >= first)
        me.pick("reel.at.0.5", "reel.pause", wait: 0.2)
        let still = try share(), stood = me.day.world.people["a"]?.eyes
        me.wait(1)
        let later = try share()
        #expect(abs(later - still) < 0.001 && abs(still - 0.5) < 0.05 && me.day.world.people["a"]?.eyes == stood)
        me.pick("reel.pause", wait: 0.2)
        // The director may be speaking right now, and as long as that takes everybody holds their breath.
        me.day.change { $0.stopPerforming() }
        let before = try share()
        me.wait(2)
        let usual = try share() - before
        me.pick("reel.slow", wait: 0.1)
        me.day.change { $0.stopPerforming() }
        let begun = try share()
        me.wait(2)
        let slow = try share() - begun
        #expect(abs(usual * long - 2) < 0.3 && abs(slow * long - 2.0 / 3) < 0.2, "\(usual * long) s, and slowly \(slow * long) s")
        me.pick("reel.slow", "reel.at.0.99", wait: 0.1)
        for _ in 0 ..< 12 where me.day.world.living?.rounds == 0 { me.day.change { $0.stopPerforming() }; me.wait(1) }
        #expect(me.day.world.living?.rounds == 1)
    }

    @Test("From a cross on the floor one sees the film as it was, and reads why", arguments: ["subject1", "uniform1", "ring1"])
    func visiting(_ id: String) throws {
        var me = try Visitor(id)
        #expect(me.day.world.tape.count >= 2 && me.day.world.tape.allSatisfy { $0.shape == .cross })
        let crosses = me.day.world.tape
        for (i, a) in crosses.enumerated() { for b in crosses[(i + 1)...] { #expect(simd_distance(a.place, b.place) > 0.7, "\(a.id) and \(b.id)") } }
        me.pick("way.camera.low")
        let cross = try #require(crosses.first)
        me.day.change { $0.floor.put(FloorWorld.player, at: cross.place, facing: cross.facing) }
        me.wait(0.4)
        #expect(me.day.prompt?.id == cross.id)
        me.day.act(.use)
        me.wait(0.8)
        // Through the glass there is the film, whatever lies on the desk.
        let board = try #require(me.game?.board), place = try #require(me.game?.scene.places[Int(cross.id.dropFirst("place.".count)) ?? 0])
        #expect(me.day.world.isInFinder && board.isVisiting && board.found == 1 && board.card?.text == place.visits[0].why.said && board.open == nil)
        #expect(simd_distance(me.day.world.camera.position, place.eye) < 1.3)
        #expect(me.day.world.tape.first { $0.id == cross.id }?.colour == "green")
        #expect(me.day.prompt?.id == "place.leave")
        me.day.act(.use)
        me.wait(0.4)
        #expect(!me.day.world.isInFinder && me.game?.board.isVisiting == false && me.game?.version[.camera] == "low")
    }

    @Test("A director is content with what somebody feels, and hears nothing about how it was done")
    func showing() throws {
        var me = try Visitor("subject1")
        let asked = try #require(me.game).wishes
        #expect(asked.first?.kind == .lonely && me.game?.board.wish == 1 && me.game?.board.isHeard == false)
        // Whoever cannot wait gets the wish when they touch something.
        me.pick("station.camera", wait: 1)
        for _ in 0 ..< 40 where me.day.world.hint != asked[0].ask.said { me.wait(1) }
        #expect(me.game?.board.isHeard == true && me.lines.contains(asked[0].ask.said) && me.day.world.hint == asked[0].ask.said)
        me.pick("show", wait: 12)
        #expect(me.game?.board.wish == 1 && me.lines.contains { $0.hasPrefix("Not yet.") }, "\(me.lines)")
        me.pick("way.camera.far", "about.a", "show", wait: 14)
        #expect(me.game?.board.wish == 2, "\(me.lines)")
        // One can let a wish be, and at any time say that it is enough.
        for wish in 2 ... 4 {
            for _ in 0 ..< 20 where me.game?.board.isHeard == false { me.wait(1) }
            me.pick("skip", wait: 1)
            #expect(me.game?.board.wish == (wish == 4 ? nil : wish + 1))
        }
        for _ in 0 ..< 20 where me.game?.board.isHeard == false { me.wait(1) }
        me.pick("enough", wait: 0.5)
        let verdict = try #require(me.verdict)
        #expect(me.day.game == nil && verdict.score < 60 && verdict.by == "frank")
    }

    /// Taps on the face of somebody who works there, from the other end of the room or right before them.
    private func speak(to person: String, _ me: inout Visitor) {
        me.day.act(.talk(person))
        for _ in 0 ..< 60 where me.day.talk == nil { me.wait(0.5) }
        #expect(me.day.talk == person && me.day.world.choices.last?.id == "bye" && me.day.world.distance(to: person) < 1.9, "\(person) does not talk, \(me.day.world.distance(to: person)) m away")
    }

    @Test("Whoever talks to somebody in the middle of a scene gets an answer to every question, and has the desk back afterwards", arguments: CrewMember.all.map(\.id))
    func talking(_ person: String) throws {
        var me = try Visitor("subject1")
        me.wait(14)
        #expect(me.game?.board.isHeard == true)
        me.pick("station.light", "way.light.side", wait: 0.5)
        let board = try #require(me.game?.board), silent = me.lines.count
        speak(to: person, &me)
        for _ in 0 ..< 20 where me.lines.count == silent { me.wait(0.3) }
        #expect(me.lines.count == silent + 1, "\(person) does not greet anybody")
        // Nobody can listen to two people at once, so the scene waits, and so does whoever has the wishes.
        let still = try #require(me.day.world.living).share, said = me.lines.count
        me.wait(2)
        #expect(try #require(me.day.world.living).share == still, "The scene goes on while \(person) talks")
        #expect(me.lines.count == said)
        if let tip = me.day.world.choices.firstIndex(where: { $0.id == "tip" }) {
            for _ in 0 ..< 3 {
                let before = me.lines.count
                me.day.act(.choose(tip))
                me.wait(1)
                #expect(me.lines.count == before + 1 && me.day.talk == person && me.day.world.choices.count > tip, "\(person) says nothing")
            }
        }
        me.day.act(.choose(me.day.world.choices.count - 1))
        me.wait(1)
        #expect(me.day.talk == nil && me.day.world.choices.isEmpty && me.game?.board.open == board.open && me.game?.board.wish == board.wish && me.game?.version[.light] == "side")
        // And everything on the desk works as before.
        me.pick("way.light.below", "station.camera", "way.camera.low", wait: 0.5)
        #expect(me.game?.version[.light] == "below" && me.game?.version[.camera] == "low" && me.game?.board.open == .camera)
        #expect(try #require(me.day.world.living).share != still, "The scene does not go on")
    }

    @Test("Whoever asks for another job in the middle of a scene has it at once", arguments: FloorTask.ready.filter { $0 != .inside }.map(\.id))
    func otherJobs(_ id: String) throws {
        var me = try Visitor("uniform1")
        me.wait(14)
        me.pick("station.camera", "way.camera.low", "way.print.meadow", "everywhere", wait: 0.5)
        let task = try #require(FloorTask.named(id))
        speak(to: task.giver, &me)
        let i = try #require(me.day.world.choices.firstIndex { $0.id == "task.\(id)" }, "\(task.giver) does not offer \(id): \(me.day.world.choices.map(\.id))")
        me.day.act(.choose(i))
        me.wait(3)
        #expect(me.day.game?.task == task && me.day.talk == nil && me.day.world.tape.allSatisfy { !$0.id.hasPrefix("place.") })
        // Whoever looks for the shot of the film has a scene of their own standing before them. Everybody else begins on an empty set.
        if id == "set.finder" { #expect(me.day.world.living?.isRunning == false) } else { #expect(me.day.world.living == nil && me.day.world.look == nil) }
        #expect(!me.day.world.title.isEmpty || !me.day.world.choices.isEmpty || me.day.world.isPerforming || me.day.world.goal != nil, "\(id) begins, and nobody says what there is to do")
    }

    @Test("There is always a next step: watch, begin where somebody says, choose, and show it when the needle is in the green")
    func steps() throws {
        var me = try Visitor("subject1")
        let asked = try #require(me.game).wishes
        #expect(asked.map(\.kind).prefix(2) == [.lonely, .strong])
        #expect(me.game?.board.step == .watch && me.game?.board.help == nil && me.game?.board.wished == nil)
        // Nobody asks for anything as long as somebody learns to walk.
        me.day.change { $0.isTaught = true }
        me.wait(25)
        #expect(me.game?.board.isHeard == false && me.game?.board.step == .watch)
        me.day.change { $0.isTaught = false }
        me.wait(3)
        // The first question shows where to begin, and the picture stays with whoever it is about.
        #expect(me.game?.board.isHeard == true && me.game?.board.step == .begin(.camera) && me.game?.board.wished == "a" && me.game?.board.about == "a")
        me.pick("station.camera")
        #expect(me.game?.board.step == .choose)
        me.pick("way.camera.low")
        #expect(me.game?.board.step == .show(isThere: false))
        me.pick("close")
        #expect(me.game?.board.step == .begin(.camera))
        me.pick("way.camera.far")
        #expect(me.game?.board.step == .show(isThere: true), "\(me.day.world.gauges)")
        me.pick("show")
        #expect(me.game?.board.wish == 2 && me.game?.board.step == .watch && me.game?.board.open == nil && me.game?.version[.camera] == "far")
        // The next one begins with the film again, and asks for the way itself.
        for _ in 0 ..< 20 where me.game?.board.isHeard == false { me.wait(1) }
        #expect(me.game?.version.isFilm == true && me.game?.board.about == asked[1].about && me.game?.board.step == .think && me.game?.board.help == nil)
        for _ in 0 ..< 20 where me.day.world.isPerforming { me.wait(1) }
        let count = me.lines.count
        me.pick("tip")
        #expect(me.lines.count == count + 1 && me.lines.last == asked[1].kind.tip.said && me.game?.board.step == .begin(.camera))
        // When all is done there are the crosses, and then there is only the way out.
        for wish in 2 ... 4 {
            for _ in 0 ..< 20 where me.game?.board.isHeard == false { me.wait(1) }
            #expect(me.game?.board.wish == wish)
            me.pick("skip", wait: 1)
        }
        for _ in 0 ..< 20 where me.game?.board.isHeard == false { me.wait(1) }
        #expect(me.game?.board.wish == nil && me.game?.board.step == .walk)
        for step in [InsideStep.watch, .begin(.hour), .think, .choose, .show(isThere: true), .show(isThere: false), .show(isThere: nil), .walk, .leave] { #expect(step.words.count > 8) }
    }

    @Test("What the needles say in the picture is what the director says", arguments: films)
    func agreeing(_ id: String) throws {
        let inside = try Self.open(id), troupe = try Self.troupe(inside)
        for wish in inside.questions(played: troupe) where !wish.kind.targets.isEmpty {
            /// For how many of twelve moments the needles stand in the green.
            func green(_ version: Version) throws -> Int {
                let settled = inside.settled(version)
                return try Self.moments(inside, 12).count { moment in
                    let felt = inside.impression(inside.setup(version, at: moment.time, people: moment.people), settled, people: moment.people, about: wish.about)
                    return wish.kind.targets.allSatisfy { $1.contains(felt[$0]) }
                }
            }
            let right = [inside.solution(to: wish)] + inside.ways(to: wish, played: troupe).single
            for version in right {
                let count = try green(version)
                #expect(count > 6, "\(id) \(wish.id) with \(version.changed.map { "\($0) \(version[$0])" }) is right, and in the green for \(count) of 12 moments")
            }
            for station in [Variation.Station.camera, .light, .lens, .hour] {
                // What a lamp in somebody's hand does is decided by where they stand, so it is on no list of answers.
                for way in inside.variations(station).dropFirst() where way.way != Variation.hand {
                    let version = Self.version(station, way.way, about: wish.about), count = try green(version)
                    if !right.contains(version) { #expect(count < 9, "\(id) \(wish.id) with \(way.id) is wrong, and in the green for \(count) of 12 moments") }
                }
            }
        }
    }

    @Test("Whoever has changed everything is led back, one hand after the other")
    func lostOne() throws {
        var me = try Visitor("subject1")
        let wanted = try Self.open("subject1").solution(to: #require(me.game).wishes[0])
        for _ in 0 ..< 30 where me.game?.board.isHeard != true { me.wait(1) }
        for way in ["light.front", "camera.low", "lens.wide", "hour.morning", "cuts.never"] { me.pick("way.\(way)") }
        me.pick("close")
        // First what is needed, and then whatever stands in the way.
        var led: [Variation.Station] = []
        for _ in 0 ..< 8 {
            guard case let .begin(station)? = me.game?.board.step else { break }
            #expect(me.game?.version[station] != wanted[station], "\(station) is as it should be")
            led.append(station)
            me.pick("way.\(station.rawValue).\(wanted[station])")
            me.pick("close")
        }
        #expect(led.first == .camera && led.count > 1, "led to \(led)")
        #expect(me.game?.board.step == .show(isThere: true), "led to \(led), and then \(String(describing: me.game?.board.step))")
        // What the desk calls right is right for the director as well.
        me.pick("show")
        #expect(me.game?.board.wish == 2)
    }

    @Test("In a silent film one hears what its cards say, and in every other one what is said")
    func words() throws {
        for id in ["subject1", "ring1"] {
            var me = try Visitor(id), heard: Set<String> = []
            let lines = try Set(#require(me.day.film.performance).lines.map(\.line.text))
            for _ in 0 ..< 40 {
                me.day.change { $0.stopPerforming() }
                me.wait(0.5)
                if let one = me.day.overheard { heard.insert(one.words); #expect(["a", "b"].contains(one.part)) }
            }
            #expect(!heard.isEmpty && heard.isSubset(of: lines), "\(id): \(heard.subtracting(lines))")
        }
    }

    // MARK: Keys

    @Test("Keys and a controller reach everything that lies on the desk")
    func keys() {
        var board = InsideBoard()
        #expect(board.pick(at: 0) == nil && board.pick(.next) == nil && board.pick(.compare) == nil)
        board.stations = [.light, .camera, .cuts]
        #expect(board.pick(at: 1) == "station.camera" && board.pick(at: 3) == nil)
        // With nothing open, sideways opens the first or the last, and so does down.
        #expect(board.pick(.next) == "station.light" && board.pick(.back) == "station.cuts" && board.pick(.down) == "station.light")
        (board.open, board.changed) = (.cuts, [.camera])
        #expect(board.pick(.next) == "station.light" && board.pick(.back) == "station.camera")
        #expect(board.pick(.compare) == "compare" && board.pick(.pause) == "reel.pause")
        // Nobody shows anything as long as nobody has asked, and when all is done there is only the way out.
        (board.wish, board.isHeard) = (1, false)
        #expect(board.pick(.show) == nil)
        board.isHeard = true
        #expect(board.pick(.show) == "show")
        board.wish = nil
        #expect(board.pick(.show) == "enough")
    }

    @Test("Up and down go through the ways of a station, round and round")
    func ways() throws {
        var me = try Visitor("subject1")
        me.pick("station.lens", wait: 0.1)
        for way in ["lens.wide", "lens.long", "lens.film"] {
            let next = try #require(me.game?.board.pick(.down))
            #expect(next == "way.\(way)")
            me.pick(next, wait: 0.1)
        }
        #expect(me.game?.board.pick(.up) == "way.lens.long" && me.game?.board.pick(at: 1) == "way.lens.wide" && me.game?.board.pick(at: 3) == nil)
    }

    // MARK: Which scene

    @Test("Into a real film everybody wants to walk first, and there is always a next one")
    func order() {
        for story in Story.all {
            let offered = FloorTask.offered(in: story)
            #expect(Set(offered.map(\.id)) == Set(FloorTask.ready.map(\.id)) && offered.count == FloorTask.ready.count)
            #expect((offered.first == FloorTask.inside) == (story.source != nil))
        }
        var progress = Progress(), seen: [String] = [], here: String?
        for _ in Self.films {
            let next = progress.nextInside(after: here)
            #expect(next.id != here && !seen.contains(next.id))
            _ = progress.record("\(FloorTask.inside.id).\(next.id)", score: 90)
            seen.append(next.id)
            here = next.id
        }
        #expect(Set(seen) == Set(Self.films))
        // When all of them are done, it is the turn of whichever went worst.
        var again = Progress()
        for id in Self.films { _ = again.record("\(FloorTask.inside.id).\(id)", score: id == "ring1" ? 71 : 90) }
        #expect(again.nextInside().id == "ring1" && again.nextInside(after: "ring1").id != "ring1")
    }

    @Test("The film and somebody's own version lie beside each other at the same moment", arguments: films)
    func beside(_ id: String) throws {
        let scene = try Self.open(id), troupe = try Self.troupe(scene)
        var mine = Version()
        (mine[.light], mine[.camera], mine[.acting]) = ("below", "low", "bigger")
        let pair = try #require(Beside(scene, troupe, Keepsake(version: mine)))
        // Nobody lights against the sun, so in a sunny place another hour comes along with the lamp, and that is said too.
        #expect(pair.changes.map(\.station) == (scene.isSunny ? [Variation.Station.light, .camera, .hour, .acting] : [.light, .camera, .acting]))
        var lines = 0
        for share in [0, 0.2, 0.5, 0.8, 1] {
            let film = try #require(pair.side(isMine: false, at: share)), other = try #require(pair.side(isMine: true, at: share))
            #expect(film.time == other.time)
            #expect(film.setup.state.lights != other.setup.state.lights && film.setup.camera != other.setup.camera && film.play != other.play)
            #expect(film.setup.grade == other.setup.grade && film.setup.state.actors.count == other.setup.state.actors.count)
            lines += Beside.shifts(film, other).count
        }
        #expect(lines >= 3, "Nobody hears what a light from below does")
        // Whoever looks out of somebody's eyes does not see them.
        mine = Version()
        mine[.camera] = "eyes"
        let eyes = try #require(Beside(scene, troupe, Keepsake(version: mine))?.side(isMine: true, at: 0.5))
        if scene.parts.count > 1 { #expect(eyes.setup.state.actors.filter { scene.parts.contains($0.id) }.count == 1) }
    }

    @Test("A version of a scene can be written down")
    func writing() throws {
        var version = Version(about: "b")
        #expect(version.isFilm && version.changed.isEmpty)
        (version[.light], version[.hour], version[.camera]) = ("below", "night", "low")
        #expect(version.changed == [.light, .camera, .hour] && !version.isFilm)
        #expect(try JSONDecoder().decode(Version.self, from: JSONEncoder().encode(version)) == version)
        version[.light] = Version.film
        #expect(version.changed == [.camera, .hour])
    }
}
