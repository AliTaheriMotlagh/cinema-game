import Foundation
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
        let film = try StageBench(quality: .fine).film(Story.named(id), rule: nil)
        for work in film.scenes {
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
