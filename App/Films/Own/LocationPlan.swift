import simd
import StageModel
import StudioCore
import SwiftUI
import Wording

/// The floor plan of a location. Everything on it can be dragged, and says how big it is.
struct LocationPlan: View {
    @Environment(\.room) private var room
    @Binding var place: Location
    @Binding var picked: String?
    @Binding var tab: LocationScreen.Tab
    @State private var held: String?
    @State private var grip = SIMD2<Float>.zero

    private static let ink = Color(red: 0.75, green: 0.88, blue: 1)
    private static let paper = Color(red: 0.07, green: 0.13, blue: 0.22)

    /// Metres to points, with room round the walls for the figures.
    private struct Scale {
        var metre: CGFloat
        var middle: CGPoint

        init(_ place: Location, in size: CGSize) {
            let margin = px(38)
            metre = max(min((size.width - margin * 2) / CGFloat(place.width), (size.height - margin * 2) / CGFloat(place.depth)), 1)
            middle = CGPoint(x: size.width / 2, y: size.height / 2)
        }

        func point(_ x: Float, _ z: Float) -> CGPoint { CGPoint(x: middle.x + CGFloat(x) * metre, y: middle.y + CGFloat(z) * metre) }
        func floor(_ p: CGPoint) -> SIMD2<Float> { SIMD2(Float((p.x - middle.x) / metre), Float((p.y - middle.y) / metre)) }
    }

    var body: some View {
        VStack(spacing: px(6)) {
            GeometryReader { g in
                let scale = Scale(place, in: g.size)
                Canvas { context, _ in draw(context, scale) }
                    .contentShape(.rect)
                    #if !os(tvOS)
                    .gesture(DragGesture(minimumDistance: 0).onChanged { drag($0, scale) }.onEnded { _ in held = nil; place.tidy() })
                    #endif
            }
            .background(Self.paper, in: .rect(cornerRadius: px(5))).keepsItsSides()
            .accessibilityElement().accessibilityLabel(say("Plan of the location")).accessibilityValue(say("\(Double(place.width), digits: 2) by \(Double(place.depth), digits: 2) metres")).accessibilityIdentifier("locationPlan")
            .accessibilityActions {
                Button(say("Move left")) { nudge(SIMD2(-0.1, 0)) }
                Button(say("Move right")) { nudge(SIMD2(0.1, 0)) }
                Button(say("Move away")) { nudge(SIMD2(0, -0.1)) }
                Button(say("Move closer")) { nudge(SIMD2(0, 0.1)) }
            }
            if !Device.canPoint { pad }
        }
    }

    /// Steps of a hand's width, for a remote.
    private var pad: some View {
        HStack(spacing: px(8)) {
            Button { next() } label: { Text(say("Next thing")).font(.label(13)).foregroundStyle(.white).padding(.horizontal, px(10)).frame(height: px(30)).background(.white.opacity(0.14), in: .rect(cornerRadius: px(5))) }.buttonStyle(Press())
            ForEach([("arrow.left", SIMD2<Float>(-0.1, 0)), ("arrow.up", SIMD2(0, -0.1)), ("arrow.down", SIMD2(0, 0.1)), ("arrow.right", SIMD2(0.1, 0))], id: \.0) { symbol, step in
                Button { nudge(step) } label: { Image(systemName: symbol).font(.symbol(13, .bold)).foregroundStyle(.white).frame(width: px(34), height: px(30)).background(.white.opacity(0.14), in: .rect(cornerRadius: px(5))) }
                    .buttonStyle(Press()).buttonRepeatBehavior(.enabled)
            }
        }
    }

    // MARK: The hand

    /// Everything that can be taken hold of, with the tab it belongs to.
    private var things: [(id: String, tab: LocationScreen.Tab, spot: SIMD2<Float>)] {
        place.marks.map { ($0.id, .marks, SIMD2($0.position.x, $0.position.z)) } + place.pieces.map { ($0.id, .props, SIMD2($0.x, $0.z)) }
            + place.openings.filter { place.standing.contains($0.wall) }.map { hole in let p = place.frame(of: hole.wall).point(hole.offset, 0, 0); return (hole.id, .holes, SIMD2(p.x, p.z)) }
    }

    private func next() {
        let all = things.filter { $0.tab == tab || ![.marks, .props, .holes].contains(tab) }
        guard !all.isEmpty else { return }
        let i = all.firstIndex { $0.id == picked } ?? -1
        picked = all[(i + 1) % all.count].id
        tab = all[(i + 1) % all.count].tab
    }

    private func nudge(_ by: SIMD2<Float>) {
        if picked == nil { next() }
        guard let thing = things.first(where: { $0.id == picked }) else { return }
        move(thing.id, to: thing.spot + by)
        place.tidy()
        Haptics.click()
    }

    /// What lies under a finger: what is picked already, then people, then windows, then the smallest piece of furniture.
    private func thing(at p: CGPoint, _ scale: Scale) -> String? {
        let floor = scale.floor(p), reach = Float(px(24) / scale.metre)
        func near(_ spot: SIMD2<Float>) -> Bool { simd_distance(spot, floor) < reach }
        if let picked, let same = things.first(where: { $0.id == picked }), near(same.spot) || place.pieces.contains(where: { $0.id == picked && place.covers($0, floor.x, floor.y) }) { return picked }
        let people = things.filter { $0.tab == .marks && near($0.spot) }.min { simd_distance($0.spot, floor) < simd_distance($1.spot, floor) }
        if tab == .marks || tab == .shape, let people { return people.id }
        for hole in place.openings where place.standing.contains(hole.wall) {
            let frame = place.frame(of: hole.wall), from = SIMD3(floor.x, 0, floor.y) - frame.origin
            if abs(simd_dot(from, frame.right) - hole.offset) < max(hole.width / 2, reach), abs(simd_dot(from, frame.out)) < reach { return hole.id }
        }
        func size(_ piece: Location.Piece) -> Float { Prop.named(piece.prop).map { $0.size.x * $0.size.z } ?? 0 }
        let under = place.pieces.filter { place.covers($0, floor.x, floor.y) || near(SIMD2($0.x, $0.z)) && size($0) < 0.4 }
        return under.min { size($0) < size($1) }?.id ?? people?.id
    }

    #if !os(tvOS)
    private func drag(_ g: DragGesture.Value, _ scale: Scale) {
        if held == nil {
            guard let id = thing(at: g.startLocation, scale), let found = things.first(where: { $0.id == id }) else { if abs(g.translation.width) + abs(g.translation.height) < 3 { picked = nil }; return }
            held = id
            grip = found.spot - scale.floor(g.startLocation)
            if picked != id { picked = id; tab = found.tab; Haptics.click() }
        }
        guard let held, abs(g.translation.width) + abs(g.translation.height) > 4 else { return }
        move(held, to: scale.floor(g.location) + grip)
    }
    #endif

    private func move(_ id: String, to spot: SIMD2<Float>) {
        if let i = place.pieces.firstIndex(where: { $0.id == id }) {
            // To the nearest five centimetres, so that things line up.
            (place.pieces[i].x, place.pieces[i].z) = ((spot.x * 20).rounded() / 20, (spot.y * 20).rounded() / 20)
            place.settle(&place.pieces[i])
        } else if let i = place.marks.firstIndex(where: { $0.id == id }) {
            let p = place.inside(spot.x, spot.y)
            place.marks[i].position = SIMD3(p.x, 0, p.y)
        } else if let i = place.openings.firstIndex(where: { $0.id == id }) {
            // Along its wall, and round the corner onto the next one.
            let point = SIMD3<Float>(spot.x, 0, spot.y), home = place.openings[i].wall
            func farness(_ wall: Location.Wall) -> Float {
                let frame = place.frame(of: wall), off: Float = abs(simd_dot(point - frame.origin, frame.out))
                return wall == home ? off - 0.4 : off
            }
            guard let wall = place.standing.min(by: { farness($0) < farness($1) }) else { return }
            let frame = place.frame(of: wall)
            place.openings[i].wall = wall
            let reach: Float = max((place.length(of: wall) - place.openings[i].width) / 2 - 0.05, 0), along: Float = simd_dot(point - frame.origin, frame.right)
            place.openings[i].offset = min(max((along * 20).rounded() / 20, -reach), reach)
        }
    }

    // MARK: The drawing

    private func draw(_ context: GraphicsContext, _ scale: Scale) { FloorPlan(place: place, picked: picked, ink: Self.ink, paper: Self.paper).draw(context, point: scale.point, metre: scale.metre) }
}

/// Draws a location from above: for the screen in light on blue, and for the printed book in black on white.
struct FloorPlan {
    var place: Location
    var picked: String?
    var ink: Color
    var paper: Color
    var showsMarks = true

    func draw(_ context: GraphicsContext, point: (Float, Float) -> CGPoint, metre: CGFloat) {
        let half = SIMD2(place.width, place.depth) / 2
        var grid = Path()
        for x in stride(from: -half.x.rounded(.down), through: half.x, by: 1) { grid.move(to: point(x, -half.y)); grid.addLine(to: point(x, half.y)) }
        for z in stride(from: -half.y.rounded(.down), through: half.y, by: 1) { grid.move(to: point(-half.x, z)); grid.addLine(to: point(half.x, z)) }
        context.stroke(grid, with: .color(ink.opacity(0.12)), lineWidth: px(0.7))
        if place.isOutside { context.stroke(Path(CGRect(origin: point(-half.x, -half.y), size: CGSize(width: CGFloat(place.width) * metre, height: CGFloat(place.depth) * metre))), with: .color(ink.opacity(0.35)), style: StrokeStyle(lineWidth: px(1), dash: [px(4), px(4)])) }

        for piece in place.pieces.sorted(by: { rank($0) < rank($1) }) { draw(piece, context, point) }
        for wall in Location.Wall.allCases where place.standing.contains(wall) { draw(wall, context, point, metre) }
        measures(context, point)
        if showsMarks { for mark in place.marks { draw(mark, context, point) } }
        compass(context, point)
    }

    /// Rugs lie under tables, and lamps stand on them.
    private func rank(_ piece: Location.Piece) -> Int {
        guard piece.prop != "rug" else { return 0 }
        return switch Prop.named(piece.prop)?.stands { case .floor: 1; case .onTop: 2; default: 3 }
    }

    private func draw(_ piece: Location.Piece, _ context: GraphicsContext, _ point: (Float, Float) -> CGPoint) {
        guard let prop = Prop.named(piece.prop) else { return }
        let corners = place.corners(of: piece).map { point($0.x, $0.y) }, isPicked = piece.id == picked
        var shape = Path()
        if prop.stands == .ceiling || ["table", "tallTable", "vase", "lamp", "barrel", "plant", "smallPlant", "fire", "tree", "bush", "trunk"].contains(prop.id) {
            let centre = point(piece.x, piece.z), edge = point(piece.x + prop.size.x / 2, piece.z), r = edge.x - centre.x
            shape.addEllipse(in: CGRect(x: centre.x - r, y: centre.y - r, width: r * 2, height: r * 2))
        } else {
            shape.addLines(corners)
            shape.closeSubpath()
        }
        if prop.stands == .ceiling {
            context.stroke(shape, with: .color(isPicked ? Theme.lamp : ink.opacity(0.8)), style: StrokeStyle(lineWidth: px(isPicked ? 2.2 : 1), dash: [px(3), px(3)]))
        } else {
            context.fill(shape, with: .color(isPicked ? Theme.lamp.opacity(0.35) : ink.opacity(prop.id == "rug" ? 0.08 : 0.2)))
            context.stroke(shape, with: .color(isPicked ? Theme.lamp : ink.opacity(0.85)), lineWidth: px(isPicked ? 2.2 : 1))
        }
        // A thick edge shows which way it faces.
        if corners.count == 4, prop.shelf == .seats || prop.shelf == .storage || prop.id == "desk" { context.stroke(Path { $0.move(to: corners[3]); $0.addLine(to: corners[2]) }, with: .color(isPicked ? Theme.lamp : ink), lineWidth: px(3)) }
        let width = hypot(corners[1].x - corners[0].x, corners[1].y - corners[0].y), depth = hypot(corners[2].x - corners[1].x, corners[2].y - corners[1].y)
        if isPicked || min(width, depth) > px(24) {
            let text = context.resolve(Text(prop.name.said).font(.label(isPicked ? 13 : 11)).foregroundStyle(isPicked ? Theme.lamp : ink.opacity(0.9))), size = text.measure(in: CGSize(width: 300, height: 60))
            if isPicked || size.width < max(width, depth) + px(8) { context.draw(text, at: point(piece.x, piece.z)) }
        }
    }

    private func draw(_ wall: Location.Wall, _ context: GraphicsContext, _ point: (Float, Float) -> CGPoint, _ metre: CGFloat) {
        let frame = place.frame(of: wall), half = place.length(of: wall) / 2, thick = max(px(5), metre * 0.1)
        func p(_ along: Float) -> CGPoint { let q = frame.point(along, 0, 0); return point(q.x, q.z) }
        let isOpen = wall == .front && place.opensUp && !place.isOutside
        context.stroke(Path { $0.move(to: p(-half)); $0.addLine(to: p(half)) }, with: .color(ink.opacity(isOpen ? 0.4 : 1)), style: StrokeStyle(lineWidth: thick, lineCap: .square, dash: isOpen ? [px(9), px(7)] : []))
        for hole in place.openings where hole.wall == wall {
            let a = p(hole.offset - hole.width / 2), b = p(hole.offset + hole.width / 2), isPicked = hole.id == picked, colour = isPicked ? Theme.lamp : ink
            context.stroke(Path { $0.move(to: a); $0.addLine(to: b) }, with: .color(paper), lineWidth: thick + px(1))
            if hole.isDoor {
                // The leaf stands open, and the arc shows the room it needs.
                let tip = frame.point(hole.offset - hole.width / 2, 0, hole.width), end = point(tip.x, tip.z), out = frame.out
                context.stroke(Path { $0.move(to: a); $0.addLine(to: end) }, with: .color(colour), lineWidth: px(2))
                let steps = (0 ... 12).map { i -> CGPoint in let t = Float(i) / 12 * .pi / 2, q = frame.origin + frame.right * (hole.offset - hole.width / 2 + hole.width * sin(t)) + out * (hole.width * cos(t)); return point(q.x, q.z) }
                context.stroke(Path { $0.addLines(steps) }, with: .color(colour.opacity(0.5)), lineWidth: px(1))
            } else {
                context.stroke(Path { $0.move(to: a); $0.addLine(to: b) }, with: .color(colour), lineWidth: px(isPicked ? 4 : 2.5))
            }
            if isPicked { for end in [a, b] { context.fill(Path(ellipseIn: CGRect(x: end.x - px(4), y: end.y - px(4), width: px(8), height: px(8))), with: .color(Theme.lamp)) } }
        }
    }

    private func measures(_ context: GraphicsContext, _ point: (Float, Float) -> CGPoint) {
        let half = SIMD2(place.width, place.depth) / 2
        func figure(_ v: Float) -> Text { Text(say("\(Double(v), digits: 2) m")).font(.gear(14)).foregroundStyle(ink.opacity(0.85)) }
        let top = point(0, -half.y), side = point(-half.x, 0)
        context.draw(figure(place.width), at: CGPoint(x: top.x, y: top.y - px(17)))
        var turned = context
        turned.translateBy(x: side.x - px(17), y: side.y)
        turned.rotate(by: .degrees(-90))
        turned.draw(figure(place.depth), at: .zero)
    }

    private func draw(_ mark: Mark, _ context: GraphicsContext, _ point: (Float, Float) -> CGPoint) {
        let p = point(mark.position.x, mark.position.z), isPicked = mark.id == picked, colour = isPicked ? Theme.lamp : Theme.record, r = px(8)
        let nose = CGPoint(x: p.x + CGFloat(sin(mark.facing)) * px(15), y: p.y + CGFloat(cos(mark.facing)) * px(15))
        context.stroke(Path { $0.move(to: p); $0.addLine(to: nose) }, with: .color(colour), lineWidth: px(2.5))
        context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(colour))
        if isPicked { context.draw(Text(mark.label.said).font(.label(12)).foregroundStyle(colour), at: CGPoint(x: p.x, y: p.y - px(18))) }
    }

    /// North, so that the sun comes from where it will come from.
    private func compass(_ context: GraphicsContext, _ point: (Float, Float) -> CGPoint) {
        let corner = point(place.width / 2, place.depth / 2), c = CGPoint(x: corner.x - px(16), y: corner.y + px(20)), a = -place.facing * .pi / 180, r = px(8)
        func away(_ angle: Double, _ length: CGFloat) -> CGPoint { CGPoint(x: c.x + CGFloat(sin(angle)) * length, y: c.y - CGFloat(cos(angle)) * length) }
        context.stroke(Path { $0.move(to: away(a + .pi, r)); $0.addLine(to: c) }, with: .color(ink), lineWidth: px(1.5))
        context.fill(Path { $0.move(to: away(a, r)); $0.addLine(to: away(a + .pi / 2, px(4))); $0.addLine(to: away(a - .pi / 2, px(4))); $0.closeSubpath() }, with: .color(Theme.record))
        // The letter stands where the needle points.
        context.draw(Text(say("N|north on a plan")).font(.gear(12)).foregroundStyle(ink), at: away(a, r + px(6)))
    }
}
