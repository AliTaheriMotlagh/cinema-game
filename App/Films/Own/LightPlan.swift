import simd
import StageModel
import StudioCore
import SwiftUI
import Wording

/// A scene from above with everything that belongs to it: the room, who stands where, the lamps, and each place of the camera.
struct LightPlan: View {
    var work: SceneWork
    var manifest: SetManifest?
    var location: Location?
    var setups: [ProductionPlan.Setup]
    var names: [String: String]
    /// Dark on light, for paper.
    var isPrinted = false

    private var ink: Color { isPrinted ? Color(white: 0.12) : Color(red: 0.75, green: 0.88, blue: 1) }
    private var paper: Color { isPrinted ? .white : Color(red: 0.07, green: 0.13, blue: 0.22) }

    var body: some View {
        Canvas { context, size in draw(context, size) }.clipped().background(paper, in: .rect(cornerRadius: px(4))).keepsItsSides()
            .accessibilityElement().accessibilityLabel(say("Lighting plan of the scene"))
    }

    private func area() -> (low: SIMD2<Float>, high: SIMD2<Float>) {
        var low: SIMD2<Float>, high: SIMD2<Float>
        if let location { low = SIMD2(-location.width, -location.depth) / 2; high = -low } else if let manifest { low = simd_max(SIMD2(manifest.low.x, manifest.low.z), SIMD2(-5.5, -6)); high = simd_min(SIMD2(manifest.high.x, manifest.high.z), SIMD2(5.5, 6)) } else { low = SIMD2(-3, -3); high = SIMD2(3, 3) }
        // Lamps and cameras may stand outside the walls of a set that opens up.
        for p in work.state.lights.map(\.position) + cameras.map(\.1) { low = simd_min(low, SIMD2(p.x, p.z)); high = simd_max(high, SIMD2(p.x, p.z)) }
        return (low - 0.5, high + 0.5)
    }

    private var cameras: [(String, SIMD3<Float>, Float)] {
        setups.compactMap { setup in work.shot(setup.shot).map { let c = $0.take.camera(at: setup.time); return (setup.number, c.position, c.yaw) } }
    }

    private func draw(_ context: GraphicsContext, _ size: CGSize) {
        let (low, high) = area(), span = high - low, metre = min(size.width / CGFloat(span.x), size.height / CGFloat(span.y))
        let origin = CGPoint(x: (size.width - CGFloat(span.x) * metre) / 2, y: (size.height - CGFloat(span.y) * metre) / 2)
        func point(_ x: Float, _ z: Float) -> CGPoint { CGPoint(x: origin.x + CGFloat(x - low.x) * metre, y: origin.y + CGFloat(z - low.y) * metre) }
        if let location {
            FloorPlan(place: location, picked: nil, ink: ink.opacity(0.7), paper: paper, showsMarks: false).draw(context, point: point, metre: metre)
        } else if let manifest {
            footprints(manifest, context, point)
        }
        for lamp in work.state.lights where lamp.isOn {
            let p = point(lamp.position.x, lamp.position.z), d = lamp.direction, end = CGPoint(x: p.x + CGFloat(d.x) * metre * 0.8, y: p.y + CGFloat(d.z) * metre * 0.8), colour = isPrinted ? Color(red: 0.75, green: 0.42, blue: 0) : Theme.lamp
            context.stroke(Path { $0.move(to: p); $0.addLine(to: end) }, with: .color(colour), style: StrokeStyle(lineWidth: px(1.5), dash: [px(4), px(3)]))
            context.fill(Path(ellipseIn: CGRect(x: p.x - px(6), y: p.y - px(6), width: px(12), height: px(12))), with: .color(colour))
            context.draw(Text(lamp.name.said).font(.label(11)).foregroundStyle(colour), at: CGPoint(x: p.x - CGFloat(d.x) * px(24), y: p.y - CGFloat(d.z) * px(14)))
        }
        for actor in work.state.actors {
            let p = point(actor.position.x, actor.position.z), nose = CGPoint(x: p.x + CGFloat(sin(actor.facing)) * px(13), y: p.y + CGFloat(cos(actor.facing)) * px(13))
            context.stroke(Path { $0.move(to: p); $0.addLine(to: nose) }, with: .color(ink), lineWidth: px(2))
            context.fill(Path(ellipseIn: CGRect(x: p.x - px(8), y: p.y - px(8), width: px(16), height: px(16))), with: .color(ink))
            context.draw(Text((names[actor.id] ?? "").prefix(1)).font(.label(11)).foregroundStyle(paper), at: p)
        }
        for (number, position, yaw) in cameras {
            let p = point(position.x, position.z), reach = px(20)
            func ray(_ a: Float) -> CGPoint { CGPoint(x: p.x - CGFloat(sin(yaw + a)) * reach, y: p.y - CGFloat(cos(yaw + a)) * reach) }
            context.fill(Path { $0.move(to: p); $0.addLine(to: ray(0.35)); $0.addLine(to: ray(-0.35)); $0.closeSubpath() }, with: .color(Theme.record.opacity(0.8)))
            context.draw(Text(number).font(.gear(13)).foregroundStyle(isPrinted ? .black : .white), at: CGPoint(x: p.x + CGFloat(sin(yaw)) * px(10), y: p.y + CGFloat(cos(yaw)) * px(10)))
        }
    }

    /// The studio's own sets have no plan, so their furniture is drawn from the size of it.
    private func footprints(_ manifest: SetManifest, _ context: GraphicsContext, _ point: (Float, Float) -> CGPoint) {
        for instance in manifest.instances where instance.transform.count == 16 && !work.state.struck.contains(instance.item) {
            let mesh = manifest.meshes[instance.mesh], size = mesh.high - mesh.low, t = instance.transform
            guard min(size.x, size.z) > 0.12, max(size.x, size.z) < 5, !["ceiling", "floor", "rug", "air duct", "lighting grid", "pendant", "ceiling fan"].contains(instance.item) else { continue }
            let corners = [SIMD2(mesh.low.x, mesh.low.z), SIMD2(mesh.high.x, mesh.low.z), SIMD2(mesh.high.x, mesh.high.z), SIMD2(mesh.low.x, mesh.high.z)].map { point(t[0] * $0.x + t[8] * $0.y + t[12], t[2] * $0.x + t[10] * $0.y + t[14]) }
            let shape = Path { $0.addLines(corners); $0.closeSubpath() }
            context.fill(shape, with: .color(ink.opacity(0.1)))
            context.stroke(shape, with: .color(ink.opacity(0.45)), lineWidth: px(0.8))
        }
        let walls = [SIMD2(manifest.low.x, manifest.low.z), SIMD2(manifest.high.x, manifest.low.z)]
        if !manifest.isExterior { context.stroke(Path { $0.move(to: point(walls[0].x, min(manifest.high.z, 3))); $0.addLine(to: point(walls[0].x, walls[0].y)); $0.addLine(to: point(walls[1].x, walls[1].y)); $0.addLine(to: point(walls[1].x, min(manifest.high.z, 3))) }, with: .color(ink), lineWidth: px(3)) }
    }
}
