import FilmScience
import Foundation
import simd
import StageBench
import StageModel
import StudioCore
import Testing

@Suite("Testing cameras for a film")
struct CameraTestTests {
    private static let old: CameraState = {
        var c = CameraState(focalLength: 50, focusDistance: 2)
        c.exposure = ExposureSettings(tStop: 4, exposureIndex: 800, neutralDensity: 2)
        return c
    }()

    @Test("Another package shows the same picture just as bright", arguments: SensorFormat.all, LensFamily.allCases)
    func samePicture(_ sensor: SensorFormat, _ family: LensFamily) {
        var package = CameraPackage(Self.old, look: "neutral")
        (package.sensor, package.family, package.stop, package.shutter) = (sensor.id, family, 1.4, 90)
        let new = package.load(Self.old)
        #expect(abs(new.verticalFieldOfView - Self.old.verticalFieldOfView) < 1e-6 && abs(new.horizontalFieldOfView - Self.old.horizontalFieldOfView) < 0.02)
        #expect(abs(Self.old.exposure.stops(to: new.exposure)) < 1e-6 && new.exposure.neutralDensity >= 0)
        #expect(new.exposure.tStop >= family.widestStop && new.position == Self.old.position)
        // And back again, as if nobody had touched it.
        let back = CameraPackage(Self.old, look: "neutral").load(new)
        #expect(abs(back.focalLength - 50) < 0.01 && abs(back.exposure.stops(to: Self.old.exposure)) < 1e-6)
    }

    @Test("A larger sensor and an open iris leave less of it sharp, and little light asks for more ISO")
    func facts() {
        var small = CameraPackage(Self.old, look: "neutral"), large = small
        (small.sensor, large.sensor) = (SensorFormat.super16.id, SensorFormat.sixtyFive.id)
        #expect(CameraReport(small, on: Self.old).depth > CameraReport(large, on: Self.old).depth * 2)
        var closed = small
        closed.stop = 8
        let report = CameraReport(closed, on: Self.old)
        #expect(report.depth > CameraReport(small, on: Self.old).depth && report.lines.count == 3)
        var clean = closed
        clean.sensitivity = 200
        // The light of the scene is fixed: whoever wants a cleaner picture misses exactly as many stops.
        let dark = CameraReport(clean, on: Self.old)
        #expect(dark.missing > 0.4 && abs(dark.missing - log2(dark.index / 200)) < 1e-6)
    }

    @Test("Every part can be set and read again, and has a word for everything")
    func parts() {
        for part in CameraPackage.Part.allCases {
            for i in 0 ..< part.count {
                var package = CameraPackage(Self.old, look: "neutral")
                package[part] = i
                #expect(package[part] == i)
            }
            #expect(!part.note.isEmpty && Set(CameraPackage.values(part)).count == part.count)
            var package = CameraPackage(Self.old, look: "neutral")
            let before = package
            package[part] = part.count
            #expect(package == before)
        }
    }

    @Test("The camera of a film is in every scene, and the crew shoots with it")
    func film() throws {
        let bench = try StageBench()
        var film = FilmProject(story: .named("reel")) { try? bench.content.manifest($0) }
        let plain = film.scenes.map(\.state.camera)
        var package = CameraPackage(plain[0], look: "nitrate")
        (package.sensor, package.family, package.aspect) = (SensorFormat.largeFormat.id, .vintage, .wide)
        film.adopt(package)
        #expect(film.package == package && film.grade.look == "nitrate" && film.premiere == nil)
        for (scene, was) in zip(film.scenes, plain) {
            #expect(scene.state.camera.sensor == "lf" && scene.state.camera.family == .vintage && scene.state.camera.aspect == .wide)
            #expect(abs(was.exposure.stops(to: scene.state.camera.exposure)) < 1e-6)
        }
        let again = try JSONDecoder().decode(FilmProject.self, from: JSONEncoder().encode(film))
        #expect(again.package == package)
        film.leaveToCrew(.lighting)
        #expect(film.scenes.allSatisfy { $0.state.camera.exposure.tStop == package.widest && $0.state.camera.sensor == "lf" })
    }

    @Test("In the blind test exactly one thing is different, and it is among the four")
    func blind() {
        for seed in 1 ... 40 {
            let test = BlindTest(CameraPackage(Self.old, look: "ember"), seed: seed)
            #expect(test.rounds.count == 5 && Set(test.rounds.map(\.answer)).count == 5)
            for round in test.rounds {
                #expect(round.first.differs(from: round.second) == [round.answer] || round.answer == .sensitivity)
                #expect(round.options.count == 4 && Set(round.options).count == 4 && round.options.contains(round.answer) && !BlindTest.proof(round.answer).isEmpty)
            }
        }
        #expect(BlindTest.score(right: 4, of: 5) == 80)
    }

    @Test("Where the crew gives as much light as a package needs, nothing but that package is different")
    func light() {
        for round in BlindTest(CameraPackage(Self.old, look: "ember"), seed: 3, count: 6).rounds {
            let first = round.first.load(Self.old, isLit: true), second = round.second.load(Self.old, isLit: true)
            #expect(abs(first.exposure.stops(to: second.exposure)) < 1e-6, "\(round.answer) is brighter in one of them")
            #expect((first.exposure.exposureIndex == second.exposure.exposureIndex) == (round.answer != .sensitivity), "\(round.answer) also changes the noise")
            #expect(first.aspect == second.aspect && first.position == second.position && abs(first.verticalFieldOfView - second.verticalFieldOfView) < 1e-6)
        }
    }
}
