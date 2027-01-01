#if os(iOS)
import StudioCore
import XCTest

/// Plays the game the way a person does: by touch, on the real screens.
@MainActor
final class RollCreditsUITests: GameTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ arguments: String...) {
        app.launchArguments = ["-hush", "YES", "-freshStart"] + arguments
        start(app)
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    /// Waits for something to be there and touchable, then touches it.
    private func tap(_ id: String, timeout: TimeInterval = 20, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(id)
        XCTAssertTrue(target.waitForExistence(timeout: timeout), "\(id) never appeared", file: file, line: line)
        target.tap()
    }

    /// The first time, the phone asks for the microphone in a window of its own.
    private func allowMicrophone() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        guard alert.waitForExistence(timeout: 10) else { return }
        // Which of the two comes first is different from one iOS to the next.
        let yes = alert.buttons.matching(identifier: "Allow").firstMatch
        if yes.exists { yes.tap() } else { alert.buttons.element(boundBy: alert.buttons.count - 1).tap() }
    }

    /// Scrolls to something, and touches it.
    private func reach(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        show(id, file: file, line: line)
        element(id).tap()
    }

    /// Whether a finger gets to it: all of it is on the glass, or the middle of a card that fills more than half of the glass.
    private func isInReach(_ place: CGRect, _ glass: CGRect) -> Bool {
        if glass.contains(place) { return true }
        return place.height > glass.height / 2 && glass.insetBy(dx: 0, dy: glass.height * 0.2).contains(CGPoint(x: place.midX, y: place.midY))
    }

    /// Scrolls until something lies on the glass and stands still. A finger that comes down while the list still runs lands
    /// on the neighbour, so this one stops before it lifts, and nothing runs on.
    private func show(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(id), glass = app.frame
        // Some lists run on a little after the finger has left them. Whoever pushed too far pushes less the next time.
        var missed: CGFloat = 0, grip: CGFloat = 1
        for _ in 0 ..< 30 {
            // Of two lists side by side the one with the thing in it is the one to push.
            var share: CGFloat = 0.5, column: CGFloat = 0.5
            if target.exists {
                let place = target.frame
                // XCTest cannot say of a card that is partly outside whether it can be touched.
                if glass.contains(place) ? target.isHittable : isInReach(place, glass) { break }
                // Some rows move sideways, like the shelves of the furniture store.
                let beyond = place.maxX > glass.maxX ? place.maxX - glass.maxX : min(0, place.minX - glass.minX)
                if abs(beyond) > 1, place.minY > glass.minY, place.maxY < glass.maxY {
                    let row = (place.midY - glass.minY) / glass.height, way = max(-0.6, min(0.6, beyond / glass.width + (beyond > 0 ? 0.1 : -0.1)))
                    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5 + way / 2, dy: row))
                        .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5 - way / 2, dy: row)), withVelocity: .default, thenHoldForDuration: 0.3)
                    continue
                }
                let off = (place.midY - glass.midY) / glass.height
                if off * missed < 0 { grip *= 0.6 }
                missed = off
                share = max(-0.5, min(0.5, off * grip))
                if place.midX > glass.minX, place.midX < glass.maxX { column = (place.midX - glass.minX) / glass.width }
            }
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: column, dy: 0.5 + share / 2))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: column, dy: 0.5 - share / 2))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(target.waitForExistence(timeout: 20), "\(id) never appeared", file: file, line: line)
        var last = CGRect.null
        for _ in 0 ..< 40 {
            let now = target.frame
            if now == last { break }
            last = now
            Thread.sleep(forTimeInterval: 0.25)
        }
        XCTAssertTrue(isInReach(target.frame, glass), "\(id) is not on the screen: \(target.frame) on \(glass)", file: file, line: line)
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
        write("Mara Lind\n", into: name)
        XCTAssertTrue(element("start").waitForExistence(timeout: 20), "The first lesson did not open")
        keep("First lesson")
        tap("back")

        // Through the credits to the director of photography, and into a lesson.
        reach("role.dp")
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
        write(" Say it", into: line)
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
        reach("makeIt")
        reach("plan")
        XCTAssertTrue(element("overview").waitForExistence(timeout: 400), "The plan was never finished")
        keep("What to expect")
        tap("choice.Storyboard")
        XCTAssertTrue(element("storyboard").waitForExistence(timeout: 20), "No storyboard")
        tap("printBook", timeout: 60)
        XCTAssertTrue(element("shareBook").waitForExistence(timeout: 60), "The book was not printed")
        keep("The book")
    }

    /// Every set and every script lies where a finger gets to it.
    func testEveryPlaceIsInReach() {
        launch("-openSets")
        XCTAssertTrue(element("set.\(ScriptScene.onSet[0].id)").waitForExistence(timeout: 30), "The board never appeared")
        keep("The board of sets")
        for (i, scene) in ScriptScene.onSet.enumerated() {
            show("set.\(scene.id)")
            if i % 6 == 5 { keep("The board after scene \(i + 1)") }
        }
        keep("The end of the board")
        launch("-openFilms")
        XCTAssertTrue(element("ownFilm").waitForExistence(timeout: 30), "The scripts never appeared")
        // The shelf begins with the Iranian films, and a hand only goes down.
        let shelf = Story.films.filter { $0.source?.film.isIranian == true } + Story.films.filter { $0.source?.film.isIranian != true }
        for story in shelf { show("story.\(story.id)") }
        keep("The last scripts")
    }

    /// From the title to the shelf of famous films, to one of them, and from there into the lesson that it teaches.
    /// Somebody stands in the place of those who made a film, decides, and reads what they did. Then the next film waits.
    func testDecisions() {
        launch("-openClassics")
        reach("crossroads")
        let films = Crossroad.films
        for (i, one) in Crossroad.of(films[0].id).enumerated() {
            XCTAssertTrue(element("crossroad").waitForExistence(timeout: 20), "Nobody asks anything")
            for way in one.ways.indices { XCTAssertTrue(element("way.\(way)").exists, "Way \(way) is missing") }
            keep("Decision \(i + 1)")
            reach("way.\(i == 0 ? 0 : 1)")
            XCTAssertTrue(element("whatTheyDid").waitForExistence(timeout: 20), "Nobody says what they did")
            keep("What they did \(i + 1)")
            reach("goOn")
        }
        XCTAssertTrue(element("crossroadsOver").waitForExistence(timeout: 20), "It has no end")
        keep("All decided")
        reach("nextCrossroads")
        XCTAssertTrue(element("crossroad").waitForExistence(timeout: 20), "The next film does not come")
        // The way back is as long as it was: one step, to the shelf.
        wayOut().tap()
        XCTAssertTrue(element("tonight").waitForExistence(timeout: 20), "The way back does not lead to the shelf")
    }

    /// Two pictures of the same moment, a whole round of them: once right, or wrong, and always a reason and a way on.
    func testEye() {
        launch("-openClassics")
        reach("eye")
        for i in 0 ..< EyeTraining.length {
            XCTAssertTrue(element("option.3").waitForExistence(timeout: 90), "Question \(i + 1) has no answers")
            XCTAssertTrue(element("besideFilm").exists && element("besideMine").exists, "There are no two pictures")
            if i == 0 {
                keep("Two pictures")
                // A touch makes one of them large, the next one the other, and the third both of them.
                element("besideFilm").tap()
                XCTAssertTrue(element("besideMine").waitForNonExistence(timeout: 5), "The film does not become large")
                keep("The film, large")
                element("besideFilm").tap()
                XCTAssertTrue(element("besideMine").waitForExistence(timeout: 5), "The other one does not take its place")
                element("besideMine").tap()
                XCTAssertTrue(element("besideFilm").waitForExistence(timeout: 5), "They are not beside each other any more")
            }
            reach("option.\(i % 4)")
            XCTAssertTrue(element("reason").waitForExistence(timeout: 10), "Nobody says why")
            keep("The reason \(i + 1)")
            reach("goOn")
        }
        XCTAssertTrue(element("verdict").waitForExistence(timeout: 20), "It has no end")
        keep("A whole round")
        reach("again")
        XCTAssertTrue(element("option.3").waitForExistence(timeout: 90), "There is no other round")
        wayOut().tap()
        XCTAssertTrue(element("tonight").waitForExistence(timeout: 20), "The way back does not lead to the shelf")
    }

    func testFamousFilms() throws {
        launch()
        let name = element("name")
        XCTAssertTrue(name.waitForExistence(timeout: 30))
        write("Mara Lind\n", into: name)
        XCTAssertTrue(element("start").waitForExistence(timeout: 20), "The first lesson did not open")
        wayOut().tap()
        XCTAssertTrue(element("start").waitForNonExistence(timeout: 10))
        wayOut().tap()
        // Every place has its name on the first screen.
        for place in ["films", "continue", "onSet", "classics", "career", "shift", "voices", "house", "notices"] {
            XCTAssertTrue(element(place).waitForExistence(timeout: 20), "\(place) is not on the title")
            XCTAssertTrue(app.frame.insetBy(dx: -1, dy: -1).contains(element(place).frame), "\(place) leaves the screen: \(element(place).frame)")
        }
        keep("The title with every place")
        tap("classics")
        XCTAssertTrue(element("tonight").waitForExistence(timeout: 20), "There is no film of the day")
        keep("The shelf")
        tap("choice.Iranian")
        reach("classic.stilllife")
        XCTAssertTrue(element("classicTitle").waitForExistence(timeout: 20), "The film did not open")
        keep("One film")
        // Whoever goes back stands before the card that they had taken, on the same shelf.
        wayOut().tap()
        XCTAssertTrue(element("classic.stilllife").waitForExistence(timeout: 20), "The shelf has forgotten where one stood")
        XCTAssertTrue(app.frame.intersects(element("classic.stilllife").frame), "The film is off the screen: \(element("classic.stilllife").frame)")
        XCTAssertFalse(element("tonight").exists, "The shelf has forgotten what was looked for")
        reach("classic.stilllife")
        reach("seen")
        let lesson = try XCTUnwrap(Curriculum.all.first { Homage.of(.lesson($0.id))?.film.id == "stilllife" })
        reach("go.lesson.\(lesson.id)")
        XCTAssertTrue(element("start").waitForExistence(timeout: 20), "The film does not lead to its lesson")
        keep("The lesson that it teaches")
        wayOut().tap()
        XCTAssertTrue(element("classicTitle").waitForExistence(timeout: 20), "The way back does not lead to the film")
        // From anywhere inside the studio one touch leads to the title, and the shelf keeps what was seen.
        tap("home")
        XCTAssertTrue(element("classics").waitForExistence(timeout: 20), "There is no short way to the title")
        tap("classics")
        reach("classic.haji")
        // And from a film straight into one of its scenes.
        reach("go.film.suitor")
        XCTAssertTrue(element("teacher").waitForExistence(timeout: 30), "The film does not say whom it has learnt from")
        show("theirWay")
        element("theirWay").tap()
        keep("Shot their way")
    }

    /// What stands in the places of the game can stand in a place of one's own as well.
    func testAPlaceOfOnesOwnGetsNewThings() {
        launch("-openFilms")
        XCTAssertTrue(element("ownFilm").waitForExistence(timeout: 30), "The scripts never appeared")
        reach("ownFilm")
        tap("example")
        tap("location.The flat on the third floor")
        XCTAssertTrue(element("walkIn").waitForExistence(timeout: 20), "The floor plan never appeared")
        tap("choice.Furniture")
        reach("choice.Shop, school, hospital")
        reach("bring.blackboard")
        reach("bring.hospitalBed")
        keep("New things on the plan")
        tap("walkIn")
        XCTAssertTrue(element("walkFacts").waitForExistence(timeout: 60), "Nobody gets into the flat")
        Thread.sleep(forTimeInterval: 4)
        keep("New things in the flat")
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

    /// A round for the ears in the dubbing room, and one in the rental house. Any answer will do: what counts is that nobody gets stuck.
    func testRoundsOfTheQuickGames() {
        func round(_ questions: Int, _ what: String) {
            for i in 0 ..< questions {
                let option = element("option.0"), next = element("goOn")
                XCTAssertTrue(option.waitForExistence(timeout: 30), "\(what): question \(i + 1) never came")
                // A line has to be heard before anybody may answer it.
                for _ in 0 ..< 20 where !next.exists { option.tap(); if next.waitForExistence(timeout: 1) { break } }
                if i == 0 { keep(what) }
                tap("goOn")
            }
            XCTAssertTrue(element("verdict").waitForExistence(timeout: 20), "\(what): no verdict")
            keep("\(what), over")
        }
        launch("-openVoice", "word")
        round(5, "The dubbing room")
        tap("leave")
        XCTAssertTrue(element("voice.ear").waitForExistence(timeout: 20))
        launch("-openRental", "name")
        round(6, "The rental house")
        tap("leave")
        tap("today")
        XCTAssertTrue(wayOut().waitForExistence(timeout: 30))
        keep("On the table")
        wayOut().tap()
        XCTAssertTrue(element("today").waitForExistence(timeout: 20))
        // Into the menu of a camera: a line opens, a value is chosen, and the picture is called ready.
        launch("-openMenu", "s35")
        tap("line.view")
        tap("value.1")
        tap("menuBack")
        tap("help")
        keep("A camera menu")
        tap("ready")
        XCTAssertTrue(element("ready").exists || element("goOn").exists)
    }

    /// Two cameras on a scene: one is changed, one is taken for the film, and the pictures are guessed.
    func testCameraTest() {
        launch("-openFilm", "ring", "-openCameras")
        tap("camera.b", timeout: 60)
        tap("part.stop")
        tap("more.stop")
        keep("Camera B")
        tap("camera.both")
        XCTAssertTrue(element("stills").waitForExistence(timeout: 20))
        keep("Both cameras")
        tap("stills")
        XCTAssertEqual(element("stills").label, "Picture 1 alone")
        keep("One of them large")
        tap("adopt")
        XCTAssertTrue(element("word").waitForExistence(timeout: 10), "Nobody said that the camera is taken")
        tap("blind")
        for i in 0 ..< 5 {
            tap("option.0", timeout: 20)
            keep("Guess the difference \(i + 1)")
            tap("goOn")
        }
        XCTAssertTrue(element("verdict").waitForExistence(timeout: 20))
        tap("leave")
        wayOut().tap()
        // It stands behind "More for this film". Looked at, and not touched: a touch would open the test again.
        reach("moreFilm")
        show("cameraTest")
        XCTAssertTrue(element("cameraTest").waitForExistence(timeout: 20))
        keep("The board with a camera")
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
        write("Ada\n", into: name)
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

    // MARK: On the set

    /// Pushes a finger from one place of the glass to another one and holds it there, as a thumb on a stick does.
    private func push(from x: CGFloat, _ y: CGFloat, by way: CGVector, for seconds: TimeInterval) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(way), withVelocity: .default, thenHoldForDuration: seconds)
    }

    /// Everything that lies on the glass right now, by its name: what it says, where it is, and whether it can be pressed. It is
    /// one look, because on a set things come and go while somebody is still reading.
    private func onOffer() throws -> [String: (label: String, place: CGRect, isButton: Bool)] {
        var out: [String: (label: String, place: CGRect, isButton: Bool)] = [:]
        func look(_ one: any XCUIElementSnapshot) {
            if !one.identifier.isEmpty, one.isEnabled, out[one.identifier] == nil { out[one.identifier] = (one.label, one.frame, one.elementType == .button) }
            for child in one.children { look(child) }
        }
        try look(app.snapshot())
        return out
    }

    /// Touches the glass where something was seen.
    private func touch(_ place: CGRect) {
        guard app.frame.contains(CGPoint(x: place.midX, y: place.midY)) else { return }
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: place.midX - app.frame.minX, dy: place.midY - app.frame.minY)).tap()
    }

    /// A newcomer walks into the studio from the title, learns to walk, to look round and to talk, takes a break, has a job
    /// shown to them and goes home.
    func testFirstDayOnTheSet() {
        launch("-haste", "2")
        let name = element("name")
        XCTAssertTrue(name.waitForExistence(timeout: 30))
        write("Mara Lind\n", into: name)
        XCTAssertTrue(element("start").waitForExistence(timeout: 20), "The first lesson did not open")
        wayOut().tap()
        XCTAssertTrue(element("start").waitForNonExistence(timeout: 10), "The way out leads nowhere")
        wayOut().tap()
        XCTAssertTrue(element("onSet").waitForExistence(timeout: 20), "The title does not lead to the set")
        keep("Four ways into the studio")
        tap("onSet")
        XCTAssertTrue(element("walkIn").waitForExistence(timeout: 180), "The studio was never lit")
        keep("The call sheet")
        // Whoever comes without a job learns to talk to people as well, because that is how one gets a job.
        reach("job.look")
        tap("walkIn")

        // Each hand learns what it does by doing it.
        XCTAssertTrue(element("coach.walk").waitForExistence(timeout: 60), "Nobody shows a newcomer how to walk")
        keep("How to walk")
        push(from: 0.2, 0.62, by: CGVector(dx: 0, dy: -60), for: 1.5)
        XCTAssertTrue(element("coach.look").waitForExistence(timeout: 20), "The left thumb does not walk")
        keep("How to look round")
        push(from: 0.8, 0.5, by: CGVector(dx: -130, dy: 0), for: 0.1)
        XCTAssertTrue(element("coach.talk").waitForExistence(timeout: 20), "The right thumb does not turn the head")
        let somebody = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'person.'"))
        for _ in 0 ..< 12 where !element("answer.bye").exists {
            if element("use").exists, element("use").label.hasPrefix("Talk") { element("use").tap() } else if let one = somebody.allElementsBoundByIndex.first(where: { $0.exists && $0.isHittable }) { one.tap() } else { push(from: 0.8, 0.5, by: CGVector(dx: -110, dy: 0), for: 0.1) }
            _ = element("answer.bye").waitForExistence(timeout: 5)
        }
        XCTAssertTrue(element("answer.bye").exists, "Nobody wants to talk")
        keep("Somebody to talk to")
        tap("answer.bye")
        XCTAssertFalse(element("coach.talk").exists, "The lesson never ends")
        tap("gestures")
        keep("Things to do with the hands")
        tap("gesture.wave_01")

        // A break without a job shows who has one, and it begins right there.
        tap("back")
        XCTAssertTrue(element("pauseCard").waitForExistence(timeout: 10), "There is no break")
        keep("A break")
        reach("job.set.slate")
        XCTAssertTrue(element("floorTitle").waitForExistence(timeout: 30), "The job did not begin")
        tap("back")
        XCTAssertTrue(element("showHow").waitForExistence(timeout: 10))
        keep("A break from the job")
        tap("showHow")
        XCTAssertTrue(element("shown").waitForExistence(timeout: 20), "Nobody shows how it is done")
        XCTAssertTrue(element("myTurn").waitForExistence(timeout: 420), "Whoever shows it never comes to an end")
        keep("Shown how it is done")
        tap("stay")
        XCTAssertTrue(element("stay").waitForNonExistence(timeout: 10), "The card does not go away")
        tap("back")
        tap("goHome")
        // The board opens where the scene of this day hangs, and what hangs far from it is not there yet.
        let strips = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'set.'"))
        XCTAssertTrue(strips.firstMatch.waitForExistence(timeout: 20), "The way home does not lead to the board")
        keep("The board")
    }

    /// Plays a scene with one finger, from the call sheet to the card at the door, and puts it into a film.
    func testSceneOnTheSet() throws {
        launch("-openFloor", "murder1")
        XCTAssertTrue(element("walkIn").waitForExistence(timeout: 180), "The studio was never lit")
        reach("job.set.act")
        tap("walkIn")
        // In the order in which a person would: what somebody asks, then the line, and otherwise the way to the mark.
        let ways = ["answer.part.a", "answer.roll", "answer.keep", "answer.again.same", "verb.1"]
        var said: Set<String> = [], hasRolled = false, seen: Set<String> = []
        let end = Date(timeIntervalSinceNow: 600)
        while Date.now < end, !element("crewPass").exists {
            let now = try onOffer()
            if now["rolling"] != nil, !hasRolled { hasRolled = true; keep("Rolling") }
            if let line = now["line"]?.label, said.insert(line).inserted, said.count == 2 { keep("A line") }
            if now["sheet"] != nil, seen.insert("sheet").inserted { keep("What the director thinks") }
            // The captain plays on a chair, and beside it the button of the hands says so.
            let chair = now["use"].flatMap { $0.label.hasPrefix("Sit down") ? $0 : nil }
            if let next = ways.lazy.compactMap({ now[$0] }).first ?? chair ?? now["floorTitle"].flatMap({ $0.isButton ? $0 : nil }) { touch(next.place) }
            Thread.sleep(forTimeInterval: 0.4)
        }
        XCTAssertTrue(element("crewPass").exists, "The day never ended")
        XCTAssertTrue(hasRolled && said.count >= 2, "Only \(said.count) lines were said")
        keep("The card at the door")
        tap("watch")
        XCTAssertTrue(element("backToSet").waitForExistence(timeout: 180), "The take never came onto the monitor")
        Thread.sleep(forTimeInterval: 4)
        keep("On the monitor")
        tap("backToSet")
        tap("putIntoFilm")
        tap("openFilm", timeout: 300)
        XCTAssertTrue(element("job.casting").waitForExistence(timeout: 30), "The scene is in no film")
        keep("In the film")
    }

    /// Every page of the cutting room: what is touched changes, and what was changed can be taken back.
    func testCuttingRoom() {
        launch("-openFilm", "ring", "-openJob", "editing")
        XCTAssertTrue(element("split").waitForExistence(timeout: 300), "The cutting room never opened")
        // The timeline follows the finger, and the clock goes along.
        let clock = element("clock"), before = clock.label
        element("timeline").swipeLeft()
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertNotEqual(clock.label, before, "The timeline cannot be pulled")
        tap("split")
        XCTAssertTrue(element("takeOut").waitForExistence(timeout: 10), "The scene was not split")
        keep("A piece of the picture")
        tap("takeOut")
        XCTAssertTrue(element("seam.0").waitForExistence(timeout: 10), "Nothing was taken out")
        tap("undo")
        XCTAssertFalse(element("seam.0").waitForExistence(timeout: 2), "Undo has not brought the piece back")
        tap("redo")
        tap("angle.closeA")
        tap("play")
        Thread.sleep(forTimeInterval: 3)
        keep("The scene plays")
        tap("play")

        tap("page.sound")
        tap("add.door")
        XCTAssertTrue(element("picked").waitForExistence(timeout: 10) && element("picked").label.contains("door"), "The door is not on the timeline: \(element("picked").label)")
        Thread.sleep(forTimeInterval: 2)
        keep("A door under the picture")
        // The whole scene passes by until a line is under the finger.
        let said = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'line.'"))
        for _ in 0 ..< 6 where said.allElementsBoundByIndex.allSatisfy({ $0.frame.width < 60 }) { element("timeline").swipeRight() }
        said.allElementsBoundByIndex.first { $0.frame.width >= 60 }?.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)).tap()
        XCTAssertTrue(element("shift.later").waitForExistence(timeout: 10), "A line cannot be touched")
        tap("shift.later")
        keep("A line")

        tap("page.music")
        tap("mood.tender")
        XCTAssertEqual(element("picked").label, "Tender")
        tap("mood.tense")
        Thread.sleep(forTimeInterval: 4)
        XCTAssertEqual(element("picked").label, "Tense")
        keep("Tense music")

        tap("page.mix")
        tap("mute.voices")
        XCTAssertTrue(element("advice.voices.bad").waitForExistence(timeout: 20), "Nobody notices that the voices are gone")
        keep("Without voices")
        tap("mute.voices")
        // The film is listened to again first. That takes a moment, and then the advice has to go.
        XCTAssertTrue(element("advice.voices.bad").waitForNonExistence(timeout: 20), "The voices are back, and somebody still misses them")
        tap("jobDone")
        for job in ["editing", "sound", "music"] {
            show("job.\(job)")
            XCTAssertTrue(element("job.\(job)").label.contains("done by you"), "The board does not know of it: \(element("job.\(job)").label)")
        }
    }

    /// From the title to a line of a film, spoken into the microphone. A simulator hears nobody, and the room says so.
    func testDubbingRoom() {
        launch("-openVoices")
        reach("dub.murder")
        XCTAssertTrue(element("record").waitForExistence(timeout: 300), "The booth never opened")
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'say.'")).element(boundBy: 1).tap()
        keep("The booth")
        tap("record")
        allowMicrophone()
        Thread.sleep(forTimeInterval: 2)
        keep("In the middle of a take")
        let heard = element("take.1"), silent = element("dubProblem")
        for _ in 0 ..< 40 where !heard.exists && !silent.exists { Thread.sleep(forTimeInterval: 0.5) }
        XCTAssertTrue(heard.exists || silent.exists, "The take never ended")
        keep("After the take")
        XCTAssertTrue(element("record").isEnabled)
        tap("jobDone")
        XCTAssertTrue(element("voice.ear").waitForExistence(timeout: 20), "The way back does not lead to the dubbing room")
    }

    // MARK: Another app, and back

    /// The number of the game's process. A game that was closed and opened again has a new one, however much it looks the same.
    private var process: String { app.debugDescription.firstMatch(of: /pid: (\d+)/).map { String($0.1) } ?? "none" }

    /// Goes to the settings of the phone for a while and comes back, as somebody does who answers a message.
    private func lookAway(for seconds: TimeInterval = 4) {
        let before = process
        XCUIDevice.shared.press(.home)
        XCUIApplication(bundleIdentifier: "com.apple.Preferences").launch()
        Thread.sleep(forTimeInterval: seconds)
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "The game does not come back")
        XCTAssertEqual(process, before, "The game was closed in the meantime")
    }

    /// In the middle of a cut that plays, and in the middle of filming.
    func testAwayWhileEditingAndFilming() {
        launch("-openFilm", "ring", "-openJob", "camera")
        XCTAssertTrue(element("take").waitForExistence(timeout: 240), "The set was never ready")
        tap("take")
        Thread.sleep(forTimeInterval: 4)
        lookAway()
        XCTAssertTrue(element("take").waitForExistence(timeout: 20))
        keep("Back in the middle of a take")
        // The take goes on where it was, and can be cut and kept.
        if element("take").label != "Roll" { tap("take") }
        tap("jobDone", timeout: 60)
        reach("job.editing")
        tap("play", timeout: 240)
        Thread.sleep(forTimeInterval: 2)
        lookAway()
        XCTAssertTrue(element("timeline").waitForExistence(timeout: 20), "The cutting room is gone")
        keep("Back in the cutting room")
        tap("play")
        tap("jobDone")
    }

    /// In the middle of a recording. The microphone belongs to whoever is in front, so the take ends there.
    func testAwayWhileRecording() {
        launch("-openVoice", "play")
        tap("record", timeout: 60)
        allowMicrophone()
        Thread.sleep(forTimeInterval: 2)
        keep("Recording")
        lookAway()
        XCTAssertTrue(element("back").waitForExistence(timeout: 20))
        keep("Back in the voice room")
    }

    /// In the middle of the lab's work. It waits, and goes on.
    func testAwayWhileExporting() {
        launch("-openFilm", "ring", "-openPremiere", "-draftExport")
        XCTAssertTrue(element("screen").waitForExistence(timeout: 300), "The film never started")
        // In the very first moment the curtain is still on its way, and takes the touch for itself. Whoever sees nothing touches again.
        element("screen").tap()
        if !element("toReviews").waitForExistence(timeout: 15) { element("screen").tap() }
        tap("toReviews")
        XCTAssertTrue(element("reviews").waitForExistence(timeout: 120), "No reviews")
        reach("export")
        XCTAssertTrue(element("exporting").waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 2)
        for _ in 0 ..< 2 { lookAway() }
        XCTAssertTrue(element("exported").waitForExistence(timeout: 420), "The movie file was not finished")
        keep("Exported after two breaks")
    }

    /// The phone closes the game while another app is in front, and says nothing. The next start opens the same screen with the
    /// work on it, and the one after that begins on the title.
    func testClosedWhileAway() {
        let player = ["-hush", "YES", "-vault", "away-\(UUID().uuidString)"]
        app.launchArguments = player + ["-openFilm", "murder", "-openJob", "casting"]
        start(app)
        tap("cast.ruth", timeout: 60)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 3)
        app.terminate()
        app.launchArguments = player
        start(app)
        XCTAssertTrue(element("cast.ruth").waitForExistence(timeout: 60), "The game begins somewhere else")
        keep("The same screen after a new start")
        tap("jobDone")
        XCTAssertTrue(element("job.casting").waitForExistence(timeout: 20))
        XCTAssertTrue(element("job.casting").label.contains("Ruth Amsel"), "The work is lost: \(element("job.casting").label)")
        app.terminate()
        start(app)
        XCTAssertTrue(element("onSet").waitForExistence(timeout: 40), "It should begin on the title")
    }

    /// A finger on the colour wheel that wants to see the rest of the panel gets to see it, and no colour changes.
    func testWheelLetsThePanelScroll() {
        launch("-openFilm", "murder", "-openJob", "colour")
        let ball = element("ball.Highlights")
        XCTAssertTrue(ball.waitForExistence(timeout: 240), "There is no ball")
        for name in ["Shadows", "Middle", "Highlights"] {
            let one = element("ball.\(name)"), before = one.value as? String
            // Beside the ball in the middle, upwards. As long as it is far below, down the edge of the panel, where nothing else is.
            for _ in 0 ..< 14 {
                let was = one.frame
                guard was.midY > app.frame.height * 0.45 else { break }
                let from = was.midY < app.frame.height * 0.75 ? one.coordinate(withNormalizedOffset: CGVector(dx: 0.28, dy: 0.5))
                    : app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: was.minX - 5, dy: app.frame.height * 0.7))
                from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -90)), withVelocity: .default, thenHoldForDuration: 0.2)
                if abs(one.frame.midY - was.midY) < 2 { break }
            }
            XCTAssertEqual(one.value as? String, before, "\(name) changed")
        }
        XCTAssertLessThan(ball.frame.midY, app.frame.height * 0.75, "The panel does not scroll")
        keep("The end of the colour panel")
        // Taking hold of the ball moves the colour, and not the page.
        let before = ball.value as? String, place = ball.frame
        let middle = ball.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.press(forDuration: 0.1, thenDragTo: middle.withOffset(CGVector(dx: 24, dy: -18)), withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertNotEqual(ball.value as? String, before, "The ball cannot be moved")
        XCTAssertEqual(ball.frame.minY, place.minY, accuracy: 2, "The page went along")
        keep("The highlights are warmer")
    }

    /// Recasts a film, leaves the rest to the company, and sits through the premiere.
    func testFilmBuilderToPremiere() {
        launch("-openFilm", "murder", "-draftExport")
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
        XCTAssertTrue(element("filmTime").waitForExistence(timeout: 15), "No controls")
        XCTAssertFalse(element("filmTime").label.hasPrefix("0:00"), "The film stands still: \(element("filmTime").label)")
        tap("toReviews")
        XCTAssertTrue(element("reviews").waitForExistence(timeout: 120), "No reviews")
        keep("Reviews")

        reach("export")
        XCTAssertTrue(element("exported").waitForExistence(timeout: 420), "The movie file was not finished")
        keep("Exported")
    }
}
#endif
