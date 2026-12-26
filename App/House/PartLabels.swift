import StudioCore
import SwiftUI
import Wording

/// A part of the thing on the table, as the labels and the list call it.
struct PartName: Identifiable, Hashable {
    var id: String
    var name: String
}

/// Keeps the labels of an exploded view apart, and out of each other's way while the table turns.
final class LabelBoard {
    struct Place {
        var isLeft: Bool
        var y: CGFloat
        var box = CGRect.zero
    }

    private(set) var places: [String: Place] = [:]

    /// Two columns beside the thing. A label changes sides only when its part has clearly gone over to the other one.
    func arrange(_ points: [(id: String, point: CGPoint)], in area: CGRect, line: CGFloat) {
        let middle = area.midX, slack = area.width * 0.05, room = max(Int(area.height / line), 1)
        var sides: [(id: String, point: CGPoint, isLeft: Bool)] = points.map { p in
            let old = places[p.id]?.isLeft
            return (p.id, p.point, old.map { $0 ? p.point.x < middle + slack : p.point.x < middle - slack } ?? (p.point.x < middle))
        }
        // No column longer than the picture is high. Whoever stands nearest to the middle goes across.
        for isLeft in [true, false] {
            while sides.count(where: { $0.isLeft == isLeft }) > room, sides.count(where: { $0.isLeft != isLeft }) < room,
                  let i = sides.indices.filter({ sides[$0].isLeft == isLeft }).min(by: { abs(sides[$0].point.x - middle) < abs(sides[$1].point.x - middle) }) { sides[i].isLeft.toggle() }
        }
        var next: [String: Place] = [:]
        for isLeft in [true, false] {
            let column = sides.filter { $0.isLeft == isLeft }.sorted { ($0.point.y, $0.id) < ($1.point.y, $1.id) }
            var ys = column.map { min(max($0.point.y, area.minY + line / 2), area.maxY - line / 2) }
            for i in ys.indices.dropFirst() { ys[i] = max(ys[i], ys[i - 1] + line) }
            if let last = ys.last, last > area.maxY - line / 2 {
                ys[ys.count - 1] = area.maxY - line / 2
                for i in ys.indices.dropLast().reversed() { ys[i] = min(ys[i], ys[i + 1] - line) }
            }
            for (part, y) in zip(column, ys) {
                let old = places[part.id]
                next[part.id] = Place(isLeft: isLeft, y: old.map { $0.isLeft == isLeft ? $0.y + (y - $0.y) * 0.22 : y } ?? y)
            }
        }
        places = next
    }

    func set(_ box: CGRect, for id: String) { places[id]?.box = box }

    /// The label under a finger, which needs a little more room than the label has.
    func part(at point: CGPoint) -> String? {
        places.filter { $0.value.box.insetBy(dx: -px(6), dy: -px(5)).contains(point) }.min { abs($0.value.box.midY - point.y) < abs($1.value.box.midY - point.y) }?.key
    }
}

/// Lines from the parts to their names. Where there is no room for names there are numbers, the same as in the list.
struct PartLabels: View {
    @Environment(Stage.self) private var stage
    var table: Turntable
    var parts: [PartName]
    var board: LabelBoard
    /// Everything is named, or only the part that is pointed out.
    var showsAll: Bool

    var body: some View {
        // The names hang on the parts, so they move with every picture, and only then.
        Canvas { [count = showsAll || table.picked != nil ? stage.pictures : 0] context, size in
            guard count >= 0 else { return }
            let picture = stage.pictureFrame(in: size), isRoomy = picture.width > px(520)
            let points = table.anchors(stage.setup.camera).filter { showsAll || $0.id == table.picked }
                .map { (id: $0.id, point: CGPoint(x: picture.minX + $0.point.x * picture.width, y: picture.minY + $0.point.y * picture.height)) }
            if isRoomy { names(points, picture, &context) } else { numbers(points, picture, &context) }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func names(_ points: [(id: String, point: CGPoint)], _ picture: CGRect, _ context: inout GraphicsContext) {
        let line = px(29), area = picture.insetBy(dx: px(6), dy: px(8))
        board.arrange(points, in: area, line: line)
        for (id, point) in points {
            guard let place = board.places[id], let part = parts.first(where: { $0.id == id }) else { continue }
            let isPicked = table.picked == id
            let word = context.resolve(Text(part.name).font(.label(13.5)).foregroundStyle(isPicked ? Theme.black : .white))
            let wide = min(word.measure(in: CGSize(width: px(190), height: line)).width + px(18), px(200)), high = px(23)
            let box = CGRect(x: place.isLeft ? area.minX : area.maxX - wide, y: place.y - high / 2, width: wide, height: high)
            board.set(box, for: id)
            let from = CGPoint(x: place.isLeft ? box.maxX : box.minX, y: box.midY), bend = CGPoint(x: from.x + (place.isLeft ? px(12) : -px(12)), y: from.y)
            context.stroke(Path { $0.move(to: from); $0.addLine(to: bend); $0.addLine(to: point) }, with: .color(isPicked ? Theme.lamp : .white.opacity(table.picked == nil ? 0.55 : 0.2)), lineWidth: px(isPicked ? 1.6 : 1))
            dot(point, isPicked, &context)
            context.fill(Path(roundedRect: box, cornerRadius: px(4)), with: .color(isPicked ? Theme.lamp : .black.opacity(0.72)))
            if !isPicked { context.stroke(Path(roundedRect: box, cornerRadius: px(4)), with: .color(.white.opacity(0.22)), lineWidth: 1) }
            context.draw(word, in: box.insetBy(dx: px(9), dy: px(2)))
        }
    }

    private func numbers(_ points: [(id: String, point: CGPoint)], _ picture: CGRect, _ context: inout GraphicsContext) {
        let r = px(10)
        for (id, point) in points {
            guard let i = parts.firstIndex(where: { $0.id == id }) else { continue }
            let isPicked = table.picked == id, away = CGVector(dx: point.x - picture.midX, dy: point.y - picture.midY), long = max(hypot(away.dx, away.dy), 1)
            let at = CGPoint(x: point.x + away.dx / long * px(22), y: point.y + away.dy / long * px(22)), box = CGRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2)
            context.stroke(Path { $0.move(to: point); $0.addLine(to: at) }, with: .color(.white.opacity(0.5)), lineWidth: 1)
            dot(point, isPicked, &context)
            context.fill(Path(ellipseIn: box), with: .color(isPicked ? Theme.lamp : .black.opacity(0.78)))
            context.stroke(Path(ellipseIn: box), with: .color(.white.opacity(0.35)), lineWidth: 1)
            context.draw(Text(numeral(i + 1)).font(.gear(13)).foregroundStyle(isPicked ? Theme.black : .white), at: at)
        }
    }

    private func dot(_ point: CGPoint, _ isPicked: Bool, _ context: inout GraphicsContext) {
        let r = px(isPicked ? 4 : 2.4)
        context.fill(Path(ellipseIn: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2)), with: .color(isPicked ? Theme.lamp : .white))
    }
}
