import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// What a camera team loads into the van for a whole film. Every scene keeps its own light, and this decides what it is seen with.
public struct CameraPackage: Codable, Hashable, Sendable {
    public var sensor: String
    public var family: LensFamily
    public var aspect: FrameAspect
    public var stop: Double
    public var shutter: Double
    /// The sensitivity that the camera likes best. Where the light is not enough, it has to go higher.
    public var sensitivity: Double
    /// Strength of a diffusion filter in front of the lens.
    public var diffusion: Double
    public var look: String

    /// What is on the camera already.
    public init(_ camera: CameraState, look: String) {
        (sensor, family, aspect) = (camera.sensor, camera.family, camera.aspect)
        (stop, shutter, sensitivity) = (Self.nearest(camera.exposure.tStop, Self.stops), Self.nearest(camera.exposure.shutterAngle, Self.shutters), Self.nearest(camera.exposure.exposureIndex, Self.sensitivities))
        diffusion = Self.nearest(camera.diffusion, Self.diffusions)
        self.look = look
    }

    public static let stops: [Double] = [1.4, 2, 2.8, 4, 5.6, 8]
    public static let shutters: [Double] = [45, 90, 180, 270]
    public static let sensitivities: [Double] = [200, 400, 800, 1600, 3200]
    public static let diffusions: [Double] = [0, 0.25, 0.5, 1]

    private static func nearest(_ value: Double, _ all: [Double]) -> Double {
        func gap(_ other: Double) -> Double {
            let ratio: Double = (other + 0.01) / (value + 0.01)
            return abs(log2(ratio))
        }
        return all.min { gap($0) < gap($1) } ?? value
    }

    /// No lens opens further than it can.
    public var widest: Double { max(stop, family.widestStop) }

    /// Puts the package on a camera that was set for a scene. The picture stays as large and as bright as it was: another
    /// lens fits the other sensor, and glass or sensitivity makes up for the light.
    /// `isLit` stands for a crew that puts up as many lamps as the package needs, so that nothing but the package is different.
    public func load(_ camera: CameraState, isLit: Bool = false) -> CameraState {
        var c = camera
        c.refit(sensor: sensor, family: family, aspect: aspect)
        c.diffusion = diffusion
        c.exposure = expose(camera.exposure, isLit: isLit)
        return c
    }

    /// The same brightness with other numbers.
    public func expose(_ old: ExposureSettings, isLit: Bool = false) -> ExposureSettings {
        var e = ExposureSettings(tStop: widest, shutterAngle: shutter, frameRate: old.frameRate, exposureIndex: sensitivity, neutralDensity: 0)
        let over: Double = old.stops(to: e)
        // Less than no glass is more light.
        if over >= 0 || isLit { e.neutralDensity = over } else { e.exposureIndex = sensitivity * pow(2, -over) }
        return e
    }

    /// Settings of the camera that somebody can choose one by one.
    public enum Part: String, CaseIterable, Identifiable, Sendable {
        case sensor, family, stop, shutter, sensitivity, diffusion, aspect, look

        public var id: String { rawValue }
        public var name: String {
            switch self {
            case .sensor: "Sensor"
            case .family: "Lenses"
            case .stop: "Iris"
            case .shutter: "Shutter"
            case .sensitivity: "ISO"
            case .diffusion: "Diffusion"
            case .aspect: "Shape of the picture"
            case .look: "Look|of a film"
            }
        }

        /// What it does to a picture, for somebody who has never held a camera.
        public var note: String {
            switch self {
            case .sensor: "A larger sensor needs a longer lens for the same picture, and then less of it is sharp."
            case .family: "Every family of lenses draws lights, edges and skin in its own way."
            case .stop: "An open iris makes the background soft. A closed one keeps more sharp, but it needs more light."
            case .shutter: "A short shutter makes movement hard and nervous. A long one makes it soft and dreamy."
            case .sensitivity: "Low is clean, but it needs much light. High sees in the dark, and shows noise."
            case .diffusion: "A soft filter before the lens. Lights glow, and skin looks smoother."
            case .aspect: "Tall is good for faces. Wide is good for landscapes and for two people."
            case .look: "The colours of the finished film, as the laboratory would give them back."
            }
        }

        /// How many ways there are to set it.
        public var count: Int { CameraPackage.values(self).count }
    }

    /// Everything that one part can be, as somebody reads it.
    public static func values(_ part: Part) -> [String] {
        switch part {
        case .sensor: SensorFormat.all.map(\.name.said)
        case .family: LensFamily.allCases.map(\.name.said)
        case .stop: stops.map { numerals(Exposure.name(ofStop: $0)) }
        case .shutter: shutters.map { numeral($0, digits: 0, unit: "°") }
        case .sensitivity: sensitivities.map { numeral(Int($0)) }
        case .diffusion: ["None|of a filter", "A little|of a filter", "Half|of a filter", "Full|of a filter"].map(\.said)
        case .aspect: FrameAspect.allCases.map { numerals($0.name) }
        case .look: FilmLook.all.map(\.name.said)
        }
    }

    /// Which of its values a part has, counted from nought.
    public subscript(part: Part) -> Int {
        get {
            switch part {
            case .sensor: SensorFormat.all.firstIndex { $0.id == sensor } ?? 1
            case .family: LensFamily.allCases.firstIndex(of: family) ?? 0
            case .stop: Self.stops.firstIndex(of: stop) ?? 2
            case .shutter: Self.shutters.firstIndex(of: shutter) ?? 2
            case .sensitivity: Self.sensitivities.firstIndex(of: sensitivity) ?? 2
            case .diffusion: Self.diffusions.firstIndex(of: diffusion) ?? 0
            case .aspect: FrameAspect.allCases.firstIndex(of: aspect) ?? 0
            case .look: FilmLook.all.firstIndex { $0.id == look } ?? 0
            }
        }
        set {
            guard newValue >= 0, newValue < part.count else { return }
            switch part {
            case .sensor: sensor = SensorFormat.all[newValue].id
            case .family: family = LensFamily.allCases[newValue]
            case .stop: stop = Self.stops[newValue]
            case .shutter: shutter = Self.shutters[newValue]
            case .sensitivity: sensitivity = Self.sensitivities[newValue]
            case .diffusion: diffusion = Self.diffusions[newValue]
            case .aspect: aspect = FrameAspect.allCases[newValue]
            case .look: look = FilmLook.all[newValue].id
            }
        }
    }

    /// The parts in which two packages differ.
    public func differs(from other: CameraPackage) -> [Part] { Part.allCases.filter { self[$0] != other[$0] } }
}

public extension CameraState {
    /// Another sensor or other lenses behind the same picture: the lens becomes longer or shorter, and the camera stays where it is.
    mutating func refit(sensor: String, family: LensFamily, aspect: FrameAspect? = nil) {
        // How wide a picture is belongs to its shape. The height of a face in it stays the same.
        let before: Double = verticalFieldOfView
        (self.sensor, self.family) = (sensor, family)
        if let aspect { self.aspect = aspect }
        let gate = format.gate(aspect: self.aspect.rawValue, squeeze: family.squeeze)
        focalLength = Optics.focalLength(fieldOfView: before, gate: gate.height)
        focusDistance = max(focusDistance, family.closestFocus)
    }
}

/// What a camera test finds out about one package in one picture, in numbers that a crew can plan with.
public struct CameraReport: Hashable, Sendable {
    public var lens: Double
    /// Metres from the lens between which everything is sharp.
    public var near: Double
    public var far: Double
    /// The sensitivity that the light of the scene really asks for.
    public var index: Double
    /// Stops of light that are missing for the sensitivity somebody wanted, or that glass has to take away.
    public var missing: Double

    public init(_ package: CameraPackage, on camera: CameraState) {
        let c = package.load(camera)
        lens = c.focalLength
        let sharp = Optics.depthOfField(focalLength: c.focalLength, stop: c.exposure.tStop, focus: c.focusDistance, acceptableBlur: c.format.acceptableBlur)
        (near, far) = sharp
        index = c.exposure.exposureIndex
        missing = c.exposure.neutralDensity > 0 ? -c.exposure.neutralDensity : log2(c.exposure.exposureIndex / package.sensitivity)
    }

    /// How deep the sharp part is. Infinite when it goes to the horizon.
    public var depth: Double { far - near }

    /// The three things to know, in whole sentences.
    public var lines: [String] {
        var out = [say("For this picture you need a \(lens, digits: 0) mm lens.")]
        if !far.isFinite || depth > 20 {
            out.append(say("Everything from \(DistanceFormat.metres(near)) to the horizon is sharp."))
        } else {
            out.append(depth < 1 ? say("Only \(depth * 100, digits: 0) cm are sharp. The focus puller has to be good.") : say("\(DistanceFormat.metres(depth)) are sharp."))
        }
        if missing > 0.4 {
            let tens: Double = (index / 10).rounded()
            out.append(say("You need \(missing, digits: 1) stops more light. Without it the camera goes up to ISO \(numeral(Int(tens) * 10)), and you see noise."))
        } else if missing < -0.4 {
            out.append(say("There is \(-missing, digits: 1) stops too much light. An ND filter takes it away."))
        } else {
            out.append(say("The light of the scene is just right for it."))
        }
        return out
    }
}

extension SceneWork {
    /// Puts the camera of the film into the scene, when somebody has chosen one.
    mutating func loadCamera() {
        guard let package else { return }
        state.camera = package.load(state.camera)
    }
}

public extension FilmProject {
    var package: CameraPackage? { scenes.first?.package }

    /// Takes a camera for the whole film. What the company has shot is shot again, and so is what the player shot: a picture
    /// from another camera would not cut with the rest.
    mutating func adopt(_ package: CameraPackage) {
        guard package != self.package else { return }
        for i in scenes.indices {
            scenes[i].package = package
            scenes[i].loadCamera()
            scenes[i].shots = []
            scenes[i].cuts = []
        }
        grade.look = package.look
        done.remove(.camera)
        done.remove(.editing)
        premiere = nil
    }

    /// Whether the player has shot something that would have to be shot again.
    var hasPlayersShots: Bool { scenes.contains(where: \.hasPlayersShots) }
}

/// A game with two pictures: the camera team has changed one thing between them, and the player says what it was.
public struct BlindTest: Sendable {
    public struct Round: Hashable, Sendable {
        public var first: CameraPackage
        public var second: CameraPackage
        public var answer: CameraPackage.Part
        /// Four things to choose from, the right one among them.
        public var options: [CameraPackage.Part]
    }

    public static let record = "bench.blind"
    public let rounds: [Round]

    /// Differences that somebody can see in a still picture. The shape of the picture would give itself away.
    static let visible: [CameraPackage.Part] = [.sensor, .family, .stop, .sensitivity, .diffusion, .look]

    public init(_ base: CameraPackage, seed: Int, count: Int = 5) {
        var dice = Dice(seed: UInt64(max(1, seed)))
        var start = base
        // From the middle of everything, so that there is room for a step that shows.
        (start.sensor, start.family, start.stop, start.shutter, start.sensitivity, start.diffusion) = (SensorFormat.super35.id, .modern, 2.8, 180, 400, 0)
        start.aspect = .wide
        rounds = Self.visible.shuffled(using: &dice).prefix(count).map { (part: CameraPackage.Part) -> Round in
            var first = start, second = start
            switch part {
            case .sensor: (first.sensor, second.sensor) = (SensorFormat.super16.id, SensorFormat.sixtyFive.id)
            case .family:
                second.family = .anamorphic
                (first.stop, second.stop) = (2, 2)
            case .stop: (first.stop, second.stop) = (8, 1.4)
            case .sensitivity: (first.sensitivity, second.sensitivity) = (200, 12800)
            case .diffusion: second.diffusion = 1
            case .look: second.look = start.look == "nitrate" ? "ember" : "silverline"
            case .shutter, .aspect: break
            }
            if dice.next() % 2 == 0 { swap(&first, &second) }
            let others = Self.visible.filter { $0 != part }.shuffled(using: &dice).prefix(3)
            return Round(first: first, second: second, answer: part, options: (Array(others) + [part]).shuffled(using: &dice))
        }
    }

    /// Where the pictures are taken: at night in the alley. Lamps far behind a face show what a lens makes of them, and the dark
    /// shows the noise. Not every scene of a film has both, and what is said about a picture has to be seen in it.
    public static let place = ScriptScene.named("reel2")

    public static func stage(cast: String, in manifest: SetManifest) -> StageState {
        var camera = AutoCrew.stock(for: place, manifest: manifest)
        camera.aspect = .wide
        let mark = place.mark("a", in: manifest)
        let actor = ActorState(id: "a", cast: cast, position: mark?.position ?? .zero, facing: mark?.facing ?? 0)
        return StageState(set: manifest.id, camera: camera, actors: [actor], atmosphere: place.atmosphere())
    }

    /// The crew lights the face and puts the camera in front of it, with all the lamps behind.
    public static func prepare(_ state: inout StageState, people: People, manifest: SetManifest) {
        AutoCrew.light(&state, people: people, manifest: manifest, mood: place.mood)
        guard let person = people["a"] else { return }
        // From a little below, so that the bulbs of the sign over the doors are in the picture beside the face.
        state.camera.focalLength = 50
        Operator.frame(&state.camera, on: person, heads: 2.6, angle: 10, raise: -0.4, eyes: SIMD2(0.34, 0.6))
    }

    /// Why one knows it, for afterwards.
    public static func proof(_ part: CameraPackage.Part) -> String {
        switch part {
        case .sensor: "Look at the background: with the large sensor it is much softer, although the face is as big as before."
        case .family: "Look at the lamps in the background: with ordinary lenses they are round, and anamorphic lenses make tall ovals of them."
        case .stop: "Look at the background: with the open iris it swims away, and with the closed one you could read it."
        case .sensitivity: "Look at the dark parts: in one of the pictures they are full of noise, like fine sand."
        case .diffusion: "Look at the bright spots: they glow, and the skin has lost its little lines."
        case .look: "Look at the colours: the light is the same, but the laboratory has made another film of it."
        case .shutter, .aspect: ""
        }
    }

    public static func score(right: Int, of count: Int) -> Int { count == 0 ? 0 : Int((Double(right) / Double(count) * 100).rounded()) }
}
