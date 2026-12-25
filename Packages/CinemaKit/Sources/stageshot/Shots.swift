import FilmScience
import StageEngine
import StageModel
import simd

struct Shot {
    var state: StageState
    var performance: Performance?
    var time = 2.0
    var grade = Grade(look: "ember", lookStrength: 1)
    var viewer: CameraState?

    static let women: Set<String> = ["mara", "ines", "ruth"]

    /// "head.ines": one of the company close up, lit from the front, the side and behind, to judge hair and skin.
    static func headshot(_ name: String, height: (String) -> Float?) -> Shot? {
        guard name.hasPrefix("head."), case let cast = String(name.dropFirst(5)), let tall = height(cast) else { return nil }
        let eyes = tall - 0.12
        var camera = CameraState(position: SIMD3(0.75, eyes + 0.1, 1.25), focalLength: 60, exposure: ExposureSettings(tStop: 4), whiteBalance: 5600, aspect: .academy)
        camera.aim(at: SIMD3(0, eyes, 0.02))
        camera.focusDistance = 1.4
        return Shot(state: StageState(
            set: Limbo.id, camera: camera,
            lights: [
                FilmLight(id: "key", name: "Key", fixture: "softbox", position: SIMD3(-1.0, tall + 0.6, 1.9), target: SIMD3(0, eyes, 0), dimmer: 0.26, kelvin: 5600),
                FilmLight(id: "fill", name: "Fill", fixture: "book", position: SIMD3(2.0, eyes, 1.4), target: SIMD3(0, eyes, 0), dimmer: 0.05, kelvin: 5600),
                FilmLight(id: "back", name: "Back", fixture: "fresnel650", position: SIMD3(-0.6, tall + 0.9, -1.9), target: SIMD3(0, eyes + 0.05, 0), dimmer: 0.35, kelvin: 4300),
            ],
            actors: [ActorState(id: "a", cast: cast, position: .zero, facing: 0.1)], atmosphere: Atmosphere(hour: 23, haze: 0)
        ),
        grade: Grade(look: "neutral"))
    }

    static let all: [String: @Sendable () -> Shot] = [
        "portrait": {
            var camera = CameraState(position: SIMD3(0.35, 1.62, 2.1), focalLength: 50, exposure: ExposureSettings(tStop: 2), whiteBalance: 4300)
            camera.aim(at: SIMD3(0, 1.62, 0))
            camera.focusDistance = 2.05
            return Shot(state: StageState(
                set: Limbo.id, camera: camera,
                lights: [
                    FilmLight(id: "key", name: "Key", fixture: "softbox", position: SIMD3(-1.6, 2.2, 1.5), target: SIMD3(0, 1.6, 0), dimmer: 0.12, kelvin: 4300),
                    FilmLight(id: "back", name: "Back", fixture: "fresnel650", position: SIMD3(1.4, 2.5, -1.6), target: SIMD3(0, 1.6, 0), dimmer: 0.1),
                ],
                actors: [ActorState(id: "a", cast: "theo", position: .zero, facing: 0.1)], atmosphere: Atmosphere(hour: 23, haze: 0)
            ))
        },
        "face": {
            var camera = CameraState(position: SIMD3(0.15, 1.68, 1.0), focalLength: 65, exposure: ExposureSettings(tStop: 4), whiteBalance: 5600, aspect: .wide)
            camera.aim(at: SIMD3(0, 1.68, 0.05))
            camera.focusDistance = 0.88
            return Shot(state: StageState(
                set: Limbo.id, camera: camera,
                lights: [
                    FilmLight(id: "key", name: "Key", fixture: "softbox", position: SIMD3(-1.5, 2.2, 1.5), target: SIMD3(0, 1.6, 0), dimmer: 0.2, kelvin: 5600),
                    FilmLight(id: "fill", name: "Fill", fixture: "book", position: SIMD3(1.8, 1.7, 1.6), target: SIMD3(0, 1.6, 0), dimmer: 0.03, kelvin: 5600),
                    FilmLight(id: "back", name: "Back", fixture: "fresnel650", position: SIMD3(1.4, 2.5, -1.6), target: SIMD3(0, 1.6, 0), dimmer: 0.1),
                ],
                actors: [ActorState(id: "a", cast: "theo", position: .zero, facing: 0.1)], atmosphere: Atmosphere(hour: 23, haze: 0)
            ),
            grade: Grade(look: "neutral"))
        },
        "body": {
            var camera = CameraState(position: SIMD3(0.4, 1.3, 4.6), focalLength: 40, exposure: ExposureSettings(tStop: 2.8), whiteBalance: 5000, aspect: .academy)
            camera.aim(at: SIMD3(0, 1.0, 0))
            camera.focusDistance = 4.6
            return Shot(state: StageState(
                set: Limbo.id, camera: camera,
                lights: [
                    FilmLight(id: "key", name: "Key", fixture: "softbox", position: SIMD3(-2, 2.6, 2.4), target: SIMD3(0, 1.2, 0), dimmer: 0.3, kelvin: 5600),
                    FilmLight(id: "back", name: "Back", fixture: "daylight1200", position: SIMD3(2, 3, -2.4), target: SIMD3(0, 1.4, 0), dimmer: 0.06),
                ],
                actors: [ActorState(id: "a", cast: "theo", position: .zero, facing: 0.3)], atmosphere: Atmosphere(hour: 23, haze: 0.2)
            ),
            grade: Grade(look: "neutral"))
        },
        "mirror": {
            var camera = CameraState(position: SIMD3(1.32, 1.6, -0.75), family: .modern, focalLength: 40, exposure: ExposureSettings(tStop: 2.8, exposureIndex: 800, neutralDensity: 1.2), whiteBalance: 4600, aspect: .scope)
            camera.aim(at: SIMD3(1.68, 1.58, -2.95))
            camera.focusDistance = 3.3
            return Shot(state: StageState(set: "living", camera: camera, actors: [
                ActorState(id: "a", cast: "mara", position: SIMD3(1.8, 0, -1.95), facing: 3.3), ActorState(id: "b", cast: "julian", position: SIMD3(1.0, 0, 0.6), facing: 2.7),
            ], atmosphere: Atmosphere(hour: 16, haze: 0.15)))
        },
        "office": {
            var camera = CameraState(position: SIMD3(0.2, 1.5, 4.6), family: .modern, focalLength: 32, exposure: ExposureSettings(tStop: 2.8, exposureIndex: 800, neutralDensity: 0), whiteBalance: 3400, aspect: .scope)
            camera.aim(at: SIMD3(0.1, 1.25, -1))
            camera.focusDistance = 5
            return Shot(state: StageState(set: "office", camera: camera, lights: [
                    FilmLight(id: "moon", name: "Window", fixture: "daylight1200", position: SIMD3(-1.6, 3.4, -6), target: SIMD3(0.4, 0.6, 0), dimmer: 0.12, beam: 30),
                ], actors: [ActorState(id: "a", cast: "walter", position: SIMD3(0.55, 0, -1.75), facing: 0), ActorState(id: "b", cast: "ines", position: SIMD3(-0.75, 0, 0.1), facing: 2.6)],
                atmosphere: Atmosphere(hour: 23, haze: 0.5)))
        },
        "officeclose": {
            var camera = CameraState(position: SIMD3(0.9, 1.55, 1.0), family: .modern, focalLength: 75, exposure: ExposureSettings(tStop: 2, exposureIndex: 800, neutralDensity: 0), whiteBalance: 3400, aspect: .scope)
            camera.aim(at: SIMD3(0.55, 1.6, -1.75))
            camera.focusDistance = 2.6
            return Shot(state: StageState(set: "office", camera: camera, lights: [
                    FilmLight(id: "key", name: "Key", fixture: "panel", position: SIMD3(-1.2, 2.2, -0.6), target: SIMD3(0.55, 1.6, -1.75), dimmer: 0.05, kelvin: 3200),
                ], actors: [ActorState(id: "a", cast: "walter", position: SIMD3(0.55, 0, -1.75), facing: 0)],
                atmosphere: Atmosphere(hour: 23, haze: 0.45)))
        },
        "living": {
            var camera = CameraState(position: SIMD3(1.2, 1.5, 4.8), family: .modern, focalLength: 28, exposure: ExposureSettings(tStop: 4, exposureIndex: 800, neutralDensity: 2), whiteBalance: 5600, aspect: .scope)
            camera.aim(at: SIMD3(-0.2, 1.2, -1))
            camera.focusDistance = 5
            return Shot(state: StageState(set: "living", camera: camera, lights: [
                    FilmLight(id: "sun", name: "Sun", fixture: "daylight4k", position: SIMD3(-7, 4.2, 1.5), target: SIMD3(0, 0.6, -0.5), dimmer: 0.8, beam: 30),
                ], actors: [ActorState(id: "a", cast: "mara", position: SIMD3(-0.6, 0, -1.0), facing: 0.6), ActorState(id: "b", cast: "sam", position: SIMD3(1.0, 0, 0.6), facing: -2.4)],
                atmosphere: Atmosphere(hour: 10, haze: 0.3)), grade: Grade(look: "meadow"))
        },
        "alley": {
            var camera = CameraState(position: SIMD3(0.6, 1.4, 5.5), family: .anamorphic, focalLength: 28, exposure: ExposureSettings(tStop: 2, exposureIndex: 800, neutralDensity: 0), whiteBalance: 3600, aspect: .scope)
            camera.aim(at: SIMD3(0, 1.7, -4))
            camera.focusDistance = 6.5
            return Shot(state: StageState(set: "alley", camera: camera, lights: [
                    FilmLight(id: "moon", name: "Moon", fixture: "daylight4k", position: SIMD3(1.5, 9, 6), target: SIMD3(0, 0, -4), dimmer: 0.05),
                ], actors: [ActorState(id: "a", cast: "theo", position: SIMD3(-0.4, 0, -1.5), facing: 0.2)],
                atmosphere: Atmosphere(hour: 23, haze: 0.5, wetness: 0.9)))
        },
        "desert": {
            var camera = CameraState(position: SIMD3(-2.5, 1.5, 7), family: .modern, focalLength: 32, exposure: ExposureSettings(tStop: 5.6, exposureIndex: 800, neutralDensity: 4), whiteBalance: 5600, aspect: .scope)
            camera.aim(at: SIMD3(0.2, 1.5, -3))
            camera.focusDistance = 6.5
            return Shot(state: StageState(set: "desert", camera: camera, lights: [],
                                          actors: [ActorState(id: "a", cast: "ruth", position: SIMD3(0.7, 0, 0.5), facing: -0.3), ActorState(id: "b", cast: "otis", position: SIMD3(-0.9, 0, 0.2), facing: 0.7)],
                                          atmosphere: Atmosphere(hour: 17.4, cloud: 0.3, haze: 0.15)), grade: Grade(look: "meadow"))
        },
        "stage": {
            var camera = CameraState(position: SIMD3(0.5, 1.6, 6), family: .modern, focalLength: 28, exposure: ExposureSettings(tStop: 2.8, exposureIndex: 800, neutralDensity: 0), whiteBalance: 4800, aspect: .wide)
            camera.aim(at: SIMD3(0, 1.6, 0))
            camera.focusDistance = 5.5
            return Shot(state: StageState(set: "stage", camera: camera, lights: [],
                                          actors: [ActorState(id: "a", cast: "julian", position: SIMD3(0, 0, 0.6), facing: 0)], atmosphere: Atmosphere(hour: 12, haze: 0)), grade: Grade(look: "neutral"))
        },
        // Clean background plates for the compositing lessons: no actors, deep focus.
        "plate_desert": {
            var camera = CameraState(position: SIMD3(-1.5, 1.6, 6), family: .modern, focalLength: 28, exposure: ExposureSettings(tStop: 11, exposureIndex: 800, neutralDensity: 3), whiteBalance: 5600, aspect: .wide)
            camera.aim(at: SIMD3(0.4, 1.9, -4))
            camera.focusDistance = 9
            return Shot(state: StageState(set: "desert", camera: camera, lights: [], actors: [], atmosphere: Atmosphere(hour: 17.2, cloud: 0.35, haze: 0.12)), grade: Grade(look: "neutral"))
        },
        "plate_alley": {
            var camera = CameraState(position: SIMD3(0.5, 1.55, 6.4), family: .modern, focalLength: 28, exposure: ExposureSettings(tStop: 4, exposureIndex: 3200, neutralDensity: 0), whiteBalance: 3800, aspect: .wide)
            camera.aim(at: SIMD3(0, 1.8, -4))
            camera.focusDistance = 7
            return Shot(state: StageState(set: "alley", camera: camera, lights: [
                FilmLight(id: "moonlight", name: "Moon", fixture: "daylight4k", position: SIMD3(1.5, 9, 6), target: SIMD3(0, 0, -4), dimmer: 0.05),
            ], actors: [], atmosphere: Atmosphere(hour: 23, haze: 0.4, wetness: 0.9)), grade: Grade(look: "neutral"))
        },
    ]
}
