#if os(iOS)
import XCTest

/// Walks into a scene of a real film with one finger. A small glass shows one thing at a time there, so each of these pages is looked at: nothing lies on
/// anything else, nothing hangs over the edge, and there is always something that leads on. A phone keeps the game on its side. The upright desk belongs to
/// an iPad, and `Tools/ci/round.sh` lets a phone stand to try it on the narrowest glass.
@MainActor
final class InsideUITests: GameTestCase {
    private struct Thing { var id: String, label: String, value: String, place: CGRect, isPicture: Bool, isEnabled: Bool }

    private var app: XCUIApplication!
    private var tour = ""
    /// What lies on something else or hangs over the edge. All of it is told at the end, so that one run finds everything.
    private var faults: [String] = []

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        faults = []
    }

    /// A line for each fault, so that the short report of a round shows all of them.
    private func note(_ fault: String) {
        faults.append(fault)
        print("error: \(fault)")
    }

    /// The verdict belongs to the test itself. Said while the test is being put away, it kept the runner waiting until its time was up.
    private func tell() { XCTAssert(faults.isEmpty, "\(tour): \(faults.count) things lie on something else or hang over the edge") }

    func testInsideLyingInPersian() throws { try walk(lies: true, "fa") }
    func testInsideStandingInEnglish() throws { try walk(lies: false, "en") }
    func testInsideLyingInEnglish() throws { try walk(lies: true, "en", isWhole: false) }
    func testInsideStandingInPersian() throws { try walk(lies: false, "fa", isWhole: false) }

    /// From the call sheet to the card at the door, or only through every page of the desk.
    private func walk(lies: Bool, _ language: String, isWhole: Bool = true) throws {
        tour = "\(lies ? "lying" : "standing") \(language)"
        try XCTSkipIf(lies && UIDevice.current.userInterfaceIdiom == .pad, "An iPad on its side has the desk of a Mac")
        XCUIDevice.shared.orientation = lies ? .landscapeLeft : .portrait
        app.launchArguments = ["-hush", "YES", "-freshStart", "-log", "-language", language, "-openInside", "subject1"]
        start(app)
        XCTAssertTrue(element("walkIn").waitForExistence(timeout: 180), "The studio was never lit")
        XCUIDevice.shared.orientation = lies ? .landscapeLeft : .portrait
        try XCTSkipIf(!lies && app.frame.width > app.frame.height, "This phone does not stand")
        XCTAssertTrue(element("way").waitForExistence(timeout: 10), "The call sheet does not say how it goes")
        XCTAssertFalse(element("job.set.act").exists, "Whoever was sent into a scene is asked for a job")
        try page("01 call sheet")
        element("walkIn").tap()

        // Each thumb learns what it does by doing it, and nobody asks for anything meanwhile.
        XCTAssertTrue(element("coach.walk").waitForExistence(timeout: 90), "Nobody shows a newcomer how to walk")
        try page("02 how to walk")
        push(from: 0.2, 0.62, by: CGVector(dx: 0, dy: -60), for: 1.2)
        XCTAssertTrue(element("coach.look").waitForExistence(timeout: 20), "The left thumb does not walk")
        try page("03 how to look round")
        push(from: 0.8, 0.5, by: CGVector(dx: -110, dy: 0), for: 0.1)

        // Somebody wants something, and one of the keys is the one to begin with.
        XCTAssertNotNil(seen(within: 60) { all in all["floorTitle"].flatMap { _ in self.glowing(all) } }, "Nothing says where to begin")
        try page("04 what is wanted")
        for id in ["light", "camera", "lens", "move", "hour", "print", "acting", "cuts"] { XCTAssertTrue(element("station.\(id)").isHittable, "\(tour): \(id) is out of reach") }

        // Every key opens its page, a way of it is chosen, and one can compare, show it and go back from there.
        for id in ["light", "camera", "lens", "move", "hour", "print", "acting", "cuts"] where isWhole || ["light", "cuts"].contains(id) {
            element("station.\(id)").tap()
            XCTAssertTrue(element("closeStation").waitForExistence(timeout: 10), "\(tour): \(id) does not open")
            try page("05 \(id)")
            let ways = try things().filter { $0.id.hasPrefix("way.\(id).") && app.frame.contains($0.place) }
            XCTAssertGreaterThan(ways.count, 1, "\(tour): there is nothing to choose from")
            try element(XCTUnwrap(ways.first { !$0.id.hasSuffix(".film") }).id).tap()
            XCTAssertTrue(element("compare").waitForExistence(timeout: 10), "\(tour): nothing to compare with after a way of \(id)")
            Thread.sleep(forTimeInterval: 1)
            try page("06 \(id) changed")
            XCTAssertTrue(element("showFrank").isHittable && element("compare").isHittable && element("back").isHittable, "\(tour): there is no way on from \(id)")
            element("compare").tap()
            element("compare").tap()
            if id == "light" {
                // The film and one's own version at the same moment.
                element("beside").tap()
                XCTAssertTrue(element("besideMine").waitForExistence(timeout: 15), "\(tour): the two pictures do not lie beside each other")
                XCTAssertTrue(element("besideChange.light").waitForExistence(timeout: 15), "\(tour): nobody says what has been changed")
                Thread.sleep(forTimeInterval: 2)
                try page("06 beside")
                element("closeBeside").tap()
                XCTAssertTrue(element("closeStation").waitForExistence(timeout: 10), "\(tour): there is no way back from the two pictures")
            }
            element("closeStation").tap()
            XCTAssertTrue(element("station.\(id)").waitForExistence(timeout: 10), "\(tour): the keys do not come back")
        }

        // The large picture with its tape machine, and back.
        element("finder").tap()
        XCTAssertTrue(element("reelPause").waitForExistence(timeout: 10), "\(tour): the picture does not become large")
        try page("07 the large picture")
        element("reelSlow").tap()
        element("reelPause").tap()
        element("reelPause").tap()
        element("back").tap()
        XCTAssertTrue(element("station.light").waitForExistence(timeout: 10), "\(tour): there is no way back from the large picture")

        // Everything is changed now, and the key that glows leads back to what is wanted, one after the other.
        try fulfil()
        guard isWhole else { return tell() }

        // Somebody to talk to in the middle of it, and the desk is there again afterwards.
        XCTAssertNotNil(seen(within: 40) { $0["floorTitle"] }, "\(tour): nobody wants anything any more")
        for _ in 0 ..< 20 where !element("answer.bye").exists {
            // Whoever stands behind a key is not reached by a finger: it presses the key. One looks round until he stands in the open.
            if let frank = reach("person.frank") { app.coordinate(withNormalizedOffset: .zero).withOffset(frank).tap() } else { push(from: 0.75, 0.5, by: CGVector(dx: -100, dy: 0), for: 0.1) }
            _ = element("answer.bye").waitForExistence(timeout: 3)
        }
        XCTAssertTrue(element("answer.bye").exists, "\(tour): Frank does not talk")
        try page("08 a talk")
        if element("answer.tip").exists {
            element("answer.tip").tap()
            XCTAssertTrue(element("caption").waitForExistence(timeout: 10), "\(tour): the question has no answer")
        }
        element("answer.bye").tap()
        XCTAssertTrue(element("station.light").waitForExistence(timeout: 20), "\(tour): the desk is gone after a talk")

        // The card has more to say for whoever wants it, and one may leave a wish out.
        for i in 0 ..< 8 {
            // A card can go away by itself while a finger is on its way to it, so the finger goes to the place where it was seen.
            guard let card = seen(within: 30, { $0["floorTitle"] }), card.isEnabled else { break }
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: card.place.midX, dy: card.place.midY)).tap()
            guard element("skipWish").waitForExistence(timeout: 5) else { continue }
            if i == 0 {
                try page("09 all that was said")
                element("tip").tap()
                XCTAssertTrue(element("caption").waitForExistence(timeout: 10), "\(tour): there is no hint")
                try page("10 a hint")
                XCTAssertNotNil(seen(within: 30) { $0["caption"] == nil ? self.glowing($0) : nil }, "\(tour): the hint does not say where to begin")
                continue
            }
            element("skipWish").tap()
            Thread.sleep(forTimeInterval: 1)
        }

        // The camera of the film has stood somewhere, and one looks from there.
        XCTAssertNotNil(seen(within: 40) { $0["follow"] ?? $0["use"] }, "\(tour): nothing leads to a cross")
        try page("11 the way to a cross")
        // Somebody may stand within reach on the way, so the button that walks there goes first.
        for _ in 0 ..< 12 where !element("reason").exists {
            if element("follow").exists { element("follow").tap() } else if element("use").exists { element("use").tap() }
            _ = element("reason").waitForExistence(timeout: 5)
        }
        XCTAssertTrue(element("reason").exists, "\(tour): the cross is never reached")
        try page("12 from a place of the film")
        element("use").tap()
        XCTAssertTrue(element("enough").waitForExistence(timeout: 30), "\(tour): there is no end")
        try page("13 enough")

        // A break, and the end.
        element("back").tap()
        XCTAssertTrue(element("goOn").waitForExistence(timeout: 10), "\(tour): there is no break")
        try page("14 a break", isWhole: false)
        element("goOn").tap()
        XCTAssertTrue(element("enough").waitForExistence(timeout: 10))
        element("enough").tap()
        XCTAssertTrue(element("crewPass").waitForExistence(timeout: 30), "\(tour): the day never ends")
        try page("15 the card at the door", isWhole: false)

        // What somebody has made of the scene goes home with them, as a film.
        for _ in 0 ..< 4 where !element("keepVersion").isHittable { app.swipeUp() }
        element("keepVersion").tap()
        XCTAssertTrue(element("openMine").waitForExistence(timeout: 90), "\(tour): no film comes of it")
        try page("16 taken home", isWhole: false)
        element("openMine").tap()
        XCTAssertTrue(element("openMine").waitForNonExistence(timeout: 30), "\(tour): the film does not open")
        Thread.sleep(forTimeInterval: 3)
        try page("17 a film of one's own", isWhole: false)
        tell()
    }

    /// Goes from one glowing key to the next and tries its ways, until there is something to show, and the director has felt it.
    private func fulfil() throws {
        let wanted = try XCTUnwrap(seen(within: 20) { $0["floorTitle"]?.value }, "\(tour): nobody wants anything")
        var tried: Set<String> = [], keys: [String] = []
        for _ in 0 ..< 40 {
            let next = seen(within: 20) { all in self.glowing(all) ?? all["showFrank"]?.id }
            guard let key = next else { return XCTFail("\(tour): after \(keys) no key glows, and there is nothing to show") }
            if key == "showFrank" {
                element(key).tap()
                XCTAssertTrue(element("caption").waitForExistence(timeout: 10), "\(tour): Frank says nothing")
                try page("07 what Frank says")
                XCTAssertNotNil(seen(within: 60) { all in all["floorTitle"].flatMap { $0.value == wanted ? nil : $0 } }, "\(tour): nothing comes after \(wanted)")
                return
            }
            if keys.last != key { keys.append(key) }
            element(key).tap()
            XCTAssertTrue(element("closeStation").waitForExistence(timeout: 10), "\(tour): \(key) does not open")
            // What lies further along the row comes onto the glass as soon as its neighbour is chosen. The film's own way is the last one to try.
            let kind = key.replacingOccurrences(of: "station.", with: "way.") + ".", ways = try things().filter { $0.id.hasPrefix(kind) && !tried.contains($0.id) && app.frame.contains($0.place) }
            guard let way = ways.first(where: { !$0.id.hasSuffix(".film") }) ?? ways.first else { return XCTFail("\(tour): none of \(tried.sorted()) is what was wanted") }
            tried.insert(way.id)
            element(way.id).tap()
            XCTAssertTrue(element("showFrank").waitForExistence(timeout: 10), "\(tour): nothing to show after \(way.id)")
            element("closeStation").tap()
            XCTAssertTrue(element("closeStation").waitForNonExistence(timeout: 10), "\(tour): \(key) does not close")
        }
        XCTFail("\(tour): led from \(keys) to nowhere")
    }

    // MARK: Looking

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func push(from x: CGFloat, _ y: CGFloat, by way: CGVector, for seconds: TimeInterval) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(way), withVelocity: .default, thenHoldForDuration: seconds)
    }

    /// Where a finger reaches somebody in the picture, and nothing that lies over them.
    private func reach(_ id: String) -> CGVector? {
        guard let all = try? things(), let one = all.first(where: { $0.id == id }) else { return nil }
        let glass = app.frame, over = all.filter { !$0.id.hasPrefix("person.") && $0.place.width * $0.place.height < glass.width * glass.height / 2 }
        let spots = [0.5, 0.35, 0.2].map { CGPoint(x: one.place.midX, y: one.place.minY + one.place.height * $0) }
        let free = spots.first { spot in glass.insetBy(dx: 30, dy: 60).contains(spot) && !over.contains { $0.place.insetBy(dx: -6, dy: -6).contains(spot) } }
        return free.map { CGVector(dx: $0.x, dy: $0.y) }
    }

    private func things() throws -> [Thing] {
        var out: [Thing] = []
        func look(_ one: any XCUIElementSnapshot) {
            if !one.identifier.isEmpty, one.frame.width > 1 { out.append(Thing(id: one.identifier, label: one.label, value: one.value as? String ?? "", place: one.frame, isPicture: one.elementType == .image, isEnabled: one.isEnabled)) }
            one.children.forEach(look)
        }
        try look(app.snapshot())
        return out
    }

    /// Waits until something is to be seen, one look at a time.
    private func seen<T>(within seconds: TimeInterval, _ what: ([String: Thing]) -> T?) -> T? {
        let end = Date(timeIntervalSinceNow: seconds)
        while Date.now < end {
            if let all = try? things(), let found = what(Dictionary(all.map { ($0.id, $0) }) { a, _ in a }) { return found }
            Thread.sleep(forTimeInterval: 0.4)
        }
        return nil
    }

    /// The key that the next step names.
    private func glowing(_ all: [String: Thing]) -> String? { all["nextStep"].flatMap { step in all.values.first { $0.id.hasPrefix("station.") && step.label.contains($0.label) }?.id } }

    /// Keeps a picture of the glass, and says whether there is nothing at all on it.
    private func keep(_ title: String) -> Bool {
        let shot = XCUIScreen.main.screenshot(), kept = XCTAttachment(screenshot: shot)
        (kept.name, kept.lifetime) = ("\(tour) \(title)", .keepAlways)
        add(kept)
        guard let picture = shot.image.cgImage else { return true }
        var levels = [UInt8](repeating: 0, count: 64 * 64)
        levels.withUnsafeMutableBytes { bytes in
            let page = CGContext(data: bytes.baseAddress, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 64, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            page?.draw(picture, in: CGRect(x: 0, y: 0, width: 64, height: 64))
        }
        return levels.allSatisfy { $0 < 6 }
    }

    /// Keeps a picture of a page, and says what lies on something else there or hangs over the edge.
    private func page(_ title: String, isWhole: Bool = true) throws {
        // What has just been touched is still on its way.
        Thread.sleep(forTimeInterval: 0.8)
        let all = try things()
        if keep(title) { note("\(tour), \(title): the glass is black") }
        guard isWhole else { return }
        let glass = app.frame.insetBy(dx: -1, dy: -1)
        // These hold others, lie in the picture on purpose, or run on inside a list.
        let around = ["ways", "way", "set", "finder", "inPicture", "wayReason", "wayNote", "walkIn", "besideReasons"]
        // The little picture on a key is a part of the key, and the key itself is looked at.
        let keys = all.filter { !$0.isPicture && !["ways", "way", "set", "finder", "inPicture"].contains($0.id) }.map { $0.place.insetBy(dx: -1.5, dy: -1.5) }
        let alone = all.filter { one in !around.contains(one.id) && !["person.", "way.", "about.", "everywhere", "besideChange."].contains { one.id.hasPrefix($0) } && !(one.isPicture && keys.contains { $0.contains(one.place) }) }
        for one in alone where !glass.contains(one.place) { note("\(tour), \(title): \(one.id) hangs over the edge, \(one.place) on \(app.frame)") }
        for (i, one) in alone.enumerated() {
            for other in alone[(i + 1)...] where one.id != other.id && !(one.isPicture && other.isPicture) {
                let shared = one.place.insetBy(dx: 1, dy: 1).intersection(other.place.insetBy(dx: 1, dy: 1))
                if !shared.isNull, shared.width > 2, shared.height > 2 { note("\(tour), \(title): \(one.id) \(one.place) lies on \(other.id) \(other.place)") }
            }
        }
    }
}
#endif
