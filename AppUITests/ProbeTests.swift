import XCTest

/// Temporary: which of the things on the glass a finger reaches, by the word of the system.
final class ProbeTests: XCTestCase {
    @MainActor func testReach() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-hush", "YES", "-freshStart", "-openFloor", "reel1"]
        app.launch()
        func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
        func report(_ title: String) {
            print("PROBE == \(title)")
            for one in app.descendants(matching: .any).allElementsBoundByIndex where one.exists && !one.identifier.isEmpty && one.elementType != .image {
                print("PROBE \(one.isHittable ? "reach" : "COVER") \(one.identifier) \(one.frame)")
            }
        }
        XCTAssertTrue(element("walkIn").waitForExistence(timeout: 180))
        element("job.set.slate").tap()
        report("call sheet")
        element("walkIn").tap()
        XCTAssertTrue(element("answer.number.1").waitForExistence(timeout: 60))
        Thread.sleep(forTimeInterval: 2)
        report("job")
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: element("back").frame.midX, dy: element("back").frame.midY)).tap()
        XCTAssertTrue(element("goOn").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        report("pause in the job")
        element("giveBack").tap()
        Thread.sleep(forTimeInterval: 2)
        report("no job")
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: element("back").frame.midX, dy: element("back").frame.midY)).tap()
        Thread.sleep(forTimeInterval: 2)
        report("pause without a job")
        element("job.set.slate").tap()
        XCTAssertTrue(element("floorTitle").waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 2)
        report("job from the pause")
    }
}
