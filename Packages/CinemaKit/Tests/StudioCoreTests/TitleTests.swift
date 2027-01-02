import FilmScience
import Foundation
import simd
import StageBench
import StageModel
import StudioCore
import Testing

/// The film that runs behind the first menu.
@Suite("The first screen", .serialized) struct TitleTests {
    /// Screens as players hold them: how large, where the words begin, how wide they are, and how much of a film may hide behind them.
    private static let screens: [(name: String, glass: CGSize, top: CGFloat, width: CGFloat, share: Double)] = [
        ("a phone that stands", CGSize(width: 402, height: 874), 330, 402, 0.9), ("a small phone that stands", CGSize(width: 375, height: 667), 190, 375, 0.8),
        ("a phone that lies", CGSize(width: 874, height: 402), 120, 874, 0.7), ("an iPad that lies", CGSize(width: 1194, height: 834), 360, 486, 0.9),
        ("an iPad that stands", CGSize(width: 834, height: 1194), 720, 486, 0.9), ("a Mac", CGSize(width: 1440, height: 860), 380, 486, 0.9),
    ]

    @Test func `Behind the first menu hardly anybody stands under the words`() throws {
        let bench = try StageBench(quality: .light)
        var clear: [String: Double] = [:], seen = 0.0
        for id in InsideTests.films {
            let inside = try bench.inside(id), work = inside.work, play = try #require(work.performance), call = try bench.call(work)
            for time in stride(from: 1.0, to: play.duration, by: 1.5) {
                guard let cut = work.cut(at: time), let shot = work.shot(cut.shot) else { continue }
                let camera = shot.take.camera(at: time), geometry = CameraGeometry(camera), people = call.people(work.state, play, at: time)
                // Whoever is the largest in the picture is whom it is about.
                let faces = people.values.compactMap { person in geometry.project(person.eyes).map { (place: $0.frame, far: $0.depth) } }.filter { (0 ... 1).contains($0.place.x) && (0 ... 1).contains($0.place.y) }
                guard let face = faces.min(by: { $0.far < $1.far }) else { continue }
                seen += 1
                for (screen, isMirrored) in Self.screens.flatMap({ [($0, false), ($0, true)] }) {
                    let room = TitleShot.room(in: screen.glass, wordsFrom: screen.top, width: screen.width, isMirrored: isMirrored), aspect = camera.aspect.rawValue
                    let wide = min(room.width, room.height * aspect), high = wide / aspect
                    let x = room.minX + (room.width - wide) / 2 + wide * Double(face.place.x), y = room.minY + (room.height - high) / 2 + high * Double(face.place.y)
                    let isBeside = isMirrored ? x < screen.glass.width - screen.width : x > screen.width
                    if y > 0, y < screen.top || isBeside { clear[screen.name, default: 0] += 0.5 }
                }
            }
        }
        for screen in Self.screens { #expect(clear[screen.name, default: 0] / seen >= screen.share, "\(screen.name): \(clear[screen.name, default: 0] / seen)") }
    }

    @Test func `The picture lies on the side that the words leave free, and never reaches past the sides of the glass`() {
        for screen in Self.screens {
            for isMirrored in [false, true] {
                let room = TitleShot.room(in: screen.glass, wordsFrom: screen.top, width: screen.width, isMirrored: isMirrored)
                #expect(room.minX >= 0 && room.maxX <= screen.glass.width + 0.5 && room.height > screen.glass.height * 0.25 && room.width > 200, "\(screen.name)")
                if screen.glass.width > screen.glass.height { #expect(isMirrored ? room.midX < screen.glass.width / 2 : room.midX > screen.glass.width / 2, "\(screen.name)") }
            }
        }
    }
}
