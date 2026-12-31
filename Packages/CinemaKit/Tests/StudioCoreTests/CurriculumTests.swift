import Foundation
import StageBench
import StageModel
import StudioCore
import Testing

@Suite("Curriculum") struct CurriculumTests {
    static let all = Curriculum.all

    @Test("Every role can be learned, and every lesson belongs to one")
    func roles() {
        for role in Role.all { #expect(!Lesson.lessons(for: role.id).isEmpty, "\(role.title) has no lesson") }
        #expect(Self.all.allSatisfy { lesson in Role.all.contains { $0.id == lesson.role } })
        #expect(Set(Self.all.map(\.id)).count == Self.all.count)
        #expect(Set(Curriculum.path.map(\.id)) == Set(Self.all.map(\.id)))
    }

    @Test("Every lesson says why and how", arguments: all.map(\.id))
    func text(id: String) throws {
        let lesson = try #require(Lesson.named(id))
        #expect(lesson.principle.count > 60 && lesson.steps.count >= 1 && !lesson.title.isEmpty)
    }

    @Test("Boards start unsolved and their answers satisfy every rule")
    func boards() {
        for lesson in Self.all {
            guard case let .board(board) = lesson.activity else { continue }
            #expect(Scoring.board(board, board.solution) == 100, "\(lesson.id)")
            #expect(Scoring.board(board, [:]) < Scoring.pass)
            #expect(Set(board.solution.values.flatMap(\.self)) == Set(board.cards.map(\.id)))
            // Dropping every card in one column in the order dealt must not win.
            #expect(Scoring.board(board, [board.slots[0].id: board.cards.map(\.id)]) < 100, "\(lesson.id) is solved as dealt")
        }
    }

    @Test("Sliders start wrong and the known answer meets every reading")
    func mixes() {
        for lesson in Self.all {
            guard case let .mix(mix) = lesson.activity else { continue }
            let answer = mix.model(mix.solution)
            #expect(answer.allSatisfy { $0.isMet }, "\(lesson.id): \(answer.filter { !$0.isMet })")
            #expect(!mix.model(mix.controls.map(\.start)).allSatisfy { $0.isMet })
            #expect(zip(mix.controls, mix.solution).allSatisfy { $0.range.contains($1) && $0.range.contains($0.start) })
        }
    }

    @Test("Questions have exactly one right answer, and say why")
    func spots() {
        for lesson in Self.all {
            guard case let .spot(spot) = lesson.activity else { continue }
            for round in spot.rounds {
                #expect(round.options.count { $0.isRight } == 1, "\(lesson.id): \(round.question)")
                #expect(round.options.allSatisfy { !$0.why.isEmpty })
            }
        }
    }
}

@Suite("Lessons on the set", .serialized) struct StageLessonTests {
    @Test("Every stage lesson starts unsolved and its reference solution wins")
    func winnable() throws {
        let bench = try StageBench(quality: .fine)
        for lesson in Curriculum.all {
            guard case let .stage(stage) = lesson.activity else { continue }
            // Only verdicts go into the log. A whole rehearsal holds a picture, dot by dot.
            let isBefore = try bench.rehearse(stage, solved: false, width: 480).isWon
            #expect(!isBefore, "\(lesson.id) is already won")
            let after = try bench.rehearse(stage, solved: true, width: 480), isAfter = after.isWon
            #expect(isAfter, "\(lesson.id): \(after.results.filter { !$0.result.isMet }.map { "\($0.goal.label) reads \($0.result.reading)" })")
            #expect(Scoring.stage(after.results.map(\.result)) == 100)
            #expect(after.reading.gearInShot.isEmpty, "\(lesson.id): the answer shows \(after.reading.gearInShot)")
        }
    }

    @Test("Every mishap of a day on the job spoils the set, and the same work puts it right")
    func mishaps() throws {
        let bench = try StageBench(quality: .fine)
        for shift in Shift.all {
            for case let .work(work) in shift.beats where !work.mishaps.isEmpty {
                guard let task = work.task, case let .stage(stage) = task.activity else { Issue.record("\(shift.role) has no set"); continue }
                // Only the verdict goes into the log. A whole rehearsal holds a picture, dot by dot.
                let isFound = try bench.rehearse(stage, solved: false, width: 480).isWon
                #expect(!isFound, "\(shift.role): nothing is wrong with \(work.lesson) after \(work.mishaps)")
                let mended = try bench.rehearse(stage, solved: true, width: 480), isMended = mended.isWon
                #expect(isMended, "\(shift.role), \(work.lesson): \(mended.results.filter { !$0.result.isMet }.map { "\($0.goal.label) reads \($0.result.reading)" })")
            }
        }
    }

    @Test("Timed lessons can be played, and mashing the button does not win")
    func cues() throws {
        let bench = try StageBench()
        for lesson in Curriculum.all {
            guard case let .cue(cue) = lesson.activity else { continue }
            let (call, _, play) = try bench.scene(cue.scene)
            let times = cue.times(in: play, troupe: call.troupe)
            #expect(times.count >= 2 && times.allSatisfy { $0 > 0 && $0 < max(play.duration, 13) }, "\(lesson.id): \(times)")
            #expect(Scoring.cues(taps: times, moments: times, tolerance: cue.tolerance) == 100)
            #expect(Scoring.cues(taps: [], moments: times, tolerance: cue.tolerance) == 0)
            let mash = stride(from: 0.0, to: play.duration, by: 0.12).map { $0 }
            #expect(Scoring.cues(taps: mash, moments: times, tolerance: cue.tolerance) < Scoring.pass, "\(lesson.id) rewards mashing")
        }
    }

    @Test("Whoever has to be followed can be seen from the first moment to the last")
    func subjectsAreVisible() throws {
        let bench = try StageBench(quality: .fine)
        for lesson in Curriculum.all {
            let moments: [StageBench.Moment]
            switch lesson.activity {
            case let .follow(follow): moments = try bench.take(follow, at: [0.05, 1, 2, 3, 4.5, 6, 9, 12])
            case let .cue(cue) where cue.sound == "step": moments = try bench.walk(cue)
            default: continue
            }
            #expect(moments.count > 4)
            // Out of the frame it is zero, a dark head on a dark wall is about 0.045, and a lit face 0.1 to 0.3.
            for moment in moments { #expect(moment.presence > 0.035, "\(lesson.id) hides its subject at \(moment.time) s: \(moment.presence)") }
        }
    }

    @Test("Continuous lessons reward a steady hand and punish an idle one")
    func follows() throws {
        let bench = try StageBench()
        for lesson in Curriculum.all {
            guard case let .follow(follow) = lesson.activity else { continue }
            let (call, work, play) = try bench.scene(follow.scene), first = follow.start(in: play)
            func run(_ hand: (inout FollowSession, Double, People) -> (Double, Double)) -> Int {
                var session = FollowSession(lesson: follow, performance: play, base: work.state.camera, people: call.people(work.state, play, at: first))
                for t in stride(from: first + 0.2, to: session.span.upperBound, by: 0.2) {
                    let people = call.people(work.state, play, at: t), (x, y) = hand(&session, t, people)
                    session.play(time: t, x: x, y: y, people: people)
                }
                return session.score
            }
            let perfect = run { session, t, people in let i = session.ideal(at: t, people: people); return (i.x, i.y) }
            #expect(perfect >= 90, "\(lesson.id): a perfect hand scores \(perfect)")
            var frozen: (Double, Double)?
            let idle = run { session, t, people in
                if frozen == nil { let i = session.ideal(at: t, people: people); frozen = (i.x, i.y) }
                return frozen!
            }
            #expect(idle < Scoring.pass + 5, "\(lesson.id): doing nothing scores \(idle)")
        }
    }
}
