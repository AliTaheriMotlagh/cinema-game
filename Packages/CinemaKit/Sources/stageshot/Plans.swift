import FilmScience
import Foundation
import simd
import StageBench
import StageEngine
import StageModel
import StudioCore

/// What somebody needs who has to find a place for something on a set.
enum Plans {
    /// stageshot plan SCENE [--step 0.25]: the floor from above. `#` is a wall or something heavy, `o` something that stands about, letters are the crew,
    /// `+` marks of the scene, `D` the door, and `,` what the film camera sees of the free floor.
    static func draw(_ scene: String) throws {
        let bench = try StageBench(quality: .balanced), day = try bench.day(scene, cast: "theo", seed: 1), world = day.world, plan = world.plan
        let step = option("step").flatMap(Float.init) ?? 0.25
        var low = SIMD2<Float>(repeating: .infinity), high = -low
        for post in plan.posts.values { low = simd_min(low, post.place); high = simd_max(high, post.place) }
        for thing in world.things { low = simd_min(low, SIMD2(thing.position.x, thing.position.z)); high = simd_max(high, SIMD2(thing.position.x, thing.position.z)) }
        for mark in world.manifest.marks { low = simd_min(low, SIMD2(mark.position.x, mark.position.z)); high = simd_max(high, SIMD2(mark.position.x, mark.position.z)) }
        low -= SIMD2(repeating: 1.5)
        high += SIMD2(repeating: 1.5)
        let view = CameraGeometry(day.film.shots.first?.take.camera(at: 0) ?? day.film.state.camera)
        func isSeen(_ at: SIMD2<Float>) -> Bool {
            [Float(0.05), 0.9, 1.6].contains { height in view.project(SIMD3(at.x, height, at.y)).map { (0 ... 1).contains($0.frame.x) && (0 ... 1).contains($0.frame.y) } ?? false }
        }
        print("     " + stride(from: low.x, through: high.x, by: step * 4).map { String(format: "%-4.1f", $0).padding(toLength: 4, withPad: " ", startingAt: 0) }.joined())
        for z in stride(from: low.y, through: high.y, by: step) {
            var row = String(format: "%5.2f ", z)
            for x in stride(from: low.x, through: high.x, by: step) {
                let at = SIMD2(x, z)
                func isNear(_ place: SIMD2<Float>) -> Bool { abs(place.x - x) <= step / 2 && abs(place.y - z) <= step / 2 }
                if let who = plan.posts.first(where: { isNear($0.value.place) }) { row += who.key.prefix(1).uppercased() }
                else if isNear(plan.door.place) { row += "D" }
                else if isNear(plan.corner.place) { row += "C" }
                else if world.manifest.marks.contains(where: { isNear(SIMD2($0.position.x, $0.position.z)) }) { row += "+" }
                else if world.things.contains(where: { isNear(SIMD2($0.position.x, $0.position.z)) }) { row += "o" }
                else if !world.floor.ground.isFree(at, radius: 0.26) { row += "#" }
                else { row += isSeen(at) ? "," : "." }
            }
            print(row)
        }
    }

    /// stageshot sizes [ITEM…]: how large everything off the shelves is, in metres, from its foot.
    static func sizes() {
        let only = CommandLine.arguments.dropFirst(2)
        for shelf in EquipmentModel.shelves where only.isEmpty || only.contains(shelf.item) {
            for name in shelf.models {
                guard let model = EquipmentModel.make(shelf.item, name) else { continue }
                print(String(format: "%@/%@: x %.2f…%.2f, y %.2f…%.2f, z %.2f…%.2f", shelf.item, name, model.low.x, model.high.x, model.low.y, model.high.y, model.low.z, model.high.z))
            }
        }
    }
}
