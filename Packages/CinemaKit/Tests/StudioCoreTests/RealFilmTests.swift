import Foundation
import simd
import StageBench
import StageModel
import StudioCore
import Testing
import Wording

/// The films on the list are real ones, and nobody has written a word into them.
@Suite("Real films") struct RealFilmTests {
    private static let transcripts = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../Docs/Transcripts").standardizedFileURL

    @Test("Every line is said in the film: it stands in the transcript, in the language of the film", arguments: Story.films.map(\.id))
    func words(story id: String) throws {
        let story = Story.named(id), source = try #require(story.source)
        let text = try String(contentsOf: Self.transcripts.appending(path: "\(source.film.id).md"), encoding: .utf8)
        // Every entry begins with the time at which it is heard or read.
        let entries = text.split(separator: "\n").filter { $0.hasPrefix("- `") }.compactMap { line in line.split(separator: "` ", maxSplits: 1).last.map(String.init) }
        #expect(entries.count >= 4 && text.contains("Status:"))
        for page in story.scenes {
            var place = 0
            for case let .line(line) in page.beats.map(\.kind) {
                let said = line.said(in: source.language)
                // In the order of the film as well.
                let found = entries.indices.dropFirst(place).first { entries[$0].hasPrefix(said) }
                #expect(found != nil, "Not in the film: \(said)")
                place = found.map { $0 + 1 } ?? place
            }
        }
    }

    @Test("Every scene of a real film has the views and the cuts of the film, and says why nobody has to be asked", arguments: Story.films.map(\.id))
    func original(story id: String) throws {
        let story = Story.named(id), source = try #require(story.source)
        #expect(!source.freedom.isEmpty && !source.writers.isEmpty && !source.witness.isEmpty)
        for page in story.scenes {
            let original = try #require(page.original)
            #expect(original.views.count >= 2 && original.cuts.allSatisfy { original.views.indices.contains($0.view) })
            // Silent films know how long each of their cards stood.
            let lines = page.beats.indices.filter { if case .line = page.beats[$0].kind { true } else { false } }
            if source.isSilent { #expect(Set(original.cards.keys) == Set(lines)) } else { #expect(original.cards.isEmpty) }
        }
    }

    @Test("Watching with an editor's eyes: every film asks, and the crew's own cut has the answers", arguments: Story.films.map(\.id))
    func cuts(story id: String) throws {
        let bench = try StageBench(quality: .fine), film = try bench.film(Story.named(id), rule: nil)
        for work in film.scenes {
            // Whoever hangs up the print in colour sees people: nobody is orange, and only the moon may turn somebody blue.
            let play = try #require(work.performance), call = try bench.call(work), poses = call.poses(work.state, play, at: call.lightingMoment(play)), people = call.people(work.state, poses)
            let reading = StageReading(state: work.state, people: people, meters: bench.meter(Setup(state: work.state), poses, people))
            for part in people.keys { #expect(((work.script.mood == .night ? -40 : -25) ... 34).contains(Metric.warmth(part).value(reading) ?? 0), "\(id) \(part): \(Metric.warmth(part).value(reading) ?? 0)") }
            // Nobody stands in the dark because a wall stands before the lamp.
            for part in people.keys where work.script.mood != .day { #expect((Metric.faceStops(part).value(reading) ?? -9) > -4.2, "\(id) \(part): \(Metric.faceStops(part).value(reading) ?? -9)") }
            let questions = CutGame.questions(work)
            #expect(questions.count >= 2, "\(id) asks \(questions.count) questions")
            for question in questions {
                #expect((2 ... 4).contains(question.options.count) && Set(question.options).count == question.options.count)
                #expect(question.options.contains(question.answer) && question.options.contains(question.now) && question.answer != question.now)
                #expect(question.why != question.why.said(in: .persian), "Not in Persian: \(question.why)")
                // The scene really shows what the question says, right before and right after.
                let stage = question.time + work.range.lowerBound
                #expect(work.cut(at: stage - 0.05)?.shot == question.now && work.cut(at: stage + 0.05)?.shot == question.answer, "\(id) at \(question.time)")
            }
            #expect(zip(questions, questions.dropFirst()).allSatisfy { $1.time - $0.time > 0.8 })
            #expect(CutGame.score(questions.map(\.answer), questions) == 100 && CutGame.score(questions.map(\.now), questions) == 0)
        }
    }

    @Test("A camera that moved in the film moves here too: it starts where the view begins, and it arrives")
    func travels() throws {
        let bench = try StageBench(quality: .light)
        for story in Story.films {
            for page in story.scenes {
                guard let original = page.original, original.views.contains(where: { $0.travel != nil }) else { continue }
                let film = try bench.film(story), work = try #require(film.scenes.first { $0.scene == page.id }), play = try #require(work.performance)
                for (i, view) in original.views.enumerated() {
                    let take = try #require(work.shot("film.\(i)")?.take), first = take.camera(at: 0).position, last = take.camera(at: play.duration).position
                    #expect(simd_distance(first, view.eye) < 0.01, "\(page.id) \(view.name)")
                    guard let travel = view.travel else { #expect(simd_distance(first, last) < 0.001); continue }
                    #expect(simd_distance(last, travel.eye) < 0.02, "\(page.id) \(view.name) stops at \(last)")
                    // It is on its way while the audience sees it.
                    let cuts = work.cuts.enumerated().filter { $0.element.shot == "film.\(i)" }.map { ($0.element.time, $0.offset + 1 < work.cuts.count ? work.cuts[$0.offset + 1].time : play.duration) }
                    #expect(cuts.contains { simd_distance(take.camera(at: $0.0).position, take.camera(at: $0.1).position) > 0.4 * simd_distance(view.eye, travel.eye) }, "\(page.id) \(view.name): nobody sees it move")
                }
            }
        }
    }

    @Test("Every real film hangs on the projector as it was, and in other colours, and each print says why", arguments: Story.films.map(\.id))
    func prints(story id: String) {
        let story = Story.named(id), prints = story.prints, looks = Set(prints.map(\.id)), isSilent = story.source?.isSilent == true
        #expect(prints.count >= 3 && looks.count == prints.count && looks.isSubset(of: FilmLook.all.map(\.id)))
        // One is the film, and it comes first. The others are ours.
        #expect(prints.filter(\.isOriginal).map(\.id) == [story.look] && prints.first?.isOriginal == true)
        #expect(looks.contains("meadow"), "in colour")
        // Nobody dyed a film that talked, and nobody had three strips before 1935.
        #expect(looks.contains("amber") == isSilent && looks.contains("twostrip") == isSilent && looks.contains("threestrip") != isSilent)
        for print in prints { #expect(print.why.count > 60 && print.why.said(in: .persian) != print.why && print.name.said(in: .persian) != print.name, "\(print.id)") }
    }

    @Test("Another print changes the projector, and not the film")
    func projector() throws {
        let content = try StageBench(quality: .light).content
        var film = FilmProject(story: .named("rooftop")) { try? content.manifest($0) }
        #expect(film.print?.id == "cloak" && film.shown == film.grade)
        // Whatever somebody did to the colours of the film stays, below another print as well.
        film.grade.contrast = 1.2
        let grade = film.grade, colour = try #require(film.script.prints.last)
        film.project(colour)
        #expect(film.print == colour && film.grade == grade && film.shown.look == "meadow" && film.shown.contrast == 1.2)
        film = try JSONDecoder().decode(FilmProject.self, from: JSONEncoder().encode(film))
        #expect(film.print == colour)
        film.project(film.script.prints[0])
        #expect(film.printID == nil && film.shown == grade)
        // A film of somebody's own has the colours that somebody gave it.
        var own = FilmProject(story: .named("reel")) { try? content.manifest($0) }
        own.printID = "meadow"
        #expect(own.print == nil && own.shown == own.grade)
    }

    @Test("Every real film has music of its own until the composer comes")
    func music() {
        #expect(Set(Story.films.map(\.music)).count == Story.films.count)
    }

    @Test("Whatever somebody is given to do, men and women can do it")
    func motions() throws {
        let library = try String(contentsOf: StageBench(quality: .light).content.folder.appending(path: "clips.json"), encoding: .utf8)
        for staging in Story.films.flatMap(\.scenes).map({ Staging.of($0.id) }) {
            for act in Array(staging.acts.values) + Array(staging.rests.values) + staging.extras.flatMap({ $0.acts.values }) {
                guard let motion = act.motion else { continue }
                for isFemale in [true, false] { #expect(library.contains("\"\(Act.clip(motion, female: isFemale))\""), "\(motion)") }
            }
        }
    }
}
