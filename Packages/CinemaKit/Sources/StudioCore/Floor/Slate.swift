import FilmScience
import Foundation
import simd
import StageModel
import Wording

public extension FloorWorld {
    /// Where somebody stands with a slate, how high they hold it and how far to their left, so that the camera can read all of it.
    func slatePost() -> (place: SIMD2<Float>, facing: Float, height: Float, shift: Float) {
        // The board fills less than two thirds of the picture, so a long lens wants it further away: next to the face.
        let high = 2 * Float(tan(camera.verticalFieldOfView / 2)), gap = min(4, max(1.1, 0.24 / (0.62 * high) + 0.36))
        let lens = SIMD2(camera.position.x, camera.position.z), flat = SIMD2(camera.forward.x, camera.forward.z)
        let ahead = simd_length(flat) > 0.01 ? simd_normalize(flat) : SIMD2(0, -1), right = SIMD2(-ahead.y, ahead.x)
        // Straight in front of the lens, or as near to that as the actors leave room for.
        func isFree(_ p: SIMD2<Float>) -> Bool { floor.ground.isFree(p) && !inScene.contains { name in floor[name].map { simd_distance($0.place, p) < 0.55 } ?? false } }
        let half = Float(tan(camera.horizontalFieldOfView / 2))
        var best: (place: SIMD2<Float>, side: Float, cost: Float)?
        for far in [gap, gap + 0.2, gap - 0.14, gap + 0.45, gap - 0.22, gap - 0.36] {
            for side in [Float(0), 0.18, -0.18, 0.36, -0.36, 0.52, -0.52, 0.68, -0.68] {
                let place = lens + ahead * far + right * side
                guard isFree(place) else { continue }
                // With long arms the board is nearer to the middle than whoever holds it.
                let off = max(0, abs(side) - 0.3), board = far - 0.36
                // A small board can be read, and one that is cut off cannot. So rather a step too far away than one too near.
                let depth: Float = far < gap ? (gap - far) * 2.2 : (far - gap) * 0.7
                let cost = abs(side) * 0.8 + depth + max(0, off + 0.16 - half * board) * 6
                if cost < best?.cost ?? .infinity { best = (place, side, cost) }
            }
        }
        let place = best?.place ?? floor.ground.nearest(lens + ahead * gap), shift = -min(0.3, max(-0.3, best?.side ?? 0))
        // The board is 22 cm high and stands on its foot.
        let reach = max(0.3, simd_dot(place - lens, ahead) - 0.36), middle = camera.position.y + tan(camera.pitch) * reach
        return (place, Walker.angle(from: .zero, to: -ahead), min(1.72, max(0.75, middle - 0.13 - floor.ground.height(at: place))), shift)
    }

    static func slate(at height: Float, shift: Float = 0, writing: [String] = []) -> Held {
        Held(Exhibit(id: "slate", item: "slate", model: (["clapper"] + writing).joined(separator: "|")), at: SIMD3(shift, height, 0.36), hands: [SIMD3(0.135, 0.06, 0), SIMD3(-0.135, 0.06, 0)], edge: SIMD3(0, 1, 0))
    }

    /// In a dark scene somebody lights the slate with a torch, or nobody can read it in the cutting room.
    func torch(on place: SIMD2<Float>, height: Float) -> FilmLight {
        let right = camera.orientation.act(SIMD3<Float>(1, 0, 0)), board = over(place, height + 0.1)
        var light = FilmLight(id: "hand.torch", name: "Torch", fixture: "pocket", position: camera.position + right * 0.28 + SIMD3(0, 0.16, 0), target: board)
        let reach = Double(simd_distance(light.position, board))
        light.dimmer = min(1, Gaffer.lux(stops: -1.4, camera: camera) / max(light.illuminance(at: reach), 1e-3))
        return light
    }
}
