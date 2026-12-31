import simd
import StageModel
import StudioCore
import SwiftUI
import Wording

/// The set from above, drawn like a lighting plan. Drag what the job lets you move.
struct SetPlan: View {
    @Environment(Stage.self) private var stage
    var movesLamps = false
    var movesGrip = false
    var movesActors = false
    @Binding var selection: String?
    @State private var held: String?
    @State private var start = CGPoint.zero

    /// Metres to points. The plan shows the part of the set where work happens.
    private func area() -> (low: SIMD2<Float>, high: SIMD2<Float>) {
        guard let m = stage.manifest else { return (SIMD2(-3, -3), SIMD2(3, 5)) }
        let low = simd_max(SIMD2(m.low.x, m.low.z), SIMD2(-5.5, -6)), high = simd_min(SIMD2(m.high.x, m.high.z), SIMD2(5.5, 6.5))
        return (low - 0.3, high + 0.3)
    }

    var body: some View {
        VStack(spacing: px(6)) {
            plan
            if !Device.canPoint, movesLamps || movesGrip || movesActors { pad }
        }
    }

    /// Everything on the plan that this job may move.
    private var things: [(id: String, position: SIMD3<Float>)] {
        (movesLamps ? stage.setup.state.lights.map { ($0.id, $0.position) } : []) + (movesGrip ? stage.setup.state.grip.map { ($0.id, $0.position) } : [])
            + (movesActors ? stage.setup.state.actors.map { ($0.id, $0.position) } : [])
    }

    private func nudge(_ by: SIMD2<Float>) {
        let picked = things.first { $0.id == selection } ?? things.first
        guard let picked else { return }
        selection = picked.id
        let (low, high) = area()
        move(picked.id, to: simd_clamp(SIMD2(picked.position.x, picked.position.z) + by, low, high))
        Haptics.click()
    }

    /// Steps of a hand's width, for a remote.
    private var pad: some View {
        HStack(spacing: px(8)) {
            ForEach([("arrow.left", SIMD2<Float>(-0.2, 0)), ("arrow.up", SIMD2(0, -0.2)), ("arrow.down", SIMD2(0, 0.2)), ("arrow.right", SIMD2(0.2, 0))], id: \.0) { symbol, step in
                Button { nudge(step) } label: { Image(systemName: symbol).font(.symbol(13, .bold)).foregroundStyle(.white).frame(width: px(34), height: px(30)).background(.white.opacity(0.14), in: .rect(cornerRadius: px(5))) }
                    .buttonStyle(Press()).buttonRepeatBehavior(.enabled)
            }
        }
    }

    private var plan: some View {
        let (low, high) = area(), span = high - low
        return board(low, high, span)
    }

    private func board(_ low: SIMD2<Float>, _ high: SIMD2<Float>, _ span: SIMD2<Float>) -> some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width / CGFloat(span.x), geometry.size.height / CGFloat(span.y))
            let origin = CGPoint(x: (geometry.size.width - CGFloat(span.x) * scale) / 2, y: (geometry.size.height - CGFloat(span.y) * scale) / 2)
            let place: (SIMD3<Float>) -> CGPoint = { CGPoint(x: origin.x + CGFloat($0.x - low.x) * scale, y: origin.y + CGFloat($0.z - low.y) * scale) }
            Canvas { context, _ in draw(context, place: place, scale: scale, low: low, high: high) }
                .handles(Handles(
                    holds: { nearest(to: $0, place: place) != nil },
                    begin: { p in
                        (held, start) = (nearest(to: p, place: place), p)
                        if let held { selection = held; Haptics.click() }
                    },
                    move: { p in
                        guard let held, abs(p.x - start.x) + abs(p.y - start.y) > 3 else { return }
                        let spot = SIMD2(Float((p.x - origin.x) / scale) + low.x, Float((p.y - origin.y) / scale) + low.y)
                        move(held, to: simd_clamp(spot, low, high))
                    }, end: { held = nil }
                ))
        }
        .keepsItsSides()
        .aspectRatio(CGFloat(span.x / span.y), contentMode: .fit)
        .background(Color(red: 0.07, green: 0.13, blue: 0.22), in: .rect(cornerRadius: 5))
        .accessibilityElement()
        .accessibilityLabel(say("Plan of the set"))
        .accessibilityHint(say("Drag a lamp, a board or an actor to move it"))
        .accessibilityIdentifier("plan")
        .accessibilityActions {
            Button(say("Move left")) { nudge(SIMD2(-0.25, 0)) }
            Button(say("Move right")) { nudge(SIMD2(0.25, 0)) }
            Button(say("Move away")) { nudge(SIMD2(0, -0.25)) }
            Button(say("Move closer")) { nudge(SIMD2(0, 0.25)) }
        }
    }

    private func nearest(to p: CGPoint, place: (SIMD3<Float>) -> CGPoint) -> String? {
        let spots = things
        func distance(_ s: SIMD3<Float>) -> CGFloat { let q = place(s); return hypot(q.x - p.x, q.y - p.y) }
        // Near enough for a thumb. A mouse moves the selected thing from anywhere; a finger beside everything scrolls the page.
        if let best = spots.min(by: { distance($0.1) < distance($1.1) }), distance(best.1) < 34 { return best.0 }
        return Device.hasMouse && spots.contains { $0.0 == selection } ? selection : nil
    }

    private func move(_ id: String, to spot: SIMD2<Float>) {
        if let i = stage.setup.state.lights.firstIndex(where: { $0.id == id }) {
            stage.setup.state.lights[i].position = SIMD3(spot.x, stage.setup.state.lights[i].position.y, spot.y)
            stage.aimLamp(i)
        } else if let i = stage.setup.state.grip.firstIndex(where: { $0.id == id }) {
            stage.setup.state.grip[i].position = SIMD3(spot.x, stage.setup.state.grip[i].position.y, spot.y)
            stage.aimGrip(i)
        } else if let i = stage.setup.state.actors.firstIndex(where: { $0.id == id }) {
            stage.setup.state.actors[i].position = SIMD3(spot.x, 0, spot.y)
            // People turn to whoever they are talking to.
            if stage.setup.state.players.count == 2, i < 2 {
                for k in 0 ..< 2 {
                    let d = stage.setup.state.actors[1 - k].position - stage.setup.state.actors[k].position
                    if simd_length(d) > 0.05 { stage.setup.state.actors[k].facing = atan2(d.x, d.z) }
                }
            }
            stage.refreshCast()
        }
    }

    private func draw(_ context: GraphicsContext, place: (SIMD3<Float>) -> CGPoint, scale: CGFloat, low: SIMD2<Float>, high: SIMD2<Float>) {
        let ink = Color(red: 0.75, green: 0.88, blue: 1)
        // One-metre grid.
        var grid = Path()
        for x in stride(from: low.x.rounded(.up), through: high.x, by: 1) { grid.move(to: place(SIMD3(x, 0, low.y))); grid.addLine(to: place(SIMD3(x, 0, high.y))) }
        for z in stride(from: low.y.rounded(.up), through: high.y, by: 1) { grid.move(to: place(SIMD3(low.x, 0, z))); grid.addLine(to: place(SIMD3(high.x, 0, z))) }
        context.stroke(grid, with: .color(ink.opacity(0.1)), lineWidth: 0.7)

        // The camera and what it sees.
        let c = stage.setup.camera, eye = place(c.position), half = Float(c.horizontalFieldOfView / 2), reach: Float = 9
        func ray(_ a: Float) -> CGPoint { place(c.position + SIMD3(-sin(c.yaw + a), 0, -cos(c.yaw + a)) * reach) }
        context.fill(Path { $0.move(to: eye); $0.addLine(to: ray(half)); $0.addLine(to: ray(-half)); $0.closeSubpath() }, with: .color(ink.opacity(0.13)))
        context.stroke(Path { $0.move(to: ray(half)); $0.addLine(to: eye); $0.addLine(to: ray(-half)) }, with: .color(ink.opacity(0.45)), lineWidth: 1)
        context.draw(Image(systemName: "video.fill"), in: CGRect(x: eye.x - px(9), y: eye.y - px(6), width: px(18), height: px(12)))

        for lamp in stage.setup.state.lights {
            let p = place(lamp.position), d = lamp.direction, end = CGPoint(x: p.x + CGFloat(d.x) * px(26), y: p.y + CGFloat(d.z) * px(26)), isPicked = lamp.id == selection
            let tint = lamp.isOn ? Theme.lamp : ink.opacity(0.4)
            context.stroke(Path { $0.move(to: p); $0.addLine(to: end) }, with: .color(tint), style: StrokeStyle(lineWidth: px(isPicked ? 2.4 : 1.4), dash: [px(4), px(3)]))
            context.fill(Path(ellipseIn: CGRect(x: p.x - px(8), y: p.y - px(8), width: px(16), height: px(16))), with: .color(tint))
            if isPicked { context.stroke(Path(ellipseIn: CGRect(x: p.x - px(12), y: p.y - px(12), width: px(24), height: px(24))), with: .color(.white), lineWidth: px(2)) }
        }
        for piece in stage.setup.state.grip {
            let p = place(piece.position), n = piece.normal, isPicked = piece.id == selection
            let side = simd_length(SIMD2(n.x, n.z)) > 0.2 ? simd_normalize(SIMD2(-n.z, n.x)) : SIMD2(1, 0), half = CGFloat(piece.width / 2) * scale
            let colour: Color = piece.kind == .flag ? .black : .white
            context.stroke(Path { $0.move(to: CGPoint(x: p.x - CGFloat(side.x) * half, y: p.y - CGFloat(side.y) * half)); $0.addLine(to: CGPoint(x: p.x + CGFloat(side.x) * half, y: p.y + CGFloat(side.y) * half)) }, with: .color(isPicked ? Theme.lamp : ink), lineWidth: px(6))
            context.stroke(Path { $0.move(to: CGPoint(x: p.x - CGFloat(side.x) * half, y: p.y - CGFloat(side.y) * half)); $0.addLine(to: CGPoint(x: p.x + CGFloat(side.x) * half, y: p.y + CGFloat(side.y) * half)) }, with: .color(colour), lineWidth: px(3))
        }
        for actor in stage.setup.state.actors {
            let p = place(actor.position), isPicked = actor.id == selection
            let nose = CGPoint(x: p.x + CGFloat(sin(actor.facing)) * px(14), y: p.y + CGFloat(cos(actor.facing)) * px(14))
            context.fill(Path { $0.move(to: nose); $0.addLine(to: CGPoint(x: p.x + CGFloat(cos(actor.facing)) * px(8), y: p.y - CGFloat(sin(actor.facing)) * px(8))); $0.addLine(to: CGPoint(x: p.x - CGFloat(cos(actor.facing)) * px(8), y: p.y + CGFloat(sin(actor.facing)) * px(8))); $0.closeSubpath() }, with: .color(.white))
            context.fill(Path(ellipseIn: CGRect(x: p.x - px(9), y: p.y - px(9), width: px(18), height: px(18))), with: .color(.white))
            context.draw(Text(CastMember.named(actor.cast).name.said.prefix(1)).font(.gear(14)).foregroundStyle(Theme.black), at: p)
            if isPicked, movesActors { context.stroke(Path(ellipseIn: CGRect(x: p.x - px(13), y: p.y - px(13), width: px(26), height: px(26))), with: .color(Theme.lamp), lineWidth: px(2)) }
        }
    }
}

extension Stage {
    /// Lamps follow the actor nearest to where they already point.
    func aimLamp(_ i: Int) {
        let lamp = setup.state.lights[i]
        let target = people.values.max { a, b in simd_dot(simd_normalize(a.eyes - lamp.position), lamp.direction) < simd_dot(simd_normalize(b.eyes - lamp.position), lamp.direction) }
        if let target { setup.state.lights[i].aim(at: target.eyes) }
    }

    func aimGrip(_ i: Int) {
        let piece = setup.state.grip[i]
        guard let near = people.values.min(by: { simd_distance($0.eyes, piece.position) < simd_distance($1.eyes, piece.position) }) else { return }
        // A silk overhead faces the sun; everything else faces the actor.
        var target = near.eyes
        if piece.kind == .silk, piece.position.y > near.eyes.y + 0.3 { target = piece.position + simd_normalize(piece.position - near.eyes) * 5 }
        setup.state.grip[i] = GripPiece(id: piece.id, kind: piece.kind, position: piece.position, target: target, width: piece.width, height: piece.height)
    }
}
