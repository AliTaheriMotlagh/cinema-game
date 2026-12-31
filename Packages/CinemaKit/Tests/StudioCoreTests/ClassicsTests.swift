import Foundation
import StageBench
import StageModel
import StudioCore
import Testing
import Wording

/// Nothing in the game comes from nowhere: every scene, lesson, working day and job names the famous film that did it first.
@Suite("Famous films") struct ClassicsTests {
    @Test("Every scene, lesson, day, decision and job has a film to learn from")
    func everythingHasATeacher() {
        #expect(Story.all.flatMap(\.scenes).filter { Homage.of(.scene($0.id)) == nil }.map(\.id) == [])
        #expect(Curriculum.all.filter { Homage.of(.lesson($0.id)) == nil }.map(\.id) == [])
        #expect(Role.all.filter { Homage.of(.day($0.id)) == nil }.map(\.id) == [])
        #expect(FilmProject.Job.allCases.filter { Homage.of(.call($0.rawValue)) == nil } == [])
        #expect(FloorTask.ready.filter { Homage.of(.floor($0.id)) == nil }.map(\.id) == [])
        #expect(Rule.allCases.filter { Homage.of(.rule($0.rawValue)) == nil } == [])
        #expect(Homage.of(.dubbing) != nil)
    }

    @Test("Every film on the shelf teaches something, and has a title, a year and a director")
    func shelf() {
        #expect(Set(Classic.all.map(\.id)).count == Classic.all.count)
        for film in Classic.all {
            #expect(!film.places.isEmpty, "\(film.title) teaches nothing")
            #expect(film.places.allSatisfy { Homage.of($0)?.film == film && $0.department != nil })
            #expect((1895 ... 2025).contains(film.year) && !film.director.isEmpty && film.title.hasSuffix("|the film"))
        }
        // A shelf for Iran and one for the rest of the world, and from every age of the cinema.
        #expect(Classic.iranian.count >= 30 && Classic.world.count >= 100)
        #expect(Set(Classic.all.map { $0.year / 10 }).count >= 11)
        let lines = Curriculum.all.compactMap { Homage.of(.lesson($0.id)) }
        #expect(lines.allSatisfy { !$0.how.isEmpty && !$0.watch.isEmpty })
        // Lessons lean on many films, and not on the same five.
        #expect(Set(lines.map(\.film)).count >= 90)
        #expect(lines.count { $0.film.isIranian } >= 24)
    }

    @Test("The stories learn from Iranian films and from those of the world")
    func stories() {
        #expect(Story.all.allSatisfy { $0.homage != nil })
        // Whatever the list of films offers comes out of a real film, and the film it comes from is the one it learns from.
        #expect(Story.films.count >= 12 && Story.films.allSatisfy { $0.source != nil && $0.homage?.film == $0.source?.film })
        #expect(Story.films.count { $0.source?.film.isIranian == true } >= 3 && Set(Story.films.compactMap(\.source?.film.id)).count >= 8)
        // Nothing is offered that somebody made up, and a film that was begun with one of the old scripts still opens.
        #expect(Story.all.allSatisfy { $0.source != nil } && ScriptScene.onSet.allSatisfy { $0.source != nil })
        for id in ["reel", "inventory", "salt", "notes", "chair", "lamp"] { #expect(Story.named(id).id == id && Story.of("\(id)1").id == id && !Story.all.contains { $0.id == id }) }
        #expect(Set(Story.all.map(\.id)).count == Story.all.count && Set(Story.all.flatMap(\.scenes).map(\.id)).count == Story.all.flatMap(\.scenes).count)
    }

    @Test("A film is found by its title, its director or its year, in both languages")
    func search() throws {
        let cow = try #require(Classic.named("cow"))
        for word in ["", "cow", "COW", "گاو", "Mehrjui", "مهرجويي", "1969", "۱۹۶۹", " the cow "] { #expect(cow.matches(word), "\(word)") }
        #expect(!cow.matches("Kane") && !cow.matches("1970"))
        #expect(Classic.all.count { $0.matches("کيارستمي") } == Classic.all.count { $0.matches("Kiarostami") })
    }

    @Test("Every evening has a film, and every film has its evening")
    func calendar() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tehran") ?? .gmt
        let today = Date(timeIntervalSince1970: 1_798_632_000)
        let run = Classic.all.indices.map { Classic.ofTheDay(today.addingTimeInterval(Double($0) * 86400), in: calendar).id }
        #expect(Set(run).count == Classic.all.count)
    }

    @Test("What somebody has seen stays seen, also in a file from before")
    func seen() throws {
        var progress = try JSONDecoder().decode(StudioCore.Progress.self, from: JSONEncoder().encode(StudioCore.Progress()))
        let film = Classic.all[0]
        #expect(!progress.hasSeen(film))
        progress.see(film, true)
        #expect(try JSONDecoder().decode(StudioCore.Progress.self, from: JSONEncoder().encode(progress)).hasSeen(film))
        progress.see(film, false)
        #expect(!progress.hasSeen(film))
    }

    @Test("Whoever only looks into a script leaves no film behind")
    func untouched() throws {
        let bench = try StageBench()
        var film = FilmProject(story: .named("lamp")) { try? bench.content.manifest($0) }
        #expect(film.isUntouched)
        film.obey(.still)
        #expect(!film.isUntouched)
        film.obey(nil)
        film.done = [.casting]
        #expect(!film.isUntouched)
    }
}

@Suite("Shot their way", .serialized) struct TheirWayTests {
    @Test("The crew keeps the rule that the film was made by", arguments: ["salt", "inventory", "sides"] + Story.films.filter { $0.theirRule != nil }.map(\.id))
    func rules(id: String) throws {
        let bench = try StageBench(), story = Story.named(id), rule = try #require(story.theirRule)
        var film = FilmProject(story: story) { try? bench.content.manifest($0) }
        film.obey(rule)
        for i in film.scenes.indices { try bench.call(film.scenes[i]).complete(&film.scenes[i], meter: { bench.meter($0, $1, $2) }) }
        let report = try bench.judge(film)
        #expect(report.promise?.isKept == true, "\(id) breaks “\(rule.name)”")
        #expect(report.score >= 65 && film.scenes.allSatisfy { !$0.cuts.isEmpty })
        #expect(try #require(report.crafts.first { $0.name == "Camera" }?.score) >= 70)

        // A real scene has its rule from the film itself. Any other film without its rule does not keep it by chance.
        guard story.source == nil, rule == .apart || rule == .still && film.scenes.contains(where: { $0.performance?.tracks.values.contains { !$0.moves.isEmpty } == true }) else { return }
        film.obey(nil)
        for i in film.scenes.indices { try bench.call(film.scenes[i]).complete(&film.scenes[i], meter: { bench.meter($0, $1, $2) }) }
        let calls = try film.scenes.map { try bench.call($0) }
        #expect(!film.keeps(rule) { i, t in calls[i].people(film.scenes[i].state, film.scenes[i].performance!, at: t) })
    }
}
