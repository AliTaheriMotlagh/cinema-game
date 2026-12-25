import Foundation
import StudioCore

/// Walks through the game by itself and says when each screen is ready to be photographed. Tools/tour.sh listens.
///
/// One process sees every screen, one after another, the way a long evening of play would.
enum Tour {
    private static let samples = ["op.closeup", "dp.nd", "gf.three", "pd.palette", "vx.key", "cl.balance", "di.block", "op.pan", "fp.rack", "so.boom", "op.zolly", "gr.dolly", "ac.clap", "fo.steps", "ad.day", "pr.budget", "sd.mix", "cm.score", "st.fall", "wr.subtext", "sc.continuity", "ca.read", "di.eyes", "di.rhyme", "ed.join", "ar.caption", "wr.secret", "ac.small", "id.pitch", "op.moment", "ed.hold"]

    static func run(_ game: Game, isFull: Bool, isDays: Bool) async {
        try? await Task.sleep(for: .seconds(3))
        if isDays {
            game.setName("Ada Reel")
            await days(game)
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
