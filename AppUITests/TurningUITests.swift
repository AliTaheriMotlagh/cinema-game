#if os(iOS)
import XCTest

/// Whatever a player does with the device in their hands, the picture has to be there again afterwards.
@MainActor
final class TurningUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = true
        app = XCUIApplication()
    }

    func testTurningOnTheTitle() { turn("title", waitingFor: "name", []) }
    func testTurningInALesson() { turn("lesson", waitingFor: "back", ["-openLesson", "op.closeup", "-walkOn"]) }
    func testTurningOnTheSet() { turn("set", waitingFor: "livePicture", ["-openFloor", "murder1", "-walkOn"], patience: 90) }
    /// The film is held at its first shots, because it is short and soon arrives at its credits. A film that stands still is
    /// also the harder case: nothing but the turn itself asks for a new picture.
    func testTurningAtThePremiere() {
        turn("premiere", waitingFor: "screen", ["-openFilm", "murder", "-openPremiere"], patience: 200) {
            _ = self.look("premiere, the first shot", until: 0.05)
            self.element("screen").tap()
            self.element("play").tap()
        }
    }

    func testTurningInTheHouse() { turn("house", waitingFor: "back", ["-openItem", "camera"]) }
    func testTurningAtTheMenu() { turn("menu", waitingFor: "back", ["-openMenu", "s35"]) }
    func testTurningAtTheVoices() { turn("voice", waitingFor: "back", ["-openVoice", "ear"]) }
    func testTurningAtAShift() { turn("shift", waitingFor: "back", ["-openShift", "dp"]) }

    /// A picture can be there and still be lost: as a stamp in a corner, or half off the glass. That was so on every iPad that
    /// was turned in a lesson, until version 1.5. On a phone the game always lies (Info.plist): there the glass has to stay as it is.
    func testThePictureKeepsItsPlace() {
        let turns = UIDevice.current.userInterfaceIdiom == .pad
        for lesson in ["op.closeup", "dp.balance"] {
            XCUIDevice.shared.orientation = .landscapeLeft
            app.launchArguments = ["-hush", "YES", "-freshStart", "-log", "-openLesson", lesson, "-walkOn"]
            app.launch()
            let picture = element("picturePlace")
            XCTAssertTrue(picture.waitForExistence(timeout: 60), "\(lesson): no picture")
            for way in [UIDeviceOrientation.portrait, .landscapeRight, .portrait, .landscapeLeft] {
                XCUIDevice.shared.orientation = way
                let name = "\(lesson), \(way.isLandscape ? "lying" : "standing")", isWide = way.isLandscape || !turns
                for _ in 1 ... 10 where (app.frame.width > app.frame.height) != isWide { Thread.sleep(forTimeInterval: 1) }
                Thread.sleep(forTimeInterval: 3)
                var place = picture.frame, glass = app.frame
                for _ in 1 ... 4 where !isOnTheGlass(place, glass) || share(place, glass) <= 0.4 {
                    Thread.sleep(forTimeInterval: 1.5)
                    (place, glass) = (picture.frame, app.frame)
                }
                XCTAssertEqual(glass.width > glass.height, isWide, "\(name): the glass is not the way it should be: \(glass)")
                XCTAssertTrue(isOnTheGlass(place, glass), "\(name): the picture reaches past the glass: \(place) on \(glass)")
                XCTAssertGreaterThan(share(place, glass), 0.4, "\(name): the picture is only a stamp: \(place) on \(glass)")
                _ = look("\(name), its place")
            }
        }
    }

    private func isOnTheGlass(_ place: CGRect, _ glass: CGRect) -> Bool { glass.insetBy(dx: -1, dy: -1).contains(place) }
    private func share(_ place: CGRect, _ glass: CGRect) -> CGFloat { max(place.width / glass.width, place.height / glass.height) }
    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func turn(_ name: String, waitingFor id: String, _ arguments: [String], patience: TimeInterval = 40, first: () -> Void = {}) {
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launchArguments = ["-hush", "YES", "-freshStart", "-log"] + arguments
        app.launch()
        XCTAssertTrue(element(id).waitForExistence(timeout: patience), "\(name): \(id) never appeared")
        Thread.sleep(forTimeInterval: 3)
        first()
        let before = look("\(name) 0 before", until: 0.05)
        XCTAssertGreaterThan(before, 0.02, "\(name): there is nothing to see to begin with")
        for (i, way) in [UIDeviceOrientation.landscapeRight, .portrait, .landscapeLeft].enumerated() {
            XCUIDevice.shared.orientation = way
            Thread.sleep(forTimeInterval: 2.5)
            let now = look("\(name) \(i + 1) \(["right", "standing", "left"][i])", until: before * 0.35)
            XCTAssertGreaterThan(now, before * 0.35, "\(name): the picture is gone after a turn to \(["the right", "standing", "the left"][i])")
        }
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        app.activate()
        Thread.sleep(forTimeInterval: 3)
        XCTAssertGreaterThan(look("\(name) 4 back from home", until: before * 0.35), before * 0.35, "\(name): the picture is gone after leaving the game")
    }

    /// Looks at the screen until there is enough to see on it, for ten seconds at most. A film is black for a moment
    /// between its title and its first shot, but a picture that is lost stays lost.
    private func look(_ name: String, until enough: Double) -> Double {
        var spread = look(name)
        for i in 1 ... 6 where spread <= enough {
            Thread.sleep(forTimeInterval: 1.5)
            spread = look("\(name), look \(i + 1)")
        }
        return spread
    }

    /// Keeps a picture of the screen and says how much there is to see on it: how far the brightness spreads.
    private func look(_ name: String) -> Double {
        let shot = XCUIScreen.main.screenshot(), kept = XCTAttachment(screenshot: shot)
        kept.name = name
        kept.lifetime = .keepAlways
        add(kept)
        guard let picture = shot.image.cgImage else { return 0 }
        var levels = [UInt8](repeating: 0, count: 96 * 96)
        levels.withUnsafeMutableBytes { bytes in
            let page = CGContext(data: bytes.baseAddress, width: 96, height: 96, bitsPerComponent: 8, bytesPerRow: 96, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            page?.draw(picture, in: CGRect(x: 0, y: 0, width: 96, height: 96))
        }
        let mean = levels.reduce(0.0) { $0 + Double($1) } / Double(levels.count)
        return (levels.reduce(0.0) { $0 + pow(Double($1) - mean, 2) } / Double(levels.count)).squareRoot() / 255
    }
}
#endif
