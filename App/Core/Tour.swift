import Foundation
import StageModel
import StudioCore
import Wording

/// Walks through the game by itself and says when each screen is ready to be photographed. Tools/tour.sh listens.
///
/// One process sees every screen, one after another, the way a long evening of play would.
enum Tour {
    private static let samples = ["op.closeup", "dp.nd", "gf.three", "pd.palette", "vx.key", "cl.balance", "di.block", "op.pan", "fp.rack", "so.boom", "op.zolly", "gr.dolly", "ac.clap", "fo.steps", "ad.day", "pr.budget", "sd.mix", "cm.score", "st.fall", "wr.subtext", "sc.continuity", "ca.read", "di.eyes", "di.rhyme", "ed.join", "ar.caption", "wr.secret", "ac.small", "id.pitch", "op.moment", "ed.hold"]

    /// Named like the switch on the command line that asks for it.
    enum Kind: String, CaseIterable { case short = "tour", cutting = "cuttingTour", full = "fullTour", days = "dayTour", own = "ownTour", house = "houseTour", voices = "voiceTour", menus = "menuTour", floor = "floorTour", films = "filmTour", inside = "insideTour", quiet = "quietTour", decisions = "decisionTour", eye = "eyeTour", title = "titleTour" }

    static func run(_ game: Game, _ kind: Kind) async {
        if let lies = LaunchPlan.current.lies { Device.turn(lies: lies) }
        try? await Task.sleep(for: .seconds(3))
        if kind != .short, kind != .full { game.setName("Ada Reel") }
        switch kind {
        case .short, .full: await everything(game, isFull: kind == .full)
        case .cutting:
            await visit(game, "01-title", [], seconds: 2)
            await visit(game, "02-classics", [.classics], seconds: 2)
            await visit(game, "02-classic", [.classics, .classic("closeup")], seconds: 2)
            await visit(game, "03-voices", [.voices], seconds: 3)
            let film = game.newFilm(.named("ring"))
            await visit(game, "04-board", [.films, .film(film.id)], seconds: 3)
            await cutting(game, film.id)
            await visit(game, "05-colour", [.films, .film(film.id), .job(film.id, .colour)], seconds: 5)
            await visit(game, "06-crew", [.career])
            game.skipsBriefs = true
            for id in ["sd.mix", "cm.score"] { await visit(game, "07-\(id)", [.career, .lesson(id)], seconds: 6) }
        case .days: await days(game)
        case .own: await own(game)
        case .house: await house(game)
        case .voices: await voices(game)
        case .menus: await menus(game)
        case .floor: await floor(game)
        case .films: await films(game)
        case .inside: await inside(game)
        case .quiet: await quiet(game)
        case .decisions: await decisions(game)
        case .eye: await eye(game)
        case .title: await title(game)
        }
        LaunchPlan.log("tour over")
    }

    /// One job on the walkable set, from the board to the card at the end, done by a machine. The command line says which one.
    private static func floor(_ game: Game) async {
        game.setName("Ada Reel")
        game.path = [.sets]
        await stop("floor-board", seconds: 1.5)
        var isOver = false
        game.guide = { await stop("floor-\($0)", seconds: 0.4); isOver = $0 == "after" }
        game.path = [.sets, .floor(LaunchPlan.current.floor ?? "murder1")]
        await until(500) { isOver }
        game.guide = nil
        game.path = []
        try? await Task.sleep(for: .seconds(1))
    }

    /// Scenes of real films to walk about in: one from the first look to the card at the end, and a visit to others.
    private static func inside(_ game: Game) async {
        for scene in LaunchPlan.current.floor.map({ [$0] }) ?? ["subject1", "rooftop1", "ring1"] {
            var isOver = false
            game.guide = { await stop("\(scene)-\($0)", seconds: 0.2); isOver = $0 == "after" }
            game.path = [.sets, .inside(scene)]
            await until(1500) { isOver }
            if !isOver { LaunchPlan.log("problem: the walk through \(scene) never came to its end") }
            game.guide = nil
        }
        game.path = []
        try? await Task.sleep(for: .seconds(1))
    }

    /// Whoever turns the music off on the first screen wants the rain behind it to go as well, there and on the way back. It is measured on the tape.
    private static func quiet(_ game: Game) async {
        func measure(_ place: String, isLoud: Bool, after wait: Double = 1.5) async {
            try? await Task.sleep(for: .seconds(wait))
            _ = SoundStage.heard()
            try? await Task.sleep(for: .seconds(3))
            let level = SoundStage.heard()
            LaunchPlan.log("\(level.map { ($0 > -70) == isLoud } == true ? "heard" : "problem:") \(place): \(level.map { "\(Int($0)) dB" } ?? "nothing on the tape"), and it should be \(isLoud ? "heard" : "quiet")")
        }
        game.isMuted = false
        game.path = [.films]
        try? await Task.sleep(for: .seconds(1))
        game.path = []
        await measure("the first screen", isLoud: true, after: 6)
        await stop("quiet-01-music", seconds: 0.2)
        game.isMuted = true
        await measure("with the music off", isLoud: false)
        await stop("quiet-02-off", seconds: 0.2)
        await visit(game, "quiet-03-films", [.films], seconds: 1)
        game.path = []
        await measure("back on the first screen", isLoud: false, after: 4)
        game.isMuted = false
        await measure("with the music on again", isLoud: true, after: 3)
        game.path = [.films]
        await measure("behind the list of the films", isLoud: false, after: 3)
    }

    /// The real films: the list, the shelf, one that is silent and one that speaks, and a game with the cuts of each.
    private static func films(_ game: Game) async {
        await visit(game, "60-a-title", [], seconds: 2)
        await visit(game, "60-films", [.films], seconds: 3)
        await visit(game, "61-shelf", [.classics, .classic("haji")], seconds: 2)
        for story in ["subject", "murder"] {
            var isOver = false
            game.guide = { await stop("cuts-\(story)-\($0)", seconds: 0.3); isOver = $0 == "verdict" }
            game.path = [.films, .cuts(story)]
            await until(300) { isOver }
            game.guide = nil
            let id = game.begin(.named(story)).id
            await visit(game, "62-board-\(story)", [.films, .film(id)], seconds: 2)
            isOver = false
            game.guide = { await stop("63-\(story)-\($0)", seconds: 0.3); isOver = $0 == "prints-over" }
            game.path = [.films, .film(id), .premiere(id)]
            await until(200) { isOver }
            game.guide = nil
            await stop("63-\(story)-early", seconds: story == "subject" ? 2 : 4)
            await stop("63-\(story)-late", seconds: story == "subject" ? 5 : 9)
        }
        game.path = []
        try? await Task.sleep(for: .seconds(1))
    }

    /// The door to the practice for the eye, and a whole round of it.
    private static func eye(_ game: Game) async {
        await visit(game, "74-shelf", [.classics], seconds: 2)
        var isOver = false
        game.guide = { await stop("75-\($0)", seconds: 0.5); isOver = $0 == "over" }
        game.path = [.classics, .eye]
        await until(300) { isOver }
        if !isOver { LaunchPlan.log("problem: the practice for the eye never came to its end") }
        game.guide = nil
        game.path = []
        try? await Task.sleep(for: .seconds(1))
    }

    /// The first screen with every film behind it, one after the other, as somebody meets them who plays them through.
    private static func title(_ game: Game) async {
        var films = Set<Classic.ID>()
        for scene in Story.films.flatMap(\.scenes) {
            // One scene out of every film is enough to see what it does to the first screen.
            if let film = Homage.of(.scene(scene.id))?.film.id, films.insert(film).inserted {
                await visit(game, "90-\(scene.id)-a", [], seconds: 6)
                await stop("90-\(scene.id)-b", seconds: 5)
            }
            game.record("\(FloorTask.inside.id).\(scene.id)", score: 100)
            game.path = [.notices]
            try? await Task.sleep(for: .seconds(1))
        }
        game.path = []
        try? await Task.sleep(for: .seconds(1))
    }

    /// The doors to the decisions behind the films, and every one of them: question, what they did, and the page at the end.
    private static func decisions(_ game: Game) async {
        await visit(game, "70-shelf", [.classics], seconds: 2)
        await visit(game, "70-card", [.classics, .classic("general")], seconds: 2)
        await visit(game, "70-board", [.films, .film(game.begin(.named("ring")).id)], seconds: 2)
        for film in Crossroad.films {
            var isOver = false
            game.guide = { await stop("71-\(film.id)-\($0)", seconds: 0.5); isOver = $0 == "over" }
            game.path = [.classics, .crossroads(film.id)]
            await until(200) { isOver }
            if !isOver { LaunchPlan.log("problem: the decisions of \(film.id) never came to their end") }
            game.guide = nil
        }
        await visit(game, "72-shelf", [.classics], seconds: 2)
        game.path = []
        try? await Task.sleep(for: .seconds(1))
    }

    private static func everything(_ game: Game, isFull: Bool) async {
        await stop("00-welcome", seconds: 1)
        game.setName("Ada Reel")
        for id in ["dp.nd", "dp.exposure", "op.closeup", "ac.slate", "ac.clap"] { if let lesson = Lesson.named(id) { game.finish(lesson, score: 94) } }
        await visit(game, "01-title", [], seconds: 2)
        await visit(game, "01-classics", [.classics], seconds: 2)
        await visit(game, "01-classic", [.classics, .classic("kane")], seconds: 2)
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

        var film = game.newFilm(.named("murder"))
        let id = film.id
        film.obey(.oneLens)
        game.store(film)
        await visit(game, "10-films", [.films])
        await visit(game, "11-board", [.films, .film(id)])
        await visit(game, "12-call", [.films, .film(id), .call(id, .casting)], seconds: 2)
        await visit(game, "13-sets", [.sets], seconds: 3)
        await visit(game, "14-day", [.career, .role("gaffer"), .shift("gaffer")], seconds: 4)
        await visit(game, "15-voices", [.voices], seconds: 3)
        await cutting(game, id)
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
        await cameras(game, id)
        game.path = [.films, .film(id), .premiere(id)]
        await until(90) { game.stage.clock != nil }
        await stop("20-title", seconds: 2)
        await stop("21-screening", seconds: 7)
        let length = game.film(id)?.length ?? 60
        await until(length + 30) { game.film(id)?.premiere != nil }
        await stop("24-reviews", seconds: 2)
        await visit(game, "22-poster", [.films, .film(id)], seconds: 3)
        await visit(game, "23-notices", [.notices])
        await house(game, isShort: true)
        await export(game, id)
    }

    /// Every page of the cutting room, with something to do on each.
    private static func cutting(_ game: Game, _ id: UUID) async {
        var isOver = false
        game.guide = { await stop("cutting-\($0)", seconds: 0.5); isOver = $0 == "over" }
        game.path = [.films, .film(id), .job(id, .editing)]
        await until(360) { isOver }
        game.guide = nil
    }

    /// Two cameras on one scene, one of them for the whole film, and the game with two pictures.
    private static func cameras(_ game: Game, _ id: UUID) async {
        var isOver = false
        game.guide = { await stop("cameras-\($0)", seconds: 0.3); isOver = $0 == "verdict" }
        game.path = [.films, .film(id), .cameras(id)]
        await until(90) { isOver }
        game.guide = nil
    }

    /// Along the shelves: things whole, apart and alight, one of them put together, and the three quick games.
    private static func house(_ game: Game, isShort: Bool = false) async {
        if !isShort { await visit(game, "30-title", []) }
        await visit(game, "31-house", [.house], seconds: 3)
        for id in isShort ? ["camera", "fresnel"] : Equipment.all.map(\.id) {
            var isOver = false
            game.guide = { await stop("item-\(id)-\($0)", seconds: 0.3); isOver = $0 == "over" }
            game.path = [.house, .item(id)]
            await until(90) { isOver }
        }
        let steps: [(name: String, last: String, path: [Route])] = [("build-camera", "built", [.house, .item("camera"), .assembly("camera", "s35")])] + RentalGame.allCases.map { ("rental-\($0.rawValue)", "verdict", [.house, .rental($0)]) }
        for step in steps {
            var isOver = false
            game.guide = { await stop("\(step.name)-\($0)", seconds: 0.3); isOver = $0 == step.last }
            game.path = step.path
            await until(120) { isOver }
        }
        game.guide = nil
        await visit(game, "32-role", [.career, .role("gaffer")])
        await visit(game, "33-house", [.house], seconds: 3)
    }

    /// Every camera, switched on.
    private static func menus(_ game: Game) async {
        for menu in CameraMenu.all {
            var isOver = false
            game.guide = { await stop("menu-\(menu.id)-\($0)", seconds: 0.3); isOver = $0 == "verdict" }
            game.path = [.house, .item("camera"), .menu(menu.id)]
            await until(120) { isOver }
        }
        game.guide = nil
        await visit(game, "50-house", [.house], seconds: 3)
    }

    /// The dubbing room. In a tour a voice of the game speaks for the player.
    private static func voices(_ game: Game) async {
        await visit(game, "40-title", [])
        await visit(game, "41-voices", [.voices], seconds: 3)
        for quiz in VoiceGame.allCases {
            var isOver = false
            game.guide = { await stop("voice-\(quiz.rawValue)-\($0)", seconds: 0.3); isOver = $0 == "verdict" }
            game.path = [.voices, .voice(quiz)]
            await until(180) { isOver }
        }
        game.guide = nil
        await visit(game, "42-voices", [.voices], seconds: 2)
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
        let film = game.newFilm(.named("ring"))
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
