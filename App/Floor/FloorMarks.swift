import simd
import StageModel
import StudioCore
import SwiftUI
import Wording

/// The set through glass: a thumb on the left walks, a thumb on the right looks round, and a tap goes there or talks to them.
struct FloorGlass: View {
    var host: FloorHost
    @State private var stick: (from: CGPoint, to: CGPoint)?
    @State private var touched: (at: Date, far: CGFloat)?
    @State private var last = CGSize.zero

    var body: some View {
        #if os(tvOS)
        Color.clear
        #else
        GeometryReader { g in
            HStack(spacing: 0) {
                if !Device.hasKeyboardFirst {
                    Color.clear.contentShape(.rect).gesture(walk(g.size)).frame(width: g.size.width * 0.42)
                }
                Color.clear.contentShape(.rect).gesture(look(g.size))
                    #if os(macOS)
                    .onScroll { host.hands.spin(Double(max(-14, min(14, $0.height + $0.width))) * 0.004) }
                    #endif
            }
            .accessibilityElement().accessibilityLabel(say("The set")).accessibilityIdentifier("set")
            .accessibilityActions {
                if host.canFollow { Button(say("Walk there")) { host.follow() } }
                ForEach(CrewMember.all) { member in Button(say("Go to \(member.name)")) { host.go(to: member.id) } }
            }
            if let stick { thumb(stick.from, stick.to) }
        }
        #endif
    }

    #if !os(tvOS)
    private static let reach: CGFloat = 52

    private func thumb(_ from: CGPoint, _ to: CGPoint) -> some View {
        let gap = CGVector(dx: to.x - from.x, dy: to.y - from.y), long = max(hypot(gap.dx, gap.dy), 0.01), share = min(1, px(Self.reach) / long)
        return ZStack {
            Circle().fill(.black.opacity(0.25)).overlay(Circle().stroke(.white.opacity(0.35), lineWidth: 1.5)).frame(width: px(Self.reach * 2)).position(from)
            Circle().fill(.white.opacity(0.8)).frame(width: px(40)).position(x: from.x + gap.dx * share, y: from.y + gap.dy * share)
        }
        .allowsHitTesting(false)
    }

    private func begin() {
        host.hands.touch()
        if touched == nil { touched = (.now, 0) }
    }

    /// A short touch that went nowhere was meant for something in the picture.
    private func end(_ place: CGPoint, _ size: CGSize) {
        if let touched, touched.far < px(9), Date.now.timeIntervalSince(touched.at) < 0.35 { host.tap(place, in: size) }
        touched = nil
    }

    private func walk(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0).onChanged { g in
            begin()
            let far = hypot(g.translation.width, g.translation.height)
            touched?.far = max(touched?.far ?? 0, far)
            guard far > px(5) || stick != nil else { return }
            stick = (g.startLocation, g.location)
            let v = SIMD2(Float(g.translation.width / px(Self.reach)), Float(-g.translation.height / px(Self.reach))), length = simd_length(v)
            host.hands.stick = length > 1 ? v / length : v * length
        }.onEnded { g in
            stick = nil
            host.hands.stick = .zero
            end(g.location, size)
        }
    }

    private func look(_ size: CGSize) -> some Gesture {
        let left = Device.hasKeyboardFirst ? 0 : size.width * 0.42
        return DragGesture(minimumDistance: 0).onChanged { g in
            begin()
            touched?.far = max(touched?.far ?? 0, hypot(g.translation.width, g.translation.height))
            turn(to: g.translation, speed: hypot(g.velocity.width, g.velocity.height) / px(1), size)
        }.onEnded { g in
            // The last bit of a quick drag comes only when the finger has left the glass.
            turn(to: g.translation, speed: hypot(g.velocity.width, g.velocity.height) / px(1), size)
            last = .zero
            end(CGPoint(x: g.location.x + left, y: g.location.y), size)
        }
    }

    /// Turns the head by the way of a hand, on a large glass no slower than on a small one. A quick hand turns it further,
    /// because whoever calls may stand behind one's back.
    private func turn(to way: CGSize, speed: CGFloat, _ size: CGSize) {
        let dx = way.width - last.width, dy = way.height - last.height
        last = way
        if host.isInFinder {
            // With a lens before the eye the hand moves the picture itself, and a long lens turns slowly.
            host.hands.drag(SIMD2(Float(-dx / max(size.width, 1)) * 1.2, Float(-dy / max(size.height, 1)) * 0.58))
        } else {
            let haste = Float(min(1, max(0, (speed - 250) / 1000))), reach: Float = (Device.hasKeyboardFirst ? 0.0026 : 0.0044) * (1 + 0.8 * haste)
            host.hands.drag(SIMD2(Float(-dx / px(1)), Float(-dy / px(1)) * 0.72) * reach)
        }
    }
    #endif
}

/// Everybody in the picture, for whoever hears the screen instead of seeing it.
struct FloorPeople: View {
    var host: FloorHost

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { [isThere = host.hasLanded && !host.isInFinder] time in
            GeometryReader { g in
                let all = isThere && time.date > .distantPast ? host.sights(in: g.size) : [], glass = CGRect(origin: .zero, size: g.size)
                ForEach(all) { one in
                    let frame = one.frame.intersection(glass)
                    Color.clear.frame(width: max(1, frame.width), height: max(1, frame.height)).position(x: frame.midX, y: frame.midY)
                        .accessibilityElement().accessibilityLabel([host.name(of: one.id), CrewMember.named(one.id)?.job.said].compactMap(\.self).joined(separator: say(", "))).accessibilityAddTraits(.isButton)
                        .accessibilityAction { host.approach(one.id) }.accessibilityIdentifier("person.\(one.id)")
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Names, places and what a press would do, written over the picture where they belong.
struct FloorMarks: View {
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room
    var host: FloorHost

    var body: some View {
        // The number of the picture is part of what is drawn, so the words move with it. Without it a canvas that depends on
        // nothing else stays as it is.
        Canvas { [picture = stage.pictures] context, size in
            guard let day = host.day, host.hasLanded, host.request == nil || host.request == .gestures, picture >= 0 else { return }
            let world = day.world
            guard !world.isInFinder else { corners(size, world, &context); return }
            let place: (SIMD3<Float>) -> (CGPoint, Double)? = { at in host.project(at).map { (CGPoint(x: $0.point.x * size.width, y: $0.point.y * size.height), $0.depth) } }
            if host.line == nil, !world.isRolling, host.request == nil || host.request == .gestures { names(world, day, place, size, &context) }
            if let goal = world.goal { mark(goal, world, size, &context) }
            // What the player does with their own hands has its key on the button at the edge.
            // On a person it stands at the chest, and not on the face.
            if let prompt = host.prompt, host.choices.isEmpty, world.distance(to: prompt.place) > 0.6, let (at, _) = place(prompt.place + SIMD3(0, prompt.id.hasPrefix("talk.") ? -0.42 : 0.12, 0)), !isUnderDesk(at) { hint(at, &context) }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    /// What is engraved on the glass of a finder: the corners of the picture, its middle, and thirds for whoever frames.
    private func corners(_ size: CGSize, _ world: FloorWorld, _ context: inout GraphicsContext) {
        let window = host.window
        let frame = CGRect(x: CGFloat(window.origin.x) * size.width, y: CGFloat(window.origin.y) * size.height, width: CGFloat(window.size.x) * size.width, height: CGFloat(window.size.y) * size.height)
        let inner = frame.insetBy(dx: frame.width * 0.035, dy: frame.height * 0.05), long = min(inner.width, inner.height) * 0.09
        var lines = Path()
        for isRight in [false, true] {
            for isLow in [false, true] {
                let x: CGFloat = isRight ? inner.maxX : inner.minX, y: CGFloat = isLow ? inner.maxY : inner.minY, way: CGFloat = isRight ? -1 : 1, down: CGFloat = isLow ? -1 : 1
                lines.move(to: CGPoint(x: x + long * way, y: y))
                lines.addLine(to: CGPoint(x: x, y: y))
                lines.addLine(to: CGPoint(x: x, y: y + long * down))
            }
        }
        let cross = long * 0.36
        lines.move(to: CGPoint(x: frame.midX - cross, y: frame.midY))
        lines.addLine(to: CGPoint(x: frame.midX + cross, y: frame.midY))
        lines.move(to: CGPoint(x: frame.midX, y: frame.midY - cross))
        lines.addLine(to: CGPoint(x: frame.midX, y: frame.midY + cross))
        var layer = context
        layer.addFilter(.shadow(color: .black.opacity(0.6), radius: px(1.5)))
        layer.stroke(lines, with: .color(.white.opacity(0.8)), lineWidth: px(1.4))
        guard host.task?.id == "set.frame" || host.task?.id == "set.finder" || host.hasLens else { return }
        var thirds = Path()
        let shares: [CGFloat] = [0.3333, 0.6667]
        for share in shares {
            thirds.move(to: CGPoint(x: frame.minX + frame.width * share, y: frame.minY))
            thirds.addLine(to: CGPoint(x: frame.minX + frame.width * share, y: frame.maxY))
            thirds.move(to: CGPoint(x: frame.minX, y: frame.minY + frame.height * share))
            thirds.addLine(to: CGPoint(x: frame.maxX, y: frame.minY + frame.height * share))
        }
        context.stroke(thirds, with: .color(.white.opacity(world.isRolling ? 0.1 : 0.2)), lineWidth: 1)
    }

    /// The nearest ones first. A name that would lie on another one, or on what the screen says, stays away.
    private func names(_ world: FloorWorld, _ day: SetDay, _ place: (SIMD3<Float>) -> (CGPoint, Double)?, _ size: CGSize, _ context: inout GraphicsContext) {
        var taken: [CGRect] = host.papers.isEmpty ? [CGRect(x: 0, y: 0, width: size.width, height: px(host.title.isEmpty && host.hint.isEmpty ? 26 : 96))] : host.papers.values.map { $0.offsetBy(dx: -host.glass.minX, dy: -host.glass.minY).insetBy(dx: -px(6), dy: -px(6)) }
        if host.isFeedWanted, host.pane.width > 1 { taken.append(host.pane.offsetBy(dx: -host.glass.minX, dy: -host.glass.minY).insetBy(dx: -px(8), dy: -px(8))) }
        // Nor on the player's own back.
        if let me = world.people[FloorWorld.player], let (top, _) = place(me.headTop), let (low, _) = place(me.hips) {
            let high = low.y - top.y, half = high * 0.3
            taken.append(CGRect(x: (top.x + low.x) / 2 - half, y: top.y, width: half * 2, height: max(high, 1)))
        }
        var all: [(id: String, at: CGPoint, depth: Double, isPart: Bool)] = []
        let eye = SIMD2(host.camera.position.x, host.camera.position.z)
        // Whoever plays in the scene goes by the name of their part. Everything that is wanted there is wanted from somebody with a name.
        for actor in world.living?.actors ?? [] where !actor.isExtra { if let head = world.people[actor.id]?.headTop, let (at, depth) = place(head + SIMD3(0, 0.12, 0)), depth < 9 { all.append((actor.id, at, depth, true)) } }
        for person in world.floor.people where person.id != FloorWorld.player && person.id != day.talk {
            // Whoever stands between the eye and the player has dissolved, and their name goes with them.
            guard Companion.hidden(by: person.place, from: eye, to: world.place) < 0.5 else { continue }
            guard let head = world.people[person.id]?.headTop, let (at, depth) = place(head + SIMD3(0, 0.14, 0)), depth < 7 else { continue }
            all.append((person.id, at, depth, false))
        }
        for one in all.sorted(by: { ($0.isPart ? 0 : 1, $0.depth) < ($1.isPart ? 0 : 1, $1.depth) }) {
            let isWished = one.isPart && host.board?.wished == one.id
            let name = context.resolve(Text(one.isPart ? host.story.character(one.id).said : host.name(of: one.id)).font(.label(isWished ? 16 : 15)).foregroundStyle(isWished ? Theme.lamp : .white)), high = name.measure(in: size)
            // In a scene there is a Director already, and one of them is enough.
            let job = context.resolve(Text(world.living != nil ? "" : CrewMember.named(one.id)?.job.said ?? say("Actor")).font(.label(11)).foregroundStyle(.white.opacity(0.7))), low = job.measure(in: size)
            let width = max(high.width, low.width), box = CGRect(x: one.at.x - width / 2, y: one.at.y - high.height, width: width, height: high.height + low.height)
            guard !taken.contains(where: { $0.intersects(box) }) else { continue }
            taken.append(box)
            var layer = context
            layer.opacity = one.isPart ? 1 : min(1, max(0, (7 - one.depth) / 2.5))
            layer.addFilter(.shadow(color: .black, radius: px(3)))
            layer.draw(name, at: one.at, anchor: .bottom)
            layer.draw(job, at: CGPoint(x: one.at.x, y: one.at.y + px(1)), anchor: .top)
        }
    }

    private func mark(_ goal: FloorGoal, _ world: FloorWorld, _ size: CGSize, _ context: inout GraphicsContext) {
        guard let at = host.arrow(in: size) else { return }
        let far = world.distance(to: goal.place)
        let r = px(8)
        var arrow = Path()
        arrow.move(to: CGPoint(x: at.x - r, y: at.y - r * 1.2))
        arrow.addLine(to: CGPoint(x: at.x + r, y: at.y - r * 1.2))
        arrow.addLine(to: CGPoint(x: at.x, y: at.y))
        arrow.closeSubpath()
        var layer = context
        layer.addFilter(.shadow(color: .black.opacity(0.8), radius: px(3)))
        layer.fill(arrow, with: .color(Theme.lamp))
        // The words stay on the glass, even where the arrow is at its edge.
        let words = context.resolve(Text(say("\(goal.label), \(Double(far), digits: 1) m")).font(.label(14)).foregroundStyle(Theme.lamp)), half = words.measure(in: size).width / 2 + max(px(12), host.margin + px(4))
        layer.draw(words, at: CGPoint(x: min(max(at.x, half), max(half, size.width - half)), y: at.y - r * 1.6), anchor: .bottom)
    }

    /// What is open on the desk covers it, and a key that shines through a sentence is in the way.
    private func isUnderDesk(_ at: CGPoint) -> Bool { host.board?.open != nil && InsideDesk.isAside(in: room) && at.x < host.margin + WaysPanel.width + px(28) }

    /// The key for it, where there are keys.
    private func hint(_ at: CGPoint, _ context: inout GraphicsContext) {
        guard host.hands.hasNames else { return }
        let key = host.hands.isOnPad ? "A" : "E"
        let word = context.resolve(Text(verbatim: key).font(.gear(17)).foregroundStyle(Theme.black)), side = px(26), box = CGRect(x: at.x - side / 2, y: at.y - side / 2, width: side, height: side)
        context.fill(Path(roundedRect: box, cornerRadius: host.hands.isOnPad ? side / 2 : px(5)), with: .color(.white))
        context.draw(word, at: at)
    }
}

/// The camera runs: a red lamp, and the word for it.
struct RecordLamp: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { time in
            HStack(spacing: px(7)) {
                Circle().fill(Theme.record).frame(width: px(11)).opacity(Int(time.date.timeIntervalSinceReferenceDate * 2).isMultiple(of: 2) ? 1 : 0.25)
                Text(say("REC")).font(.gear(18))
            }
            .padding(.horizontal, px(12)).padding(.vertical, px(7)).background(.black.opacity(0.5), in: .capsule)
        }
        .allowsHitTesting(false).accessibilityElement().accessibilityLabel(say("The camera is running")).accessibilityIdentifier("rolling")
    }
}
