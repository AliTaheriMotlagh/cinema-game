import Foundation
import StudioCore
import Testing
import Wording

struct FilmCallTests {
    private func film() -> FilmProject { FilmProject(story: .named("inventory")) { _ in nil } }

    @Test func `The telephone rings once for every job the player finishes, and for no other`() {
        var film = film()
        #expect(film.ringing == nil)
        film.finish(.editing)
        #expect(film.ringing == .editing)
        film.answer(.editing, with: 0)
        #expect(film.ringing == nil && film.decisions.count == 1)
        // What is said is said.
        #expect(film.answer(.editing, with: 1) == Effect())
        #expect(film.decisions.first?.title == FilmProject.Job.editing.call.choices[0].title)
        #expect(film.answer(.sound, with: 7) == Effect())
    }

    @Test func `Every call is a decision: three answers, one of them wise, and the wise one seldom free`() throws {
        var free = 0
        for job in FilmProject.Job.allCases {
            let call = job.call, sums = call.choices.map(\.effect.sum), best = try call.choices[sums.firstIndex(of: #require(sums.max()))!].effect
            #expect(call.choices.count == 3 && Set(call.choices.map(\.title)).count == 3, "\(job)")
            #expect(try #require(sums.max()) > 0 && #require(sums.min()) < -5, "\(job)")
            if min(best.time, best.money, best.crew, best.film) >= 0 { free += 1 }
        }
        #expect(free <= 3)
    }

    @Test func `Wise answers fill the house, and careless ones empty it`() {
        func shown(_ pick: ([Int]) -> Int) -> FilmReport {
            var film = film()
            for job in FilmProject.Job.allCases {
                let sums = job.call.choices.map(\.effect.sum)
                film.answer(job, with: sums.firstIndex(of: pick(sums))!)
            }
            return Critics.judge(film, sound: nil) { _, _ in [:] }
        }
        let wise = shown { $0.max()! }, careless = shown { $0.min()! }, silent = Critics.judge(film(), sound: nil) { _, _ in [:] }
        #expect(wise.audience > silent.audience && careless.audience < silent.audience)
        #expect(wise.crafts == careless.crafts, "The telephone changes no picture")
        #expect(wise.reviews.count == 4 && silent.reviews.count == 3)
    }

    @Test func `An old film without a telephone still opens`() throws {
        var film = film()
        film.answer(.casting, with: 0)
        var file = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(film)) as? [String: Any])
        #expect(file["answers"] != nil)
        file["answers"] = nil
        let old = try JSONDecoder().decode(FilmProject.self, from: JSONSerialization.data(withJSONObject: file))
        #expect(old.decisions.isEmpty && old.ledger.level(.money) == 60)
    }

    @Test func `The next day is in a job the player knows, until every day has been good`() {
        var progress = Progress()
        #expect(progress.nextShift.role == "operator")
        progress.record("gf.three", score: 90)
        #expect(progress.nextShift.role == "gaffer")
        progress.record("shift.gaffer", score: 90)
        #expect(progress.nextShift.role == "operator")
        for shift in Shift.all { progress.record(shift.id, score: shift.role == "foley" ? 71 : 95) }
        #expect(progress.nextShift.role == "foley")
    }
}
