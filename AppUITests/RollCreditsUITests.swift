#if os(iOS)
import StudioCore
import XCTest

/// Plays the game the way a person does: by touch, on the real screens.
@MainActor
final class RollCreditsUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ arguments: String...) {
        app.launchArguments = ["-hush", "YES", "-freshStart"] + arguments
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    /// Waits for something to be there and touchable, then touches it.
    private func tap(_ id: String, timeout: TimeInterval = 20, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(id)
        XCTAssertTrue(target.waitForExistence(timeout: timeout), "\(id) never appeared", file: file, line: line)
        target.tap()
    }

    /// The way out that a hand can reach. The set under a brief has one of its own, which counts only once the brief is gone.
    private func wayOut() -> XCUIElement {
        let all = app.descendants(matching: .any).matching(identifier: "back")
        for _ in 0 ..< 20 {
            // What is hidden has no size, and asking whether a finger reaches it would be a mistake in itself.
            if let near = all.allElementsBoundByIndex.first(where: { $0.frame.width > 0 && $0.isHittable }) { return near }
            sleep(1)
        }
        return all.firstMatch
    }

    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Checks the score and the verdict after a lesson.
    private func expectPass(timeout: TimeInterval = 20) {
        let score = element("score")
        XCTAssertTrue(score.waitForExistence(timeout: timeout), "No score after the take")
        let points = score.label.split { !$0.isNumber }.first.flatMap { Int($0) } ?? 0
        XCTAssertGreaterThanOrEqual(points, Scoring.pass, "Scored \(score.label)")
    }

    // MARK: Scenarios

    /// A new player says their name, meets the first lesson, then finds and finishes one on exposure.
    func testFirstLaunchToFinishedLesson() {
        launch()
        let name = element("name")
        XCTAssertTrue(name.waitForExistence(timeout: 30))
        name.tap()
        name.typeText("Mara Lind\n")
        XCTAssertTrue(element("start").waitForExistence(timeout: 20), "The first lesson did not open")
        keep("First lesson")
        tap("back")

        // Through the credits to the director of photography, and into a lesson.
        let role = element("role.dp")
        for _ in 0 ..< 12 where !(role.exists && role.isHittable) { app.swipeUp(velocity: .slow) }
        role.tap()
        tap("lesson.dp.nd")
        tap("start")
        tap("tool.filter")

        let dial = element("dial.ND filter"), take = element("take")
        XCTAssertTrue(dial.waitForExistence(timeout: 10))
        // One stop of glass at a time until the face comes back.
        for _ in 0 ..< 9 where !take.label.hasPrefix("Take") {
            let from = dial.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: -49, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.1)
            _ = take.wait(for: \.label, toEqual: "Take", timeout: 1.5)
        }
        if !take.label.hasPrefix("Take") {
            // The glass ran out, so turn the sensitivity down as the steps say.
            tap("tool.sensitivity")
            let ring = element("dial.Sensitivity")
            for _ in 0 ..< 6 where !take.label.hasPrefix("Take") {
                let from = ring.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 14, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.1)
                _ = take.wait(for: \.label, toEqual: "Take", timeout: 1.5)
            }
        }
        XCTAssertTrue(take.label.hasPrefix("Take"), "The goals were not met: \(take.label)")
        keep("Goals met")
        take.tap()
        expectPass()
        keep("The gate")
        XCTAssertTrue(element("nextLesson").exists)
    }

    /// Reads a production board, puts every card where it belongs and has it checked.
    func testSolvedBoard() throws {
        let lesson = try XCTUnwrap(Lesson.named("ad.day"))
        guard case let .board(board) = lesson.activity else { return XCTFail("The lesson is no board") }
        launch("-openLesson", lesson.id)
        tap("start")
        for slot in board.solution.keys.sorted() {
            for card in board.solution[slot] ?? [] {
                tap("card.\(card)")
                tap("place.\(slot)")
            }
        }
        keep("Board filled")
        tap("check")
        expectPass()
        XCTAssertEqual(element("score").label, "Score 100 of 100")
    }

    /// A day on the floor: a note, a rehearsal, one print, and home.
    func testShootingDay() {
        launch("-openLesson", "di.day.turn")
        tap("start", timeout: 60)
        tap("choice.Script", timeout: 90)
        tap("beat.0")
        tap("verb.determined")
        keep("A note")
        tap("giveNote")
        XCTAssertTrue(element("beat.0").label.contains("Make them agree"), element("beat.0").label)
        tap("rehearse")
        tap("cut", timeout: 90)
        tap("choice.Shots", timeout: 30)
        tap("shot.closeA")
        tap("roll")
        XCTAssertTrue(element("cut").waitForExistence(timeout: 90), "The camera never rolled")
        keep("Rolling")
        // The whole take, and then a decision.
        tap("print", timeout: 90)
        answerWhoeverAsks()
        XCTAssertTrue(element("shot.closeA").label.contains("printed"), element("shot.closeA").label)
        tap("wrap")
        tap("skip", timeout: 90)
        XCTAssertTrue(element("score").waitForExistence(timeout: 30), "No review after the day")
        keep("The morning after")
    }

    /// Somebody brings an idea along: writes a line, walks through the flat they want to rent, and takes the plan home.
    func testOwnFilm() {
        launch("-openFilms")
        tap("ownFilm")
        let title = element("field.title")
        XCTAssertTrue(title.waitForExistence(timeout: 20), "The empty script never appeared")
        tap("example")
        // The words of the page belong to whoever holds it.
        tap("scene.1")
        tap("beat.3")
        let line = element("lineText")
        XCTAssertTrue(line.waitForExistence(timeout: 10), "The line cannot be written")
        line.tap()
        line.typeText(" Say it")
        tap("verb.angry")
        tap("beatDone")
        XCTAssertTrue(element("beat.3").label.contains("Say it"), element("beat.3").label)
        keep("A page")
        tap("back")
        tap("location.The flat on the third floor")
        XCTAssertTrue(element("walkIn").waitForExistence(timeout: 20), "The floor plan never appeared")
        keep("The floor plan")
        tap("walkIn")
        tap("nextCorner", timeout: 60)
        XCTAssertTrue(element("walkFacts").label.contains("mm"), element("walkFacts").label)
        keep("Inside the flat")
        tap("backToPlan")
        tap("back")
        XCTAssertTrue(element("scene.1").waitForExistence(timeout: 20))
        for _ in 0 ..< 6 where !(element("makeIt").exists && element("makeIt").isHittable) { app.swipeUp(velocity: .slow) }
        tap("makeIt")
        for _ in 0 ..< 6 where !(element("plan").exists && element("plan").isHittable) { app.swipeUp(velocity: .slow) }
        tap("plan")
        XCTAssertTrue(element("overview").waitForExistence(timeout: 400), "The plan was never finished")
        keep("What to expect")
        tap("choice.Storyboard")
        XCTAssertTrue(element("storyboard").waitForExistence(timeout: 20), "No storyboard")
        tap("printBook", timeout: 60)
        XCTAssertTrue(element("shareBook").waitForExistence(timeout: 60), "The book was not printed")
        keep("The book")
    }

    private func answerWhoeverAsks() {
        while element("answer.0").waitForExistence(timeout: 2) { element("answer.0").tap() }
    }

    /// Turns the device while working. Every control has to stay on the glass and under a finger.
    func testEveryStationFitsBothWays() {
        let stations: [(lesson: String, controls: [String])] = [
            ("op.closeup", ["back", "steps", "stick", "tool.lens", "dial.Focal length", "showMe", "take"]),
            ("gf.three", ["back", "plan", "showMe", "take"]),
            ("sd.mix", ["back", "print", "reading.Voices", "channel.voice"]),
            ("ad.day", ["back", "check", "slot.d1"]),
            ("ac.clap", ["back", "cue"]),
        ]
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        defer { XCUIDevice.shared.orientation = isPad ? .portrait : .landscapeLeft }
        for station in stations {
            launch("-openLesson", station.lesson, "-walkOn")
            XCTAssertTrue(element("back").waitForExistence(timeout: 30))
            for way in [isPad ? UIDeviceOrientation.portrait : .landscapeRight, .landscapeLeft] {
                XCUIDevice.shared.orientation = way
                Thread.sleep(forTimeInterval: 2)
                let glass = app.windows.firstMatch.frame
                for id in station.controls {
                    let control = element(id)
                    XCTAssertTrue(control.waitForExistence(timeout: 10), "\(id) is missing in \(station.lesson)")
                    XCTAssertTrue(glass.insetBy(dx: -1, dy: -1).contains(control.frame), "\(id) leaves the screen in \(station.lesson): \(control.frame) on \(glass)")
                }
                keep("\(station.lesson) \(way.isPortrait ? "standing" : "lying")")
            }
        }
    }

    /// A day in one job: three decisions, one piece of work, and what came of it.
    func testDayOnTheJob() throws {
        let shift = try XCTUnwrap(Shift.named("writer"))
        launch("-openShift", shift.role)
        tap("startShift", timeout: 60)
        for beat in shift.beats {
            switch beat {
            case let .call(dilemma):
                XCTAssertTrue(element("call").waitForExistence(timeout: 20), "Nobody called")
                keep("A call")
                let sums = dilemma.choices.map(\.effect.sum)
                tap("choice.\(sums.firstIndex(of: sums.max() ?? 0) ?? 0)")
            case let .work(work):
                // A writer's work: which line hides the most?
                guard case let .spot(spot)? = work.task?.activity else { return XCTFail("The work is no question") }
                for round in spot.rounds {
                    tap("option.\(round.options.firstIndex(where: \.isRight) ?? 0)")
                    tap("advance")
                }
            }
            tap("goOn")
        }
        XCTAssertTrue(element("wrap").waitForExistence(timeout: 20), "The day never ended")
        let points = Int(element("shiftScore").label.split { !$0.isNumber }.first ?? "0") ?? 0
        XCTAssertGreaterThanOrEqual(points, 85, "A good day scored \(element("shiftScore").label)")
        keep("The wrap")
        tap("leave")
        XCTAssertTrue(element("shift.writer").waitForExistence(timeout: 10), "The day does not lead back to the job")
    }

    /// The whole game turns round for Persian, and back.
    func testBothLanguages() {
        launch("-language", "en")
        XCTAssertTrue(element("name").waitForExistence(timeout: 40))
        let english = element("language.en").frame, persian = element("language.fa")
        XCTAssertTrue(app.staticTexts["Roll Credits"].exists)
        persian.tap()
        XCTAssertTrue(app.staticTexts["تیتراژ"].waitForExistence(timeout: 10), "The title stays English")
        keep("Persian")
        let name = element("name")
        name.tap()
        name.typeText("Ada\n")
        XCTAssertTrue(element("start").waitForExistence(timeout: 20), "The first lesson did not open")
        // The way out stands where reading begins.
        XCTAssertGreaterThan(wayOut().frame.midX, app.windows.firstMatch.frame.midX, "Nothing was turned round")
        keep("A Persian lesson")
        wayOut().tap()
        XCTAssertTrue(element("start").waitForNonExistence(timeout: 10), "The way out leads nowhere")
        wayOut().tap()
        tap("language.en")
        XCTAssertTrue(app.staticTexts["Roll Credits"].waitForExistence(timeout: 10), "There is no way back to English")
        XCTAssertEqual(element("language.en").frame.width, english.width, accuracy: 2)
    }

    /// Finds out why the way out of a Persian brief leads nowhere.
    func testProbe() {
        continueAfterFailure = true
        func note(_ text: String) { XCTContext.runActivity(named: "NOTE \(text)") { _ in } }
        func state() -> String { let e = element("probe"); return e.exists ? e.label : "no label" }
        func press(_ what: String, right: Bool) {
            let start = element("start"), window = app.windows.firstMatch.frame
            for round in 1 ... 3 where start.exists {
                app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: right ? window.width - 44 : 44, dy: 34)).tap()
                let isGone = start.waitForNonExistence(timeout: 4)
                note("\(what) tap \(round): \(isGone ? "OUT" : "STILL THERE") \(state())")
                if isGone { break }
            }
        }
        for (language, variant) in [("fa", 0), ("fa", 1), ("fa", 2), ("fa", 3), ("fa", 4), ("fa", 5), ("en", 0)] {
            app.launchArguments = ["-freshStart", "-language", language, "-openLesson", "op.closeup", "-variant", "\(variant)"]
            app.launch()
            guard element("start").waitForExistence(timeout: 40) else { note("\(language) \(variant): no brief"); continue }
            sleep(2)
            press("\(language) variant \(variant)", right: language == "fa")
        }
        // The same as in the test that fails: the language changes while the game runs.
        for variant in [0, 1] {
            app.launchArguments = ["-freshStart", "-language", "en", "-variant", "\(variant)"]
            app.launch()
            guard element("name").waitForExistence(timeout: 40) else { note("no title"); continue }
            element("language.fa").tap()
            sleep(2)
            element("name").tap(); element("name").typeText("Ada\n")
            guard element("start").waitForExistence(timeout: 20) else { note("no lesson"); continue }
            sleep(2)
            press("switched, variant \(variant)", right: true)
            note("then: back \(element("back").exists) \(state())")
        }
        app.launchArguments = ["-freshStart", "-language", "fa", "-openLesson", "op.closeup", "-variant", "0"]
        app.launch()
        if element("start").waitForExistence(timeout: 40) { sleep(2); element("start").tap(); note("walk on set: \(element("start").waitForNonExistence(timeout: 5) ? "ON SET" : "STILL AT THE BRIEF")") }
        app.launchArguments = ["-freshStart", "-language", "fa", "-openRole", "dp", "-variant", "0"]
        app.launch()
        if element("back").waitForExistence(timeout: 40) { sleep(2); note("before \(state())"); element("back").tap(); sleep(2); note("role screen, after back: \(state())") }
    }

    /// Recasts a film, leaves the rest to the company, and sits through the premiere.
    func testFilmBuilderToPremiere() {
        launch("-openFilm", "inventory", "-draftExport")
        XCTAssertTrue(element("job.casting").waitForExistence(timeout: 30))
        keep("Production board")
        tap("job.casting")
        tap("cast.ruth", timeout: 40)
        keep("Casting")
        tap("jobDone")
        XCTAssertTrue(element("job.casting").waitForExistence(timeout: 10))
        XCTAssertTrue(element("job.casting").label.contains("done by you"), element("job.casting").label)
        XCTAssertTrue(element("job.casting").label.contains("Ruth Amsel"), element("job.casting").label)

        // Whoever makes a film is telephoned.
        tap("ringing")
        XCTAssertTrue(element("call").waitForExistence(timeout: 10), "Nobody was on the telephone")
        tap("choice.0")
        keep("The telephone")
        tap("goOn")
        XCTAssertTrue(element("premiere").waitForExistence(timeout: 10))
        XCTAssertFalse(element("ringing").exists, "It rings twice for the same thing")

        tap("premiere")
        let screen = element("screen")
        XCTAssertTrue(screen.waitForExistence(timeout: 300), "The film never started")
        // Past the title, into the first scene.
        Thread.sleep(forTimeInterval: 7)
        keep("The film")
        screen.tap()
        tap("toReviews")
        XCTAssertTrue(element("reviews").waitForExistence(timeout: 120), "No reviews")
        keep("Reviews")

        let export = element("export")
        for _ in 0 ..< 6 where !(export.exists && export.isHittable) { app.swipeUp() }
        export.tap()
        XCTAssertTrue(element("exported").waitForExistence(timeout: 420), "The movie file was not finished")
        keep("Exported")
    }
}
#endif
