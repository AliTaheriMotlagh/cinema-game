import Foundation
import StageModel
import StudioCore
import Testing

/// The days, played by people of very different talent.
enum Player {
    static func cast(_ floor: FloorLesson) -> [String: String] { ScriptScene.defaultCast[floor.scene] ?? [:] }

    /// Answers whatever is waiting. `isWise` picks the known good answer, otherwise the worst one.
    static func answer(_ day: inout ShootingDay, isWise: Bool = true) {
        while case let .trouble(trouble) = day.phase {
            let worst = trouble.answers.indices.max { trouble.answers[$0].minutes < trouble.answers[$1].minutes && !trouble.answers[$1].isWise } ?? 0
            day.answer(isWise ? day.lesson.solution.answers[trouble.id] ?? 0 : trouble.answers[worst].isWise ? trouble.answers.firstIndex { !$0.isWise } ?? 0 : worst)
        }
    }

    /// Gives the notes two at a time to each actor, and rehearses in between.
    static func direct(_ day: inout ShootingDay, to reading: Reading) {
        while !day.isOver {
            let left = day.script.beats.indices.filter { day.reading[$0] != reading[$0] }
            guard !left.isEmpty else { return }
            for part in day.players.keys.sorted() {
                for beat in left.filter({ day.script.beats[$0].part == part }).prefix(ShootingDay.notesAtOnce) {
                    day.note(beat, reading[beat])
                    answer(&day)
                }
            }
            day.rehearse()
            answer(&day)
        }
    }

    /// Shoots an angle until a clean take is printed, cutting as soon as something goes wrong.
    static func shoot(_ day: inout ShootingDay, _ angle: AutoCrew.Angle, watches: Bool = true) {
        day.place(angle)
        answer(&day, isWise: watches)
        while !day.isOver, day.prints[angle].map(day.isMatching) != true {
            guard let take = day.roll() else { return }
            if watches, take.fault != nil { day.cut(at: take.faultAt + 0.05) } else {
                day.cut(at: 1)
                day.judge(isPrinted: true)
            }
            answer(&day, isWise: watches)
        }
    }

    /// A good director's day.
    static func play(_ floor: FloorLesson, seed: UInt64) -> ShootingDay {
        var day = ShootingDay(lesson: floor, cast: cast(floor), seed: seed)
        direct(&day, to: floor.solution.reading)
        for angle in floor.solution.order { shoot(&day, angle) }
        day.wrap()
        return day
    }
}

@Suite("The shooting day") struct ShootingDayTests {
    static let days: [(id: String, floor: FloorLesson)] = Curriculum.all.compactMap { lesson in
        if case let .floor(floor) = lesson.activity { (lesson.id, floor) } else { nil }
    }

    static func floor(_ id: String) throws -> FloorLesson { try #require(days.first { $0.id == id }).floor }

    @Test("A good day ends well, whatever goes wrong", arguments: days.map(\.id))
    func winnable(id: String) throws {
        let floor = try Self.floor(id)
        for seed in 0 ..< 200 as Range<UInt64> {
            let day = Player.play(floor, seed: seed)
            #expect(day.score >= 85, "\(id), seed \(seed): \(day.score), \(day.minute) of \(day.minutes) minutes, \(day.marks)")
            #expect(day.lesson.needs.allSatisfy { angle in day.usable.contains { $0.angle == angle } })
        }
    }

    @Test("The actors arrive with something that is not the scene", arguments: days.map(\.id))
    func arrival(id: String) throws {
        let floor = try Self.floor(id)
        let met = floor.aims.filter { $0.isMet(floor.arrival, in: floor.script) }
        #expect(met.count <= 1, "\(met.map(\.text))")
        #expect(floor.aims.allSatisfy { $0.isMet(floor.solution.reading, in: floor.script) }, "\(floor.aims.filter { !$0.isMet(floor.solution.reading, in: floor.script) }.map(\.text))")
    }

    @Test("Filming what they brought is not enough", arguments: days.map(\.id))
    func undirected(id: String) throws {
        let floor = try Self.floor(id)
        for seed in 0 ..< 40 as Range<UInt64> {
            var day = ShootingDay(lesson: floor, cast: Player.cast(floor), seed: seed)
            for angle in floor.solution.order { Player.shoot(&day, angle) }
            day.wrap()
            #expect(day.score < Scoring.pass, "\(id): \(day.score)")
        }
    }

    @Test("A day without a print is a day without a film", arguments: days.map(\.id))
    func nothing(id: String) throws {
        let floor = try Self.floor(id)
        var day = ShootingDay(lesson: floor, cast: Player.cast(floor), seed: 1)
        Player.direct(&day, to: floor.solution.reading)
        day.wrap()
        #expect(day.score == 0 && day.notes.count == 1 && !day.notes[0].isGood)
    }

    @Test("Printing everything without looking costs you")
    func blind() {
        for (id, floor) in Self.days {
            let good = (0 ..< 60 as Range<UInt64>).map { Player.play(floor, seed: $0).score }
            let blind = (0 ..< 60 as Range<UInt64>).map { seed -> Int in
                var day = ShootingDay(lesson: floor, cast: Player.cast(floor), seed: seed)
                Player.direct(&day, to: floor.solution.reading)
                for angle in floor.solution.order { Player.shoot(&day, angle, watches: false) }
                day.wrap()
                return day.score
            }
            let careless: Int = blind.reduce(0, +) / 60, careful: Int = good.reduce(0, +) / 60
            #expect(careless < careful - 4, "\(id): \(careless) against \(careful)")
        }
    }

    @Test("A note after a print leaves that print behind")
    func continuity() throws {
        let floor = try Self.floor("di.day.turn")
        var day = ShootingDay(lesson: floor, cast: Player.cast(floor), seed: 3)
        Player.shoot(&day, .master)
        #expect(day.usable.count == 1)
        day.note(0, .init(verb: .determined))
        #expect(day.usable.isEmpty && day.prints.count == 1)
        day.note(0, floor.arrival[0])
        #expect(day.usable.count == 1)
    }

    @Test("More than two notes at once is worse than two")
    func crowding() throws {
        let floor = try Self.floor("di.day.turn")
        var day = ShootingDay(lesson: floor, cast: Player.cast(floor), seed: 3)
        day.note(0, .init(verb: .determined))
        day.note(2, .init(verb: .nervous))
        let two = try #require(day.players["a"])
        #expect(!two.isCrowded && day.minute == 4)
        // Changing a note they have not tried yet is free.
        day.note(2, .init(verb: .suspicious))
        #expect(day.minute == 4 && day.players["a"]?.carrying == 2)
        day.note(6, .init(verb: .nervous))
        let three = try #require(day.players["a"])
        #expect(three.isCrowded && three.quality < two.quality)
        day.rehearse()
        let after = try #require(day.players["a"])
        #expect(!after.isCrowded && after.trust < three.trust)
    }

    @Test("Turning in costs less than turning round")
    func setups() throws {
        let floor = try Self.floor("di.day.subtext")
        var day = ShootingDay(lesson: floor, cast: Player.cast(floor), seed: 3)
        day.place(.overA)
        #expect(day.cost(of: .closeA) == ShootingDay.turnInCost && day.cost(of: .closeB) == ShootingDay.setupCost && day.cost(of: .overA) == 0)
    }

    @Test("Some are best the first time, and some have to find it")
    func tempers() throws {
        let floor = try Self.floor("di.day.subtext")
        var day = ShootingDay(lesson: floor, cast: ["a": "walter", "b": "sam"], seed: 3)
        let before = day.players
        for _ in 0 ..< 4 { day.rehearse(); Player.answer(&day) }
        for _ in 0 ..< 2 { day.rehearse(); Player.answer(&day) }
        func quality(_ players: [String: ShootingDay.Player], _ part: String) -> Double { players[part]?.quality ?? .nan }
        #expect(quality(day.players, "a") < quality(before, "a"))
        #expect(quality(day.players, "b") > quality(before, "b"))
    }

    @Test("The sky goes, and the wide shot goes with it")
    func sunset() throws {
        let floor = try Self.floor("di.day.sun")
        var day = ShootingDay(lesson: floor, cast: Player.cast(floor), seed: 3)
        let start = try #require(day.hour)
        #expect(!day.isDark(.master))
        while day.minute <= 62 { day.rehearse(); Player.answer(&day) }
        #expect(day.isDark(.master) && !day.isDark(.closeA))
        let later = try #require(day.hour)
        #expect(later > start)
        day.place(.master)
        #expect(day.angle == nil)
    }

    @Test("Stopping for a fault is praised, and stopping for nothing is not")
    func cutting() throws {
        let floor = try Self.floor("di.day.turn")
        var good = 0, bad = 0
        for seed in 0 ..< 30 as Range<UInt64> {
            var day = ShootingDay(lesson: floor, cast: Player.cast(floor), seed: seed)
            day.place(.master)
            for _ in 0 ..< 3 {
                guard let take = day.roll() else { continue }
                let trust = day.players["a"]?.trust ?? 0
                day.cut(at: 0.8)
                let word = day.word.english
                Player.answer(&day)
                let after = day.players["a"]?.trust ?? .nan
                if take.fault == nil { bad += 1; #expect(after < trust) } else { good += 1; #expect(word.contains("Good eyes") || day.isOver) }
            }
        }
        #expect(good > 5 && bad > 5)
    }

    @Test("A reading changes the words, the silences and the voice, and nothing else")
    func reading() {
        let script = ScriptScene.named("reel1")
        let manifest = SetManifest(id: "", name: "", note: "", isExterior: false, low: .zero, high: .one, reflectionCentre: .zero, materials: [], meshes: [], instances: [], marks: [], vertexCount: 0, indexCount: 0)
        let page = script.cues(manifest: manifest), told = script.cues(manifest: manifest, reading: Reading([1: .init(verb: .warm, hold: 1.6), 4: .init(isCut: true), 2: .init(isCut: true)]))
        #expect(page.count == told.count && page.count == script.beats.count)
        #expect(told[1].emotion == .warm && told[1].hold == 1.6 && told[1].action == page[1].action)
        #expect(told[4].action == .pause(Reading.look) && told[2].action == .pause(0))
        #expect(script.spoken(in: Reading([4: .init(isCut: true)])).map(\.beat) == [0, 1, 3, 6, 7])
        #expect(script.silence(after: 1, in: Reading()) == 0.6 && script.silence(after: 1, in: Reading([1: .init(hold: 1)])) == 1.6)
    }

    @Test("A scene that was directed line by line survives being saved")
    func saving() throws {
        var work = SceneWork(scene: "reel1", state: StageState(set: "office"))
        let plain = try #require(String(bytes: JSONEncoder().encode(work), encoding: .utf8))
        #expect(!plain.contains("reading"))
        work.reading = Reading([1: .init(verb: .warm, hold: 1.6), 4: .init(isCut: true)])
        let back = try JSONDecoder().decode(SceneWork.self, from: JSONEncoder().encode(work))
        #expect(back == work)
    }
}

@Suite("The director's road") struct DirectorsPathTests {
    @Test("Every stop on it exists, comes once, and all of the director's own lessons are there")
    func complete() {
        let stops = Chapter.directing.flatMap(\.lessons)
        #expect(stops.allSatisfy { Lesson.named($0) != nil }, "\(stops.filter { Lesson.named($0) == nil })")
        #expect(Set(stops).count == stops.count)
        #expect(Set(Curriculum.all.filter { $0.role == "director" }.map(\.id)).isSubset(of: stops))
        #expect(Lesson.lessons(for: "director").map(\.id) == stops)
        #expect(Chapter.directing.count == 12 && Chapter.directing.allSatisfy { $0.lessons.count >= 2 })
    }

    @Test("The next lesson follows the job you are learning")
    func next() throws {
        let last = try #require(Lesson.named("id.pitch"))
        #expect(last.next(for: "director")?.id == "ar.photos" && last.next(for: "story") == nil)
        #expect(Lesson.named("mk.let")?.next(for: "director") == nil)
    }

    @Test("What was learned for one job counts for the other")
    func shared() {
        var progress = Progress()
        for lesson in Lesson.lessons(for: "director") { progress.record(lesson.id, score: 80) }
        #expect(progress.hasEarned("director") && progress.hasEarned("story") && !progress.hasEarned("dp"))
    }
}
