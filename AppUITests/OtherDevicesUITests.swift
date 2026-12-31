#if !os(iOS)
import StudioCore
import XCTest

/// Plays the game with what the other machines have: a mouse, a remote, or a look and a pinch.
@MainActor
final class OtherDevicesUITests: GameTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    // MARK: Hands

    private func launch(_ arguments: String...) { launch(arguments) }

    private func launch(_ arguments: [String]) {
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-hush", "YES", "-freshStart", "YES"] + arguments
        start(app)
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    /// Waits for something to be there, then presses it the way this machine does.
    private func press(_ id: String, timeout: TimeInterval = 40, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(id)
        XCTAssertTrue(target.waitForExistence(timeout: timeout), "\(id) never appeared", file: file, line: line)
        #if os(macOS)
        target.click()
        #elseif os(tvOS)
        XCTAssertTrue(focus(id), "The remote cannot reach \(id)", file: file, line: line)
        XCUIRemote.shared.press(.select)
        #else
        target.tap()
        #endif
    }

    #if os(tvOS)
    /// Walks the highlight towards something, one press at a time, the way a thumb would. Every step looks at the screen
    /// once, because each look takes a simulator a second or two.
    private func focus(_ id: String) -> Bool {
        var last = CGRect.null, stuck = 0, rest = CGRect.null
        for _ in 0 ..< 30 {
            guard let screen = try? app.snapshot() else { continue }
            let all = everything(on: screen)
            guard let target = all.first(where: { $0.identifier == id }) else { return false }
            // The highlight can sit on something inside the thing that has the name, or round it.
            let held = all.last { $0.hasFocus }
            // A button that is redrawn all the time does not always say that it has the highlight. Then its size does:
            // nothing else is lit, and it covers a tenth more of the screen. The press that follows has to prove it.
            func area(_ frame: CGRect) -> CGFloat { frame.width * frame.height }
            if rest.isNull || area(target.frame) < area(rest) { rest = target.frame }
            if held == nil, area(target.frame) > area(rest) * 1.1 { return true }
            if let held, everything(on: target).contains(where: \.hasFocus) || held.frame == target.frame { return true }
            XCTContext.runActivity(named: "On \(held.map { $0.identifier.isEmpty ? $0.label : $0.identifier } ?? "nothing") \(held?.frame ?? .null), going to \(id) \(target.frame)") { _ in }
            let from = held?.frame ?? screen.frame, across = target.frame.midX - from.midX, down = target.frame.midY - from.midY
            // When nothing moved, the way round goes across.
            stuck = from == last ? stuck + 1 : 0
            let isSideways = (abs(across) > abs(down)) == stuck.isMultiple(of: 2)
            XCUIRemote.shared.press(isSideways ? (across > 0 ? .right : .left) : (down > 0 ? .down : .up))
            last = from
            Thread.sleep(forTimeInterval: 0.3)
        }
        return false
    }

    private func everything(on element: any XCUIElementSnapshot) -> [any XCUIElementSnapshot] { [element] + element.children.flatMap(everything) }
    #endif

    /// Turns a dial up by one mark.
    private func turnUp(_ title: String) {
        #if os(tvOS)
        press("dial.\(title).up")
        #else
        let middle = element("dial.\(title)").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        let end = middle.withOffset(CGVector(dx: -60, dy: 0))
        #if os(macOS)
        middle.click(forDuration: 0.1, thenDragTo: end)
        #else
        middle.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        #endif
        #endif
    }

    /// A Mac keeps the words of a text in its value.
    private func words(_ element: XCUIElement) -> String { element.label.isEmpty ? element.value as? String ?? "" : element.label }

    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    // MARK: Scenarios

    /// Answers every question of a lesson right the first time.
    func testQuestionsAnswered() throws {
        let lesson = try XCTUnwrap(Lesson.named("di.verb"))
        guard case let .spot(spot) = lesson.activity else { return XCTFail("The lesson asks nothing") }
        launch("-openLesson", lesson.id)
        press("start")
        for round in spot.rounds {
            let right = try XCTUnwrap(round.options.firstIndex { $0.isRight })
            press("option.\(right)")
            press("advance")
        }
        XCTAssertTrue(element("score").waitForExistence(timeout: 20))
        XCTAssertEqual(words(element("score")), "Score 100 of 100")
        keep("Questions answered")
    }

    /// Brings an overexposed face back with glass in front of the lens, then takes the shot.
    func testExposureDialledIn() {
        launch("-openLesson", "dp.nd")
        press("start")
        press("tool.filter")
        let take = element("take")
        XCTAssertTrue(take.waitForExistence(timeout: 20))
        for _ in 0 ..< 12 where !words(take).hasPrefix("Take") {
            turnUp("ND filter")
            Thread.sleep(forTimeInterval: 1)
        }
        #if os(visionOS)
        // A test cannot drag anything in this simulator, see below. The buttons beside the ring are how eyes turn it anyway.
        print("The ring \(words(take).hasPrefix("Take") ? "turned" : "did not turn") with a pinch and a drag")
        for _ in 0 ..< 12 where !words(take).hasPrefix("Take") {
            press("dial.ND filter.up")
            Thread.sleep(forTimeInterval: 1)
        }
        #endif
        XCTAssertTrue(words(take).hasPrefix("Take"), "The goals were not met: \(words(take))")
        keep("Goals met")
        press("take")
        let score = element("score")
        XCTAssertTrue(score.waitForExistence(timeout: 20), "No score after the take")
        let points = words(score).split { !$0.isNumber }.first.flatMap { Int($0) } ?? 0
        XCTAssertGreaterThanOrEqual(points, Scoring.pass, words(score))
    }

    #if os(visionOS)
    /// Whatever the simulator can drag at all has to reach the game's own rings too. In visionOS 26.5 a test cannot even move
    /// Apple's own slider, so for now this only says so.
    func testPinchAndDrag() {
        func pull(_ target: XCUIElement, _ x: CGFloat, _ y: CGFloat) -> Bool {
            let before = target.value as? String ?? "", from = target.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
            from.press(forDuration: 0.2, thenDragTo: from.withOffset(CGVector(dx: -140, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 2)
            let after = target.value as? String ?? ""
            print("DRAG \(target.identifier): \(before) to \(after)")
            return before != after
        }
        launch("-openLesson", "gf.soft")
        press("start")
        let fader = element("fader.Level")
        XCTAssertTrue(fader.waitForExistence(timeout: 40), "No fader")
        let movesApples = pull(fader, 0.9, 0.5) || pull(fader, 0.5, 0.5)
        launch("-openLesson", "dp.nd")
        press("start")
        press("tool.iris")
        let ring = element("dial.Iris")
        XCTAssertTrue(ring.waitForExistence(timeout: 40), "No ring")
        let movesOurs = pull(ring, 0.5, 0.75) || pull(ring, 0.35, 0.75) || pull(ring, 0.5, 0.6)
        print("DRAG Apple's slider \(movesApples), the ring \(movesOurs)")
        XCTAssertTrue(movesOurs || !movesApples, "A drag moves a slider of the system and not the ring")
    }
    #endif

    #if os(macOS)
    /// The menu bar and its keys go to every room of the game, and back out.
    func testMenuBar() {
        launch("-openCareer", "YES")
        XCTAssertTrue(element("back").waitForExistence(timeout: 40), "The crew list never appeared")
        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(element("ownFilm").waitForExistence(timeout: 20), "Command 2 does not open the films")
        app.typeKey("4", modifierFlags: .command)
        XCTAssertTrue(element("tonight").waitForExistence(timeout: 20), "Command 4 does not open the famous films")
        keep("Famous films")
        app.menuBars.menuBarItems["Go"].click()
        app.menuBars.menuItems["Title"].click()
        XCTAssertTrue(element("continue").waitForExistence(timeout: 20), "The menu does not go to the title")
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(element("start").waitForExistence(timeout: 20), "Command N does not open the next lesson")
    }
    #endif

    /// Leaves a whole film to the company, watches the start, and reads the reviews.
    func testFilmToReviews() {
        launch("-openFilm", "inventory", "-draftExport")
        press("premiere")
        #if os(tvOS)
        XCTAssertTrue(element("toReviews").waitForExistence(timeout: 400), "The film never started")
        #else
        XCTAssertTrue(element("screen").waitForExistence(timeout: 400), "The film never started")
        press("screen")
        #endif
        Thread.sleep(forTimeInterval: 7)
        keep("The film")
        press("toReviews")
        XCTAssertTrue(element("reviews").waitForExistence(timeout: 120), "No reviews")
        keep("Reviews")
        #if os(macOS)
        press("export")
        XCTAssertTrue(element("exported").waitForExistence(timeout: 420), "The movie file was not finished")
        #endif
    }

    /// The example of an own film, from the empty page to the plan for the real set.
    func testOwnFilm() {
        launch("-openFilms", "YES")
        press("ownFilm")
        press("example")
        XCTAssertTrue(element("scene.2").waitForExistence(timeout: 40), "The example has no second scene")
        press("location.The flat on the third floor")
        press("walkIn")
        XCTAssertTrue(element("walkFacts").waitForExistence(timeout: 60), "Nobody got into the flat")
        Thread.sleep(forTimeInterval: 4)
        keep("Inside the flat")
        launch("-ownPlan", "YES")
        XCTAssertTrue(element("overview").waitForExistence(timeout: 500), "The plan was never finished")
        keep("What to expect")
    }

    #if os(tvOS)
    /// A button that the highlight cannot get to does not exist for somebody on a sofa.
    func testEveryButtonIsInReach() {
        let places: [(open: [String], buttons: [String])] = [
            (["-openCareer"], ["next"]),
            (["-openClassics"], ["choice.Iranian", "classic.cow", "back"]),
            (["-openLesson", "op.closeup", "-walkOn"], ["showMe", "steps", "back"]),
            (["-openLesson", "dp.nd", "-walkOn"], ["dial.Iris.up", "take", "dial.Iris.down", "tool.sensitivity", "showMe", "back"]),
            (["-openLesson", "sd.mix", "-walkOn"], ["showMe", "print", "back"]),
            (["-openLesson", "ad.day", "-walkOn"], ["showMe", "back"]),
            (["-openFilm", "inventory", "-openJob", "casting"], ["jobDone", "back"]),
            (["-openFilm", "inventory", "-openJob", "lighting"], ["jobDone", "back"]),
        ]
        for place in places {
            launch(place.open)
            for button in place.buttons {
                XCTAssertTrue(element(button).waitForExistence(timeout: 120), "\(button) never appeared in \(place.open)")
                XCTAssertTrue(focus(button), "The remote cannot reach \(button) in \(place.open)")
            }
        }
    }
    #endif
}
#endif
