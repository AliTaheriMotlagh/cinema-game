import Foundation
import SoundLab
import StageModel
import StudioCore
import Testing
import Wording

struct ShiftTests {
    /// Plays a day, choosing each time with this rule.
    private func play(_ shift: Shift, work: Int = 100, _ pick: (Dilemma) -> Int?) -> (book: DayBook, score: Int) {
        var book = DayBook(shift)
        for (i, call) in shift.calls.enumerated() { book.answer(call, call: i, choice: pick(call)) }
        for beat in shift.beats { if case .work = beat { book.work(score: work, share: 0.5) } }
        return (book, book.score(shift))
    }

    private func best(_ d: Dilemma) -> Int { d.choices.indices.max { d.choices[$0].effect.sum < d.choices[$1].effect.sum }! }
    private func worst(_ d: Dilemma) -> Int { d.choices.indices.min { d.choices[$0].effect.sum < d.choices[$1].effect.sum }! }

    @Test func `Every job has its day`() {
        #expect(Shift.all.map(\.role).sorted() == Role.all.map(\.id).sorted())
        for shift in Shift.all {
            #expect(shift.calls.count >= 3, "\(shift.role)")
            #expect(shift.calls.allSatisfy { $0.choices.count == 3 }, "\(shift.role)")
            #expect(Story.all.flatMap(\.scenes).contains { $0.id == shift.scene }, "\(shift.role) stands in \(shift.scene)")
            let works = shift.beats.compactMap { if case let .work(w) = $0 { w } else { nil } }
            #expect(works.count == 1 && works.allSatisfy { $0.task != nil }, "\(shift.role)")
        }
    }

    @Test func `Good judgement and good work earn three stars, and bad judgement does not pass`() {
        for shift in Shift.all {
            #expect(Scoring.stars(play(shift, best).score) == 3, "\(shift.role)")
            #expect(play(shift, work: 40, worst).score < Scoring.pass, "\(shift.role): \(play(shift, work: 40, worst).score)")
            // Letting the telephone ring is never the way through a day.
            #expect(play(shift) { _ in nil }.score < Scoring.pass, "\(shift.role)")
        }
    }

    /// Whoever is quoted is heard: every call with words in it has a voice, in both languages.
    @Test(arguments: Language.allCases) func `Everybody who says something has a voice`(language: Language) {
        Wording.$rehearsed.withValue(language) {
            let calls = Shift.all.flatMap(\.calls) + FilmProject.Job.allCases.map(\.call), names = Set(calls.map(\.who))
            for call in calls {
                let isQuoted = call.text.said.contains(language == .persian ? "«" : "“")
                #expect(isQuoted == !call.speech.isEmpty || Caller.silent.contains(call.who), "\(call.who)")
                for line in call.speech {
                    #expect(!line.text.isEmpty && !line.text.contains { "“”«»\u{2066}\u{2069}".contains($0) }, "\(call.who): \(line.text)")
                    #expect(Timbre.all[line.caller.voice] != nil, "\(line.caller.voice)")
                    #expect(Delivery.feelings[line.caller.feeling] != nil, "\(line.caller.feeling)")
                }
            }
            #expect(Set(Caller.all.keys).union(Caller.silent).subtracting(names).isEmpty)
        }
    }

    /// If the right answer cost nothing, it would not be a decision.
    @Test func `Hardly any choice is free`() {
        let calls = Shift.all.flatMap(\.calls), costly = calls.count { d in
            let e = d.choices[best(d)].effect
            return min(e.time, e.money, e.crew, e.film) < 0
        }
        #expect(Double(costly) > Double(calls.count) * 0.6, "\(costly) of \(calls.count)")
        for d in calls {
            for c in d.choices { #expect(abs(c.effect.time) <= 20 && abs(c.effect.money) <= 20 && abs(c.effect.crew) <= 20 && abs(c.effect.film) <= 20, "\(c.title)") }
            #expect(Set(d.choices.map(\.title)).count == d.choices.count)
        }
    }

    @Test func `A day that runs out of something is lost`() throws {
        let shift = try #require(Shift.named("dit"))
        var book = DayBook(shift)
        for _ in 0 ..< 8 { book.answer(shift.calls[0], call: 0, choice: nil) }
        #expect(book.broken != nil && book.score(shift) < Scoring.pass)
        #expect(book.level(.money) == 60)
    }

    @Test func `What somebody did comes back at night`() throws {
        let shift = try #require(Shift.named("dit")), call = shift.calls[0]
        var book = DayBook(shift)
        book.answer(call, call: 0, choice: call.choices.firstIndex { $0.later != nil && $0.effect.sum < 0 })
        let echoes = book.echoes(shift)
        #expect(echoes.count == 1 && echoes[0].isGood == false)
    }

    @Test func `Good work that took all day is still good work, and it took all day`() throws {
        let shift = try #require(Shift.named("gaffer"))
        var quick = DayBook(shift), slow = DayBook(shift)
        quick.work(score: 95, share: 0.2)
        slow.work(score: 95, share: 1)
        #expect(quick.level(.film) == slow.level(.film) && quick.level(.time) > slow.level(.time))
    }

    @Test func `A mishap changes a set that was right, and nothing else`() throws {
        for shift in Shift.all {
            for case let .work(work) in shift.beats where !work.mishaps.isEmpty {
                let plain = try #require(Lesson.named(work.lesson)), task = try #require(work.task)
                guard case let .stage(old) = plain.activity, case let .stage(new) = task.activity else { Issue.record("\(work.lesson) is no set"); continue }
                #expect(old.goals == new.goals && old.tools == new.tools, "\(work.lesson)")
            }
        }
    }
}
