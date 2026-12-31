import simd
import StageModel
import StageShared

/// A piece of equipment at work: something from the shelves of the rental house, with every part where the work wants it.
/// Lessons show plain shapes instead, because there the light matters and not the lamp.
struct WorkingGear {
    var id: String
    var item: String
    var model: String
    /// Its light, and nothing for what has none.
    var glow: SIMD4<Float>?
    /// The lamp whose own shadow must not fall through its housing.
    var owner: String?
    /// Where a part is. Nil for one that was left in the van.
    var place: (String) -> simd_float4x4?

    /// Parts large enough to throw a shadow that anybody would miss.
    static let casting: Set<String> = ["body", "matte", "battery", "legs", "head", "housing", "doors", "skin", "lamp", "pad", "deck", "column"]
}

extension GearRoom {
    /// What the lamps of a film are called at the rental house. The others are too simple to be worth it.
    private static let shelf: [String: (item: String, model: String)] = [
        "fresnel650": ("fresnel", "650"), "fresnel2k": ("fresnel", "2k"), "daylight1200": ("daylight", "par"), "daylight4k": ("daylight", "4k"), "panel": ("panel", "1x1"), "softbox": ("softbox", "square"),
    ]

    /// The head of a lamp in its yoke, pointing where the lamp points, and where its stand begins.
    func head(of lamp: FilmLight, glow: SIMD4<Float>) -> (gear: WorkingGear, foot: SIMD3<Float>)? {
        guard let (item, model) = Self.shelf[lamp.fixture] else { return nil }
        let known = equipment(item, model)
        guard let tilt = known.actions.first(where: { $0.id == "tilt" }) else { return nil }
        let turn = lamp.orientation, upright = simd_quatf(angle: lamp.yaw, axis: SIMD3(0, 1, 0)), level = lamp.lean.map { $0 * upright } ?? upright
        // The light comes from the glass, and the yoke holds the lamp further back.
        let glass = known.parts.first { ["front", "diffuser", "glass"].contains($0.part.id) }?.part, front = max(0, -(glass?.low.z ?? 0)), wide = item == "softbox" ? max(0.5, Float(lamp.kind.width) / 0.9) : 1
        let pivot = lamp.position + turn.act(SIMD3(0, 0, front)), back = simd_float4x4(translation: -tilt.at)
        let head = simd_float4x4(position: pivot, rotation: turn) * simd_float4x4(scale: SIMD3(wide, wide, 1)) * back, yoke = simd_float4x4(position: pivot, rotation: level) * back
        let floor = simd_float4x4(position: SIMD3(pivot.x, 0, pivot.z), rotation: level), drop = known.parts.first { $0.part.id == "yoke" }.map { tilt.at.y - $0.part.low.y } ?? 0.1
        let grid = lamp.hasGrid, moving = tilt.parts
        let gear = WorkingGear(id: lamp.id, item: item, model: model, glow: glow, owner: lamp.id) { part in
            switch part {
            case "stand", "cable", "header", "scrims": nil
            case "grid" where !grid: nil
            case "yoke": yoke
            case "ballast": floor
            default: moving.contains(part) ? head : nil
            }
        }
        return (gear, pivot - level.act(SIMD3(0, drop, 0)))
    }

    /// The camera, and what carries it.
    func camera(_ camera: CameraState, floor: Float, rails: Rails? = nil) -> [WorkingGear] {
        let mount = CameraMount(camera), turn = camera.orientation, body = simd_float4x4(position: camera.position, rotation: turn) * simd_float4x4(translation: CameraMount.mount)
        var all = [WorkingGear(id: "camera", item: "camera", model: "s35", owner: "camera") { _ in body }]
        if mount.isCarried {
            let rig = simd_float4x4(position: camera.position, rotation: turn) * simd_float4x4(translation: CameraMount.shoulder), isUp = mount.height(over: floor) > 0.4
            all.append(WorkingGear(id: "camera-rig", item: "stabiliser", model: "shoulder", owner: "camera") { part in ["rods", "handles"].contains(part) || part == "pad" && isUp ? rig : nil })
            return all
        }
        guard camera.support != .drone else { return all }
        // The head keeps its measures. The legs are as long as they have to be.
        let level = simd_quatf(angle: camera.yaw, axis: SIMD3(0, 1, 0)), known = equipment("tripod", "tall"), at = known.actions.first { $0.id == "tilt" }?.at ?? SIMD3(0, 1.425, 0), pivot = mount.pivot
        let top = at.y - CameraMount.neck, long = max(0.2, (pivot.y - CameraMount.neck - floor) / top), back = simd_float4x4(translation: -at)
        let legs = simd_float4x4(translation: SIMD3(pivot.x, floor, pivot.z)) * simd_float4x4(scale: SIMD3(1, long, 1)), isRolling = camera.support == .dolly && rails != nil
        if isRolling, let rails { all += dolly(rails, neck: pivot.y - CameraMount.neck) }
        all.append(WorkingGear(id: "camera-legs", item: "tripod", model: "tall", owner: "camera") { part in
            switch part {
            case "legs", "spreader": isRolling ? nil : legs
            case "bowl": simd_float4x4(translation: pivot) * back
            case "head": simd_float4x4(position: pivot, rotation: level) * back
            default: simd_float4x4(position: pivot, rotation: turn) * back
            }
        })
        return all
    }

    /// The dolly under it, with a column that is as long as it has to be, on rails that are as long as the way.
    private func dolly(_ rails: Rails, neck: Float) -> [WorkingGear] {
        let turn = simd_quatf(angle: rails.facing + .pi, axis: SIMD3(0, 1, 0)), middle = simd_float4x4(position: rails.place(), rotation: turn)
        // Two and a half metres of track, laid out from behind the first mark to where the wedge is.
        let whole = rails.length + Rails.before + Rails.spare + Rails.half * 2, centre = rails.place((rails.length + Rails.spare - Rails.before) / 2, at: 0)
        let track = simd_float4x4(position: centre, rotation: turn) * simd_float4x4(scale: SIMD3(1, 1, whole / 2.5))
        // The model carries its head 14 cm before the middle and 91 cm up.
        let foot = Rails.deck, tall = max(0.3, (neck - rails.start.y - foot) / 0.693)
        let column = middle * simd_float4x4(translation: SIMD3(0, foot * (1 - tall), 0.14 - Rails.column)) * simd_float4x4(scale: SIMD3(1, tall, 1))
        return [WorkingGear(id: "dolly", item: "dolly", model: "track", owner: "camera") { part in
            switch part {
            case "rails", "wedges": track
            case "wheels", "deck", "push": middle
            case "column": column
            default: nil
            }
        }]
    }

    /// A stand as the electricians have it: black legs, and a steel tube that comes out at the top.
    func lightStand(height: Float) -> [GearPart] {
        let steps = (height * 20).rounded()
        return parts("lightstand-\(steps)") {
            let top = max(steps / 20, 0.3)
            var sculpt = Sculpt()
            sculpt.lightStand(top: top, foot: min(0.56, 0.24 + top * 0.13))
            // Bright steel near the lens would be painted black on the first day.
            return GearPart.Finish.allCases.compactMap { finish in sculpt.solids[finish].map { (finish == .steel ? .grey : finish, $0) } }
        }
    }

    /// A frame with diffusion in it, as far in front of a lamp as it is wide.
    func diffusion(_ lamp: FilmLight) -> [GearPart] {
        let side = Float(lamp.diffusion.frameSize)
        return parts("diffusion-\(side)") {
            var metal = MeshBuilder(), glow = MeshBuilder()
            Self.frame(&metal, size: SIMD2(side, side), z: -side * 0.5)
            glow.quad(SIMD3(side / 2, -side / 2, -side / 2), SIMD3(-side / 2, -side / 2, -side / 2), SIMD3(-side / 2, side / 2, -side / 2), SIMD3(side / 2, side / 2, -side / 2))
            return [(.paint, metal), (.face, glow)]
        }
    }
}
