import Foundation
import StudioCore

/// Walks through the game by itself and says when each screen is ready to be photographed. Tools/tour.sh listens.
///
/// One process sees every screen, one after another, the way a long evening of play would.
enum Tour {
    private static let samples = ["op.closeup", "dp.nd", "gf.three", "pd.palette", "vx.key", "cl.balance", "di.block", "op.pan", "fp.rack", "so.boom", "op.zolly", "gr.dolly", "ac.clap", "fo.steps", "ad.day", "pr.budget", "sd.mix", "cm.score", "st.fall", "wr.subtext", "sc.continuity", "ca.read"]

    static func run(_ game: Game, isFull: Bool) async {
        try? await Task.sleep(for: .seconds(3))
        await stop("00-welcome", seconds: 1)
        game.setName("Ada Reel")
        for id in ["dp.nd", "dp.exposure", "op.closeup", "ac.slate", "ac.clap"] { if let lesson = Lesson.named(id) { game.finish(lesson, score: 94) } }
        await visit(game, "01-title", [], seconds: 2)
        await visit(game, "02-crew", [.career])
        await visit(game, "03-role", [.career, .role("dp")])
        await visit(game, "04-brief", [.career, .lesson("op.closeup")], seconds: 3)
        game.skipsBriefs = true
        for id in isFull ? Curriculum.all.map(\.id) : samples { await visit(game, "lesson-\(id)", [.career, .lesson(id)], seconds: isTimed(id) ? 9 : 3) }

        let film = game.newFilm(.named("inventory")), id = film.id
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
        await stop("20-title", seconds: 1.5)
        await stop("21-screening", seconds: 7)
        await visit(game, "22-poster", [.films, .film(id)], seconds: 3)
        await visit(game, "23-notices", [.notices])
        LaunchPlan.log("tour over")
    }

    /// Lessons that have to rehearse a scene before they show anything.
    private static func isTimed(_ id: String) -> Bool {
        switch Lesson.named(id)?.activity {
        case .cue, .follow, .mix: true
        default: false
        }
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
        await until(25) { FileManager.default.fileExists(atPath: note.path) }
    }

    private static func until(_ seconds: Double, _ isReady: () -> Bool) async {
        let end = Date().addingTimeInterval(seconds)
        while !isReady(), Date() < end { try? await Task.sleep(for: .milliseconds(200)) }
    }
}
