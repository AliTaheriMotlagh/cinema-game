import Foundation
import StageModel
import StudioCore
import Wording

/// Walks through the game by itself and says when each screen is ready to be photographed. Tools/tour.sh listens.
///
/// One process sees every screen, one after another, the way a long evening of play would.
enum Tour {
    private static let samples = ["op.closeup", "dp.nd", "gf.three", "pd.palette", "vx.key", "cl.balance", "di.block", "op.pan", "fp.rack", "so.boom", "op.zolly", "gr.dolly", "ac.clap", "fo.steps", "ad.day", "pr.budget", "sd.mix", "cm.score", "st.fall", "wr.subtext", "sc.continuity", "ca.read", "di.eyes", "di.rhyme", "ed.join", "ar.caption", "wr.secret", "ac.small", "id.pitch", "op.moment", "ed.hold"]

    static func run(_ game: Game, _ plan: LaunchPlan) async {
        let isFull = plan.toursFully
        try? await Task.sleep(for: .seconds(3))
        if plan.toursDays || plan.toursOwn {
            game.setName("Ada Reel")
            if plan.toursOwn { await own(game) } else { await days(game) }
            LaunchPlan.log("tour over")
            return
        }
        await stop("00-welcome", seconds: 1)
        game.setName("Ada Reel")
        for id in ["dp.nd", "dp.exposure", "op.closeup", "ac.slate", "ac.clap"] { if let lesson = Lesson.named(id) { game.finish(lesson, score: 94) } }
        await visit(game, "01-title", [], seconds: 2)
        await visit(game, "02-crew", [.career])
        await visit(game, "03-role", [.career, .role("dp")])
        await visit(game, "04-brief", [.career, .lesson("op.closeup")], seconds: 3)
        game.skipsBriefs = true
        // The same lesson again, this time on the set: leave it once, or it stays at its brief.
        game.path = []
        try? await Task.sleep(for: .seconds(1))
        for id in isFull ? Curriculum.all.map(\.id) : samples { await visit(game, "lesson-\(id)", [.career, .lesson(id)], seconds: isTimed(id) ? 9 : isPictured(id) ? 6 : 3) }

        for role in isFull ? Shift.all.map(\.role) : ["gaffer", "producer"] {
            var isOver = false
            game.guide = { await stop("day-\(role)-\($0)", seconds: 0.8); isOver = $0 == "wrap" }
            game.path = [.career, .role(role), .shift(role)]
            await until(300) { isOver }
            game.guide = nil
        }

        var film = game.newFilm(.named("inventory"))
        let id = film.id
        film.obey(.oneLens)
        game.store(film)
        await visit(game, "10-films", [.films])
        await visit(game, "11-board", [.films, .film(id)])
        for job in FilmProject.Job.allCases {
            game.path = [.films, .film(id), .job(id, job)]
            // The crew may have to finish something first.
            await until(120) {
                switch job {
                case .casting, .design, .direction: true
                case .lighting, .camera: game.film(id)?.scenes.contains(where: \.needsLight) == false
                default: game.film(id)?.isShot == true
                }
            }
            await stop("job-\(job.rawValue)", seconds: job == .casting ? 6 : 5)
        }
        game.path = [.films, .film(id), .premiere(id)]
        await until(90) { game.stage.clock != nil }
        await stop("20-title", seconds: 2)
        await stop("21-screening", seconds: 7)
        let length = game.film(id)?.length ?? 60
        await until(length + 30) { game.film(id)?.premiere != nil }
        await stop("24-reviews", seconds: 2)
        await visit(game, "22-poster", [.films, .film(id)], seconds: 3)
        await visit(game, "23-notices", [.notices])
        await export(game, id)
        LaunchPlan.log("tour over")
    }

    /// The director's road, and every day on it from the first note to the screening.
    private static func days(_ game: Game) async {
        await visit(game, "00-road", [.career, .role("director")])
        for id in ["id.sort", "id.second", "id.keep", "id.pitch"] { if let lesson = Lesson.named(id) { game.finish(lesson, score: 94) } }
        await visit(game, "01-road", [.career, .role("director")])
        game.skipsBriefs = true
        for lesson in Curriculum.all {
            guard case .floor = lesson.activity else { continue }
            game.guide = { await stop("\(lesson.id)-\($0)", seconds: 0.8) }
            game.path = [.career, .role("director"), .lesson(lesson.id)]
            await until(600) { game.progress.records[lesson.id] != nil }
            game.guide = nil
            await stop("\(lesson.id)-review", seconds: 1.5)
        }
        let film = game.newFilm(.named("reel"))
        await visit(game, "10-direction", [.films, .film(film.id), .job(film.id, .direction)], seconds: 4)
    }

    /// Somebody comes with a film in their head, and leaves with a plan for the real set.
    private static func own(_ game: Game) async {
        await visit(game, "00-films", [.films])
        let film = game.newFilm(.blank(title: say("My film"))), id = film.id, board: [Route] = [.films, .film(id)]
        await visit(game, "01-empty", board + [.script(id)])
        await visit(game, "02-empty-page", board + [.script(id), .page(id, film.script.scenes[0].id)])
        game.path = board
        game.rewrite(id, as: .example())
        guard let story = game.film(id)?.own, let flat = story.locations?.first else { return LaunchPlan.log("problem: the example has no location") }
        await visit(game, "03-script", board + [.script(id)], seconds: 4)
        game.sheet = "faces"
        await stop("04-faces", seconds: 3)
        game.sheet = nil
        await visit(game, "05-page", board + [.script(id), .page(id, story.scenes[0].id)])
        game.sheet = "beat"
        await stop("06-beat", seconds: 2)
        game.sheet = nil
        game.path = board + [.script(id), .location(id, flat.key)]
        for tab in LocationScreen.Tab.allCases {
            game.sheet = tab.rawValue
            await stop("07-place-\(tab.rawValue)", seconds: 2)
        }
        game.sheet = "walk"
        await stop("08-walk", seconds: 8)
        game.sheet = nil
        var yard = Location.outside(named: say("The yard"))
        yard.pieces += [.init(prop: "tree", x: 3, z: -3), .init(prop: "car", x: -2.5, z: 0, turn: 0.2)]
        game.keep(yard, in: id)
        game.path = board + [.script(id), .location(id, yard.key)]
        await stop("09-yard", seconds: 2)
        game.sheet = "walk"
        await stop("10-yard-walk", seconds: 8)
        game.sheet = nil
        await visit(game, "11-board", board, seconds: 3)
        game.sceneInHand = 0
        await visit(game, "12-direction", board + [.job(id, .direction)], seconds: 7)
        game.sheet = PlanScreen.Tab.overview.rawValue
        game.path = board + [.plan(id)]
        await until(240) { game.film(id)?.isShot == true }
        for tab in PlanScreen.Tab.allCases {
            game.sheet = tab.rawValue
            await stop("13-plan-\(tab.rawValue)", seconds: tab == .shots ? 7 : 3)
        }
        game.sheet = "print"
        await stop("14-book", seconds: 9)
        game.sheet = nil
        game.path = board + [.premiere(id)]
        await until(90) { game.stage.clock != nil }
        await stop("15-title", seconds: 2)
        await stop("16-screening", seconds: 7)
        await until((game.film(id)?.length ?? 60) + 30) { game.film(id)?.premiere != nil }
        await stop("17-reviews", seconds: 2)
        await visit(game, "18-notices", board, seconds: 3)
        await export(game, id)
    }

    /// Makes a small movie file of the film, to be watched afterwards.
    private static func export(_ game: Game, _ id: UUID) async {
        guard let film = game.film(id), film.isShot, let plan = try? await Soundtrack.plan(film, company: game.company) else { return }
        let sound = await Soundtrack.mix(plan).audio, exporter = Exporter()
        exporter.start(film, game: game, soundtrack: sound, height: 360, samples: 2)
        var said = 0
        while case let .working(share) = exporter.state {
            if Int(share * 10) > said { said = Int(share * 10); LaunchPlan.log("printed \(said)0%") }
            try? await Task.sleep(for: .milliseconds(200))
        }
        switch exporter.state {
        case let .done(url): LaunchPlan.log("movie \(url.path)")
        case let .failed(why): LaunchPlan.log("problem: the movie file failed. \(why)")
        default: LaunchPlan.log("problem: the movie file never came")
        }
    }

    /// Lessons that have to rehearse a scene before they show anything.
    private static func isTimed(_ id: String) -> Bool {
        switch Lesson.named(id)?.activity {
        case .cue, .follow, .mix, .floor: true
        default: false
        }
    }

    /// Questions with pictures wait for the lab.
    private static func isPictured(_ id: String) -> Bool {
        if case let .spot(spot) = Lesson.named(id)?.activity { return spot.rounds.contains { !$0.stills.isEmpty } }
        return false
    }

    private static func visit(_ game: Game, _ name: String, _ path: [Route], seconds: Double = 2) async {
        game.path = path
        await stop(name, seconds: seconds)
    }

    private static func stop(_ name: String, seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
        LaunchPlan.log("shoot \(name)")
        // The photographer leaves a note when the picture is taken.
        let note = FileManager.default.temporaryDirectory.appending(path: "shot-\(name)")
        await until(120) { FileManager.default.fileExists(atPath: note.path) }
    }

    private static func until(_ seconds: Double, _ isReady: () -> Bool) async {
        let end = Date().addingTimeInterval(seconds)
        while !isReady(), Date() < end { try? await Task.sleep(for: .milliseconds(200)) }
    }
}
