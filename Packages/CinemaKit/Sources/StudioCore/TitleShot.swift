import FilmScience
import simd
import StageModel

/// What the game opens on: a man behind his desk at night, and the dark half of the room beside him for the words.
public enum TitleShot {
    /// Where the camera stands and where it looks. English begins on the left, so the people stand on the right, and the other
    /// way round in Persian. A picture is never mirrored for that: the camera goes to the other side of the desk.
    private static func place(isMirrored: Bool) -> (stand: SIMD3<Float>, heart: SIMD3<Float>) {
        isMirrored ? (SIMD3(2.1, 1.35, 3.6), SIMD3(1.5, 1.25, -1.2)) : (SIMD3(-1.35, 1.35, 3.6), SIMD3(-0.85, 1.25, -1.2))
    }

    public static func setup(_ manifest: SetManifest, isMirrored: Bool) -> Setup {
        let script = ScriptScene.named("reel1")
        var state = StageState(set: script.set, camera: AutoCrew.stock(for: script), actors: script.actors(cast: ScriptScene.defaultCast[script.id] ?? [:], manifest: manifest), atmosphere: script.atmosphere())
        state.camera.focalLength = 32
        state.camera.focusDistance = 5
        state.camera = camera(state.camera, isMirrored: isMirrored)
        return Setup(state: state, grade: Grade(look: "ember", lookStrength: 1))
    }

    /// - Parameter drift: From −1 to 1, how far the camera has slid to one side.
    public static func camera(_ from: CameraState, isMirrored: Bool, drift: Float = 0) -> CameraState {
        let (stand, heart) = place(isMirrored: isMirrored)
        var camera = from
        camera.position = stand + SIMD3(drift * 0.55, 0, -abs(drift) * 0.35)
        camera.aim(at: heart)
        return camera
    }
}
