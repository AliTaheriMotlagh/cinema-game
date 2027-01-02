import XCTest

/// Before a test begins, XCTest sends away the game that the test before it has left there. On a Mac with too much to do that can take longer than XCTest
/// waits for it, which says nothing about the game. So a test waits a moment and asks once more. A game that is still there after that hangs, and fails.
@MainActor
class GameTestCase: XCTestCase {
    private nonisolated(unsafe) var isStuck = false

    override nonisolated func record(_ issue: XCTIssue) {
        if issue.compactDescription.contains("Failed to terminate") { isStuck = true; return }
        // Whoever reads the log of a check has no picture of it, so the fault says what there was on the glass.
        var told = issue
        if Thread.isMainThread { told.compactDescription += MainActor.assumeIsolated { Glass.names() } }
        super.record(told)
    }

    func start(_ app: XCUIApplication) {
        Glass.game = app
        for _ in 1 ... 3 {
            isStuck = false
            app.launch()
            if !isStuck { return }
            Thread.sleep(forTimeInterval: 10)
        }
        XCTFail("The game from the last test cannot be sent away")
    }

    /// Writes into a field as soon as it listens. Right after a simulator has woken up, its keyboard is a moment late, and a touch before that counts for nothing.
    func write(_ text: String, into field: XCUIElement) {
        for _ in 1 ... 4 {
            field.tap()
            let isListening = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: field)
            if XCTWaiter().wait(for: [isListening], timeout: 5) == .completed { break }
        }
        field.typeText(text)
    }
}

/// What there is on the glass of the game that is being tried. It belongs to no test, because a fault can be told from anywhere.
@MainActor
private enum Glass {
    static var game: XCUIApplication?

    /// The names of everything that is to be seen just now.
    static func names() -> String {
        guard let game, let all = try? game.snapshot() else { return "" }
        var names: [String] = []
        func look(_ one: any XCUIElementSnapshot) {
            if !one.identifier.isEmpty, one.frame.width > 1, !names.contains(one.identifier) { names.append(one.identifier) }
            one.children.forEach(look)
        }
        look(all)
        return " — on the glass: " + String(names.joined(separator: ", ").prefix(900))
    }
}
