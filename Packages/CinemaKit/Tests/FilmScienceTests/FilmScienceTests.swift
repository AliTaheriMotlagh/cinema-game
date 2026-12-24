import FilmScience
import Foundation
import simd
import Testing

@Suite("Optics") struct OpticsTests {
    @Test("A 50 mm lens on Super 35 sees about 28 degrees across")
    func fieldOfView() {
        let degrees = Optics.fieldOfView(focalLength: 50, gate: SensorFormat.super35.width) * 180 / .pi
        #expect(abs(degrees - 27.9) < 0.3)
        #expect(abs(Optics.focalLength(fieldOfView: Optics.fieldOfView(focalLength: 35, gate: 24), gate: 24) - 35) < 1e-9)
    }

    @Test("Depth of field widens when the iris closes and narrows on a longer lens")
    func depthOfField() {
        func depth(_ f: Double, _ t: Double) -> Double {
            let d = Optics.depthOfField(focalLength: f, stop: t, focus: 3, acceptableBlur: 0.02)
            return d.far - d.near
        }
        #expect(depth(50, 8) > depth(50, 2) * 3)
        #expect(depth(85, 2.8) < depth(35, 2.8) / 4)
        let hyperfocal = Optics.hyperfocal(focalLength: 25, stop: 8, acceptableBlur: 0.02)
        #expect(Optics.depthOfField(focalLength: 25, stop: 8, focus: hyperfocal * 1.01, acceptableBlur: 0.02).far == .infinity)
    }

    @Test("Points at the focus distance are sharp; blur grows either side")
    func blur() {
        #expect(Optics.blurDiameter(focalLength: 50, stop: 2, focus: 2, distance: 2) < 1e-9)
        #expect(Optics.blurDiameter(focalLength: 50, stop: 2, focus: 2, distance: 4) > Optics.blurDiameter(focalLength: 50, stop: 2, focus: 2, distance: 2.5))
    }

    @Test("A dolly zoom keeps the subject the same height")
    func dollyZoom() {
        let far = Optics.matchedDistance(from: 2, focalLength: 25, to: 75)
        #expect(abs(Optics.imageHeight(objectHeight: 1, distance: 2, focalLength: 25) - Optics.imageHeight(objectHeight: 1, distance: far, focalLength: 75)) < 0.4)
        #expect(Optics.facialDistortion(distance: 0.5) > Optics.facialDistortion(distance: 3))
    }
}

@Suite("Exposure") struct ExposureTests {
    @Test("Each control moves exposure by the stops a camera team expects")
    func stops() {
        let base = ExposureSettings(tStop: 2.8, shutterAngle: 180, frameRate: 24, exposureIndex: 800, neutralDensity: 0)
        func change(_ edit: (inout ExposureSettings) -> Void) -> Double { var e = base; edit(&e); return base.stops(to: e) }
        #expect(abs(change { $0.tStop = 5.6 } + 2) < 0.01)
        #expect(abs(change { $0.exposureIndex = 1600 } - 1) < 0.01)
        #expect(abs(change { $0.neutralDensity = 3 } + 3) < 0.01)
        #expect(abs(change { $0.shutterAngle = 90 } + 1) < 0.01)
        #expect(abs(change { $0.frameRate = 48 } + 1) < 0.01)
    }

    @Test("A light meter and the picture agree on middle grey")
    func meter() {
        var e = ExposureSettings()
        e.tStop = Exposure.meteredStop(lux: 600, settings: e)
        #expect(abs(Exposure.stopsFromMiddleGrey(600 / .pi * Exposure.middleGrey * e.luminanceScale)) < 0.1)
    }

    @Test("172.8 degrees removes 50 Hz flicker at 24 frames a second; 144 also works")
    func flicker() {
        #expect(Exposure.flicker(shutterAngle: 172.8, frameRate: 24, mains: 50, lampDepth: 0.9) < 0.005)
        #expect(Exposure.flicker(shutterAngle: 200, frameRate: 24, mains: 50, lampDepth: 0.9) > 0.03)
        #expect(abs(Exposure.flickerFreeAngle(near: 180, frameRate: 24, mains: 50) - 172.8) < 0.01)
        // 60 Hz lamps pulse 120 times a second: 144° and 216° are equally near.
        #expect([144, 216].contains(Exposure.flickerFreeAngle(near: 180, frameRate: 24, mains: 60).rounded()))
    }
}

@Suite("Colour") struct ColourTests {
    @Test("White balance turns its own lamp neutral", arguments: [2700.0, 3200, 4300, 5600, 6500])
    func balance(kelvin: Double) {
        let c = ColorScience.whiteBalance(kelvin: kelvin) * ColorScience.lampColor(kelvin: kelvin)
        #expect(abs(c.x - c.y) < 0.02 && abs(c.z - c.y) < 0.02)
    }

    @Test("Tungsten is redder than daylight")
    func lamps() {
        let warm = ColorScience.lampColor(kelvin: 3200), cool = ColorScience.lampColor(kelvin: 6500)
        #expect(warm.x / warm.z > cool.x / cool.z * 1.5)
    }

    @Test("Log and display curves undo themselves", arguments: [0.001, 0.02, 0.18, 1, 8])
    func curves(x: Double) {
        #expect(abs(ColorScience.logDecode(ColorScience.logEncode(x)) - x) < x * 1e-6 + 1e-9)
        if x <= 1 { #expect(abs(ColorScience.displayDecode(ColorScience.displayEncode(x)) - x) < 1e-6) }
    }

    @Test("Hue, saturation and value survive a round trip")
    func hsv() {
        for hue in stride(from: 0.0, to: 360, by: 24) {
            let back = ColorScience.hsv(ColorScience.rgb(hue: hue, saturation: 0.6, value: 0.8))
            #expect(ColorScience.hueDistance(back.hue, hue) < 1e-6 && abs(back.saturation - 0.6) < 1e-9 && abs(back.value - 0.8) < 1e-9)
        }
        #expect(ColorScience.hueDistance(350, 10) == 20)
    }

    @Test("A neutral grade changes nothing")
    func neutralGrade() {
        let c = RGB(0.3, 0.45, 0.6)
        #expect(simd_distance(Grade.neutral.apply(toLog: c), c) < 1e-9)
    }
}

@Suite("Composition and coverage") struct CompositionTests {
    func subject(x: Double, top: Double, chin: Double, gaze: Double = 0) -> FrameSubject {
        FrameSubject(headTop: SIMD2(x, top), chin: SIMD2(x, chin), eyes: SIMD2(x, (top + chin) / 2), feet: SIMD2(x, 2), gaze: gaze, distance: 2)
    }

    @Test("Shot sizes cover every distance without gaps")
    func sizes() {
        for (a, b) in zip(ShotSize.allCases, ShotSize.allCases.dropFirst()) { #expect(a.headsInFrame.upperBound == b.headsInFrame.lowerBound) }
        #expect(ShotSize.classify(headsInFrame: 1.8) == .closeUp)
        for size in ShotSize.allCases { #expect(ShotSize.classify(headsInFrame: size.idealHeads) == size) }
    }

    @Test("Looking room belongs in front of the eyes")
    func leadRoom() {
        #expect(Composition.leadRoom(subject(x: 0.34, top: 0.1, chin: 0.4, gaze: 0.8)) > 0.9)
        #expect(Composition.leadRoom(subject(x: 0.75, top: 0.1, chin: 0.4, gaze: 0.8)) < 0.2)
    }

    @Test("Crossing the line changes sides, and small moves are jump cuts")
    func line() {
        let a = SIMD2(0.0, 0.0), b = SIMD2(2.0, 0.0)
        #expect(Coverage.side(ofLineFrom: a, to: b, camera: SIMD2(1, 3)) == -Coverage.side(ofLineFrom: a, to: b, camera: SIMD2(1, -3)))
        #expect(Coverage.isJumpCut(angle: 12, from: .medium, to: .mediumCloseUp))
        #expect(!Coverage.isJumpCut(angle: 45, from: .medium, to: .medium))
        #expect(!Coverage.isJumpCut(angle: 5, from: .wide, to: .closeUp))
    }

    @Test("A smooth push scores above a shaky one")
    func moves() {
        let aims = [SIMD3<Double>](repeating: SIMD3(0, 0, -1), count: 90)
        let smooth = (0 ..< 90).map { SIMD3<Double>(0, 1.6, -Ease.smooth(Double($0) / 89)) }
        let shaky = smooth.enumerated().map { $1 + SIMD3(0, 0, $0.isMultiple(of: 2) ? 0.02 : -0.02) }
        let good = MoveAnalysis(positions: smooth, aims: aims, sampleRate: 30).smoothness
        let poor = MoveAnalysis(positions: shaky, aims: aims, sampleRate: 30).smoothness
        #expect(good > 0.85)
        #expect(poor < good - 0.3)
    }
}

@Suite("Light and sun") struct LightTests {
    @Test("Twice as far is a quarter as bright")
    func inverseSquare() {
        #expect(abs(Photometry.illuminance(candela: 1000, distance: 2) / Photometry.illuminance(candela: 1000, distance: 4) - 4) < 1e-9)
        #expect(Photometry.apparentSize(width: 1, distance: 1) > Photometry.apparentSize(width: 1, distance: 3))
        #expect(Photometry.penumbra(sourceSize: 1, sourceToObject: 2, objectToSurface: 1) > Photometry.penumbra(sourceSize: 0.1, sourceToObject: 2, objectToSurface: 1))
    }

    @Test("The sun rises in the east, stands south at noon, and warms as it sets")
    func sun() {
        let model = SunModel()
        #expect(model.position(hour: 7).azimuth < 120)
        #expect(abs(model.position(hour: 12).azimuth - 180) < 2)
        #expect(model.position(hour: 23).altitude < 0)
        #expect(SunModel.sunKelvin(altitude: 5) < SunModel.sunKelvin(altitude: 50) - 1000)
        #expect(SunModel.sunIlluminance(altitude: 60) > 80000)
    }
}
