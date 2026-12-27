import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// Everything the game can measure about a setup at one moment.
public struct StageReading: Sendable {
    public var state: StageState
    public var people: [String: Landmarks]
    public var meters: [String: MeterResult]
    public var scope: ScopeImage?
    public var grade = Grade.neutral
    public var key: KeySettings?
    /// Lamps that belong to the set.
    public var practicals: [Practical] = []

    public init(state: StageState, people: [String: Landmarks], meters: [String: MeterResult] = [:], scope: ScopeImage? = nil) {
        self.state = state
        self.people = people
        self.meters = meters
        self.scope = scope
    }

    func framed(_ actor: String) -> FrameSubject? { people[actor]?.framed(by: state.camera) }

    /// The crew's own lamps and boards that have a corner in the picture. Stands do not count: the grips hide those.
    public var gearInShot: [String] {
        let geometry = CameraGeometry(state.camera)
        func shows(_ centre: SIMD3<Float>, _ turn: simd_quatf, _ width: Float, _ height: Float) -> Bool {
            // The frame round the cloth is a little larger than the cloth.
            let marks = (0 ... 24).map { (Float($0) / 24 - 0.5) * 1.08 }
            return marks.contains { x in
                marks.contains { y in
                    guard let p = geometry.project(centre + turn.act(SIMD3(x * width, y * height, 0))) else { return false }
                    return p.frame.x > 0 && p.frame.x < 1 && p.frame.y > 0 && p.frame.y < 1
                }
            }
        }
        let boards = state.grip.filter { shows($0.position, $0.orientation, $0.width, $0.height) }.map(\.id)
        return boards + state.lights.filter { shows($0.facePosition, $0.orientation, Float($0.faceSize.x), Float($0.faceSize.y)) }.map(\.id)
    }

    /// Meters every lighting goal needs: both cheeks and the front of each face.
    public static func meterRequests(_ people: [String: Landmarks]) -> [MeterRequest] {
        people.sorted { $0.key < $1.key }.flatMap { id, p -> [MeterRequest] in
            let side = simd_normalize(simd_cross(SIMD3(0, 1, 0), p.facing))
            let skin = (p.nose + p.chin) / 2 + p.facing * 0.01
            return [
                MeterRequest(id: "\(id).front", position: p.nose + p.facing * 0.04, normal: p.facing),
                MeterRequest(id: "\(id).left", position: skin + side * 0.07 + p.facing * 0.01, normal: simd_normalize(p.facing + side * 1.3)),
                MeterRequest(id: "\(id).right", position: skin - side * 0.07 + p.facing * 0.01, normal: simd_normalize(p.facing - side * 1.3)),
                MeterRequest(id: "\(id).back", position: p.headTop - p.facing * 0.1, normal: simd_normalize(-p.facing + SIMD3(0, 0.6, 0))),
            ]
        }
    }
}

/// A quantity that can be read off a setup.
public enum Metric: Hashable, Sendable {
    case headsInFrame(String)
    case headroom(String)
    case leadRoom(String)
    case thirds(String)
    case eyeX(String)
    case eyeY(String)
    /// Camera height above (+) or below (−) an actor's eyes, in metres.
    case heightAboveEyes(String)
    /// How far the camera stands off the line along which the first actor looks at the second, in degrees at the eyes.
    case offEyeline(String, String)
    case tilt
    case roll
    case distance(String)
    case focalLength
    case tStop
    case shutter
    case frameRate
    case sensitivity
    case neutralDensity
    /// How soft an actor's eyes are: under 1 is sharp.
    case softness(String)
    /// How soft a point at this distance from the camera is.
    case softnessAt(Double)
    /// Exposure of the lit side of a face, in stops from middle grey.
    case faceStops(String)
    /// Bright side of the face against dark side, as a ratio.
    case contrast(String)
    /// Light on the back of the head compared with the face, in stops.
    case rim(String)
    /// Angle of the strongest light round from the direction the face points, in degrees.
    case keyAngle(String)
    case keyElevation(String)
    /// Apparent size of the key from the actor's place, in degrees. Bigger is softer.
    case keySize(String)
    /// Camera white balance against the light on a face, in mired. 0 is neutral, positive looks warm.
    case warmth(String)
    /// 1 when the camera is on the same side of the line between two actors as a reference camera.
    case sameSide(String, String, SIMD2<Float>)
    /// Degrees the camera has moved round an actor from a reference position.
    case angleFrom(SIMD2<Float>, String)
    /// Heads in frame divided by a reference number of heads.
    case sizeRatio(String, Double)
    /// 1 when both eyes positions sit in frame.
    case inFrame(String)
    /// 1 when an actor can only be imagined.
    case offScreen(String)
    /// Rate of light flicker left in the picture with this mains frequency, 0…1.
    case flicker(mains: Double)
    /// Average brightness of the picture, in stops from middle grey.
    case pictureStops
    /// Share of the picture that is clipped, in percent.
    case clipped
    /// Spread between bright and dark parts of the picture, in stops.
    case pictureContrast
    /// Average picture colour: positive warm, negative cool.
    case pictureWarmth
    case haze
    case wetness
    case hour
    case aspect
    case lensFamily(LensFamily)
    case support(CameraSupport)
    /// Distance from an actor to the nearest set wall or mark, supplied by blocking lessons.
    case gap(String, String)
    /// Count of film lamps switched on.
    case lampsOn
    /// How many of the crew's own lamps and boards show in the picture.
    case gearInShot
    case wardrobeSaturation(String)
    /// Hue distance between an actor's clothes and a paint group, in degrees.
    case hueDistance(String, String)
    case paintBrightness(String)
    case struck(String)
    case powder(String)
    /// Share of the picture still showing green screen, in percent.
    case greenLeft
    case plateExposure
    case plateBlur
    case spill
    case pictureSaturation
    case gradeContrast
    case look(String)

    public func value(_ r: StageReading) -> Double? {
        let camera = r.state.camera
        switch self {
        case let .headsInFrame(a): return r.framed(a).map { 1 / $0.headHeight }
        case let .headroom(a): return r.framed(a).map(Composition.headroom)
        case let .leadRoom(a): return r.framed(a).map(Composition.leadRoom)
        case let .thirds(a): return r.framed(a).map(Composition.thirds)
        case let .eyeX(a): return r.framed(a).map(\.eyes.x)
        case let .eyeY(a): return r.framed(a).map(\.eyes.y)
        case let .heightAboveEyes(a): return r.people[a].map { Double(camera.position.y - $0.eyes.y) }
        case let .offEyeline(a, b):
            guard let p = r.people[a], let q = r.people[b] else { return nil }
            func flat(_ v: SIMD3<Float>) -> SIMD2<Double> { SIMD2(Double(v.x), Double(v.z)) }
            return Coverage.angleBetween(flat(camera.position), flat(q.eyes), subject: flat(p.eyes))
        case .tilt: return Double(camera.pitch) * 180 / .pi
        case .roll: return Double(camera.roll) * 180 / .pi
        case let .distance(a): return r.people[a].map { Double(simd_distance($0.eyes, camera.position)) }
        case .focalLength: return camera.focalLength
        case .tStop: return camera.exposure.tStop
        case .shutter: return camera.exposure.shutterAngle
        case .frameRate: return camera.exposure.frameRate
        case .sensitivity: return camera.exposure.exposureIndex
        case .neutralDensity: return camera.exposure.neutralDensity
        case let .softness(a): return r.framed(a).map { camera.softness(at: $0.distance) }
        case let .softnessAt(d): return camera.softness(at: d)
        case let .faceStops(a):
            guard let l = r.meters["\(a).left"], let q = r.meters["\(a).right"], let f = r.meters["\(a).front"] else { return nil }
            let lux = max(l.lux, q.lux, f.lux)
            return Exposure.stopsFromMiddleGrey(lux / .pi * Exposure.middleGrey * camera.exposure.luminanceScale)
        case let .contrast(a):
            guard let l = r.meters["\(a).left"]?.lux, let q = r.meters["\(a).right"]?.lux else { return nil }
            return max(l, q) / max(min(l, q), max(l, q) / 64, 1e-3)
        case let .rim(a):
            guard let b = r.meters["\(a).back"]?.lux, let f = r.meters["\(a).front"]?.lux else { return nil }
            return log2(max(b, 0.01) / max(f, 0.01))
        case let .keyAngle(a): return key(a, r).map { $0.azimuth }
        case let .keyElevation(a): return key(a, r).map { $0.elevation }
        case let .keySize(a): return key(a, r).map { $0.size }
        case let .warmth(a):
            guard let m = r.meters["\(a).front"], m.lux > 0.5 else { return nil }
            let c = ColorScience.whiteBalance(kelvin: camera.whiteBalance, tint: camera.tint) * m.colour
            // Mired shift from the red to blue ratio left after balancing.
            return log2(max(c.x, 1e-6) / max(c.z, 1e-6)) * 58
        case let .sameSide(a, b, reference):
            guard let p = r.people[a], let q = r.people[b] else { return nil }
            func flat(_ v: SIMD3<Float>) -> SIMD2<Double> { SIMD2(Double(v.x), Double(v.z)) }
            let side = Coverage.side(ofLineFrom: flat(p.eyes), to: flat(q.eyes), camera: flat(camera.position))
            let other = Coverage.side(ofLineFrom: flat(p.eyes), to: flat(q.eyes), camera: SIMD2<Double>(reference))
            return side == other ? 1 : 0
        case let .angleFrom(reference, a):
            guard let p = r.people[a] else { return nil }
            return Coverage.angleBetween(
                SIMD2(Double(camera.position.x), Double(camera.position.z)), SIMD2<Double>(reference), subject: SIMD2(Double(p.eyes.x), Double(p.eyes.z))
            )
        case let .sizeRatio(a, heads): return r.framed(a).map { 1 / $0.headHeight / heads }
        case let .inFrame(a): return r.framed(a).map { $0.isFramed ? 1 : 0 } ?? 0
        case let .offScreen(a): return r.framed(a).map { $0.isFramed ? 0 : 1 } ?? 1
        case let .flicker(mains):
            return Exposure.flicker(shutterAngle: camera.exposure.shutterAngle, frameRate: camera.exposure.frameRate, mains: mains, lampDepth: 0.9)
        case .pictureStops: return r.scope.map { PictureStatistics($0).averageStops }
        case .clipped: return r.scope.map { PictureStatistics($0).clippedPercent }
        case .pictureContrast: return r.scope.map { PictureStatistics($0).spread }
        case .pictureWarmth: return r.scope.map { PictureStatistics($0).warmth }
        case .haze: return r.state.atmosphere.haze
        case .wetness: return r.state.atmosphere.wetness
        case .hour: return r.state.atmosphere.hour
        case .aspect: return camera.aspect.rawValue
        case let .lensFamily(f): return camera.family == f ? 1 : 0
        case let .support(s): return camera.support == s ? 1 : 0
        case let .gap(a, b):
            guard let p = r.people[a], let q = r.people[b] else { return nil }
            return Double(simd_distance(SIMD2(p.feet.x, p.feet.z), SIMD2(q.feet.x, q.feet.z)))
        case .lampsOn: return Double(r.state.lights.count { $0.isOn && $0.dimmer > 0.01 })
        case .gearInShot: return Double(r.gearInShot.count)
        case let .wardrobeSaturation(a): return r.state.actor(a).map { ColorScience.hsv($0.wardrobe).saturation }
        case let .hueDistance(a, group):
            guard let clothes = r.state.actor(a)?.wardrobe, let paint = r.state.paint[group] else { return 0 }
            return ColorScience.hueDistance(ColorScience.hsv(clothes).hue, ColorScience.hsv(paint).hue)
        case let .paintBrightness(group): return ColorScience.hsv(r.state.paint[group] ?? .one).value
        case let .struck(item): return r.state.struck.contains(item) ? 1 : 0
        case let .powder(a): return r.state.actor(a)?.powder
        case .greenLeft: return r.scope.map { PictureStatistics($0).greenPercent }
        case .plateExposure: return r.key?.plateExposure
        case .plateBlur: return r.key?.plateBlur
        case .spill: return r.key?.spill
        case .pictureSaturation: return r.scope.map { PictureStatistics($0).saturation }
        case .gradeContrast: return r.grade.contrast
        case let .look(id): return r.grade.look == id ? r.grade.lookStrength : 0
        }
    }

    private func key(_ actor: String, _ r: StageReading) -> (azimuth: Double, elevation: Double, size: Double)? {
        guard let p = r.people[actor] else { return nil }
        var totals: [String: Double] = [:]
        for side in ["front", "left", "right"] {
            for (id, lux) in r.meters["\(actor).\(side)"]?.perLight ?? [:] { totals[id, default: 0] += lux }
        }
        guard let best = totals.filter({ $0.value > 0.5 }).max(by: { $0.value < $1.value })?.key else { return nil }
        var direction: SIMD3<Float>, width: Double
        if let lamp = r.state.lights.first(where: { $0.id == best }) {
            direction = lamp.facePosition - p.eyes
            width = max(lamp.faceSize.x, lamp.faceSize.y)
        } else if let board = r.state.grip.first(where: { $0.id == best }) {
            direction = board.position - p.eyes
            width = Double(max(board.width, board.height))
        } else if best == "sky.sun" {
            let (altitude, azimuth) = SunModel().position(hour: r.state.atmosphere.hour)
            let a = altitude * .pi / 180, z = azimuth * .pi / 180
            direction = SIMD3(Float(cos(a) * sin(z)), Float(sin(a)), Float(-cos(a) * cos(z))) * 100
            width = 1
        } else if let lamp = r.practicals.first(where: { $0.id == best }) {
            direction = lamp.position - p.eyes
            width = max(lamp.width, lamp.height)
        } else {
            return nil
        }
        let flat = SIMD2(direction.x, direction.z), face = SIMD2(p.facing.x, p.facing.z)
        let cosine = simd_dot(simd_normalize(flat), simd_normalize(face))
        return (
            Double(acos(min(max(cosine, -1), 1))) * 180 / .pi, Double(atan2(direction.y, simd_length(flat))) * 180 / .pi,
            Photometry.apparentSize(width: width, distance: Double(simd_length(direction))) * 180 / .pi
        )
    }

    /// The same, and what is on the camera by its name instead of a yes or a no.
    func text(_ v: Double, on camera: CameraState) -> String {
        switch self {
        case .lensFamily: camera.family.name.said
        case .support: camera.support.name.said
        default: text(v)
        }
    }

    /// The value the way a crew would say it, in the language of the game.
    public func text(_ v: Double) -> String {
        // What stands engraved on the gear is read the same way in every language.
        func gear(_ unit: String) -> String { String(format: "%.0f ", v) + unit }
        func f(_ digits: Int, _ unit: String = "") -> String { numeral(v, digits: digits, unit: unit) }
        switch self {
        case .headsInFrame: return ShotSize.classify(headsInFrame: v).name.said
        case .headroom, .leadRoom, .thirds, .eyeX, .eyeY, .haze, .wetness, .powder, .wardrobeSaturation, .paintBrightness, .flicker, .plateBlur, .spill,
             .pictureSaturation, .gradeContrast, .look: return say("\(v * 100, digits: 0)%")
        case .heightAboveEyes: return abs(v) < 0.05 ? say("eye level") : v > 0 ? say("\(v, digits: 1) m above") : say("\(-v, digits: 1) m below")
        case .tilt, .roll, .keyAngle, .keyElevation, .keySize, .angleFrom, .offEyeline, .hueDistance, .shutter: return f(0, "°")
        case .distance, .gap: return DistanceFormat.metres(v)
        case .focalLength: return gear("mm")
        case .tStop: return Exposure.name(ofStop: v)
        case .frameRate: return gear("fps")
        case .sensitivity: return gear("EI")
        case .neutralDensity: return v == 0 ? say("clear") : say("\(v, digits: 0) stops")
        case .softness, .softnessAt: return v < 1 ? say("sharp") : v < 2.5 ? say("a little soft") : v < 8 ? say("soft") : say("very soft")
        case .faceStops, .rim, .pictureStops, .pictureContrast, .plateExposure: return say("\(v, digits: 1, isSigned: true) stops")
        case .contrast: return f(1, ":1")
        case .warmth: return abs(v) < 12 ? say("neutral") : v > 0 ? say("warm") : say("cool")
        case .pictureWarmth: return abs(v) < 0.02 ? say("neutral") : v > 0 ? say("warm") : say("cool")
        case .sameSide: return v > 0.5 ? say("same side") : say("crossed!")
        case .sizeRatio: return f(1, "×")
        case .inFrame: return v > 0.5 ? say("in the picture") : say("out of shot")
        case .offScreen: return v > 0.5 ? say("out of shot") : say("in shot!")
        case .struck: return v > 0.5 ? say("taken away|a thing on the set") : say("still there|a thing on the set")
        case .lensFamily, .support: return v > 0.5 ? say("yes") : say("no")
        case .clipped, .greenLeft: return say("\(v, digits: 1)%")
        case .hour: return numerals(String(format: "%02d:%02d", Int(v), Int(v * 60) % 60))
        case .aspect: return f(2, ":1")
        case .lampsOn: return f(0)
        case .gearInShot: return v < 0.5 ? say("out of shot") : say("in shot!")
        }
    }
}

/// One thing a setup must achieve, checked live.
public struct Goal: Hashable, Sendable {
    public var phrase: Phrase
    public var metric: Metric
    public var range: ClosedRange<Double>

    public init(_ phrase: Phrase, _ metric: Metric, _ range: ClosedRange<Double>) {
        self.phrase = phrase
        self.metric = metric
        self.range = range
    }

    /// What a goal is known by. What a player reads is the phrase, said.
    public var label: String { phrase.english }

    public struct Result: Hashable, Sendable {
        public var isMet: Bool
        /// 1 when met, falling towards 0 the further away it is.
        public var closeness: Double
        public var reading: String

        public init(isMet: Bool, closeness: Double, reading: String) {
            self.isMet = isMet
            self.closeness = closeness
            self.reading = reading
        }
    }

    public func check(_ reading: StageReading) -> Result {
        guard let v = metric.value(reading), v.isFinite || v == .infinity else { return Result(isMet: false, closeness: 0, reading: "—") }
        let isMet = range.contains(v)
        let span = max(range.upperBound - range.lowerBound, abs(range.lowerBound) * 0.3, 0.05)
        let miss = v < range.lowerBound ? range.lowerBound - v : v - range.upperBound
        return Result(isMet: isMet, closeness: isMet ? 1 : max(0, 1 - miss / (span * 3)), reading: metric.text(v, on: reading.state.camera))
    }
}

/// Simple facts about a picture, from its scope.
public struct PictureStatistics: Hashable, Sendable {
    public var averageStops = 0.0
    public var clippedPercent = 0.0
    public var crushedPercent = 0.0
    /// 10th to 90th percentile, in stops.
    public var spread = 0.0
    public var warmth = 0.0
    public var saturation = 0.0
    public var greenPercent = 0.0

    public init(_ image: ScopeImage) {
        var values: [Double] = []
        var warm = 0.0, chroma = 0.0, clipped = 0, crushed = 0, green = 0
        for i in stride(from: 0, to: image.log.count, by: 8) {
            let c = RGB(Double(image.log[i]), Double(image.log[i + 1]), Double(image.log[i + 2])) / 255
            values.append(Exposure.stopsFromMiddleGrey(max(ColorScience.logDecode(ColorScience.luminance(c)), 1e-5)))
            let g = RGB(Double(image.graded[i]), Double(image.graded[i + 1]), Double(image.graded[i + 2])) / 255
            warm += g.x - g.z
            chroma += g.max() - g.min()
            if g.min() > 0.975 { clipped += 1 }
            if g.max() < 0.02 { crushed += 1 }
            if g.y > 0.16, g.y > max(g.x, g.z) * 1.35 { green += 1 }
        }
        guard !values.isEmpty else { return }
        values.sort()
        let n = Double(values.count)
        averageStops = values.reduce(0, +) / n
        spread = values[values.count * 9 / 10] - values[values.count / 10]
        clippedPercent = Double(clipped) / n * 100
        crushedPercent = Double(crushed) / n * 100
        warmth = warm / n
        saturation = chroma / n
        greenPercent = Double(green) / n * 100
    }
}
