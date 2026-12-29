import SoundLab
import StageModel
import StudioCore
import SwiftUI
import Wording

/// The scene from left to right: its picture above, its sounds below. The red line stands still in the middle, and the scene
/// moves under it. What is touched lights up. Its ends can be pulled, and what may lie anywhere can be pushed along.
struct Timeline: View {
    @Environment(\.room) private var room
    @Environment(Bench.self) private var bench
    var desk: SceneDesk
    var page: CuttingPage
    var stills: [String: CGImage]
    @Binding var picked: Pick?
    /// Points for a second.
    @Binding var zoom: Double
    @State private var hold: Hold?
    @State private var pinched: Double?
    @State private var glide: Task<Void, Never>?
    /// The moment at which a finger began to pull the scene along.
    @State private var scrubbed: Double?

    /// What a finger has taken hold of.
    private struct Hold {
        enum Grip: Equatable { case scrub, start(Pick), end(Pick), body(Pick) }
        var grip: Grip
        /// The scene as it was when the finger came down, and the moment that stood in the middle.
        var work: SceneWork
        var centre: Double
        /// How far the finger has come, in seconds.
        var moved = 0.0
    }

    var body: some View {
        VStack(spacing: px(6)) {
            GeometryReader { g in
                let plot = plot(g.size)
                ZStack {
                    Canvas { context, _ in draw(plot, context) }
                    // While the scene runs, everything is on the move and nothing can be touched by name.
                    if !desk.isPlaying { places(plot) }
                }
                .contentShape(.rect)
                #if !os(tvOS)
                .gesture(DragGesture(minimumDistance: px(3)).onChanged { drag($0, plot) }.onEnded { drop($0, plot) })
                .simultaneousGesture(SpatialTapGesture().onEnded { tap($0.location, plot) })
                .simultaneousGesture(MagnifyGesture().onChanged { value in
                    let from = pinched ?? zoom
                    pinched = from
                    zoom = min(max(from * value.magnification, Self.reach.lowerBound), Self.reach.upperBound)
                }.onEnded { _ in pinched = nil })
                #endif
                #if os(macOS)
                .onScroll { way in
                    let push = abs(way.width) > abs(way.height) ? way.width : way.height
                    glide?.cancel()
                    desk.player.glance(at: desk.player.time - push / plot.scale)
                }
                #endif
            }
            .frame(height: Self.height(page, room)).clipShape(.rect(cornerRadius: px(5)))
            .overlay(alignment: .topTrailing) { counter }
            #if os(macOS)
            .overlay(alignment: .topLeading) {
                HStack(spacing: px(2)) { lens("minus.magnifyingglass", "See more of the scene", 1 / 1.4); lens("plus.magnifyingglass", "See it larger", 1.4) }.padding(.leading, px(1))
            }
            #endif
            .accessibilityElement(children: .contain).accessibilityLabel(say("Timeline")).accessibilityValue(say("\(bench.work.visibleClips.count) clips, \(bench.work.length, digits: 1) seconds")).accessibilityIdentifier("timeline")
            if !Device.canPoint { steps }
        }
        .keepsItsSides()
        .onDisappear { glide?.cancel() }
    }

    #if os(macOS)
    /// A mouse cannot pinch.
    private func lens(_ symbol: String, _ label: String, _ by: Double) -> some View {
        Button { zoom = min(max(zoom * by, Self.reach.lowerBound), Self.reach.upperBound) } label: { Image(systemName: symbol).font(.symbol(11, .semibold)).foregroundStyle(.white.opacity(0.8)).frame(width: px(20), height: px(Self.ruler)).background(Theme.slate).contentShape(.rect) }
            .buttonStyle(Press()).accessibilityLabel(label.said).help(label.said)
    }
    #endif

    /// Minutes, seconds and pictures, as every editor reads them, and how long the scene is.
    private var counter: some View {
        Text("\(Self.code(desk.player.time)) / \(Self.code(bench.work.length))").font(.gear(12)).monospacedDigit().foregroundStyle(.white.opacity(0.85)).padding(.horizontal, px(5)).frame(height: px(Self.ruler - 1)).background(Theme.slate.opacity(0.95))
            .allowsHitTesting(false).accessibilityLabel(say("\(desk.player.time, digits: 1) of \(bench.work.length, digits: 1) seconds")).accessibilityIdentifier("clock")
    }

    private static func code(_ time: Double) -> String {
        let pictures = Int((time * 24).rounded(.down))
        return numerals(String(format: "%d:%02d:%02d", pictures / 1440, pictures / 24 % 60, pictures % 24))
    }

    static let reach = 12.0 ... 260.0

    // MARK: Where everything lies

    private enum Row: Hashable { case picture, sound(Reel.Stem) }

    /// The page that is open gets the tall rows.
    private static func rows(_ page: CuttingPage, _ room: CGSize) -> [(row: Row, height: Double)] {
        // A phone on its side shows only what the page is about, so that the picture stays worth looking at.
        if room.isShallow {
            return switch page {
            case .edit, .mix: [(.picture, 48), (.sound(.voices), 30)]
            case .dub: [(.picture, 28), (.sound(.voices), 50)]
            case .sound: [(.picture, 20), (.sound(.voices), 32), (.sound(.foley), 26), (.sound(.room), 14)]
            case .music: [(.picture, 24), (.sound(.voices), 18), (.sound(.music), 44)]
            }
        }
        return switch page {
        case .edit, .mix: [(.picture, 70), (.sound(.voices), 42), (.sound(.foley), 24), (.sound(.music), 24)]
        case .dub: [(.picture, 52), (.sound(.voices), 92)]
        case .sound: [(.picture, 38), (.sound(.voices), 52), (.sound(.foley), 42), (.sound(.room), 26)]
        case .music: [(.picture, 42), (.sound(.voices), 36), (.sound(.music), 80)]
        }
    }

    /// The words of a clip begin beside the signs that say what each row holds.
    private static let ruler = 15.0, gap = 3.0, head = 22.0

    static func height(_ page: CuttingPage, _ room: CGSize) -> CGFloat {
        px(rows(page, room).reduce(ruler) { $0 + $1.height + gap })
    }

    private struct Plot {
        var size: CGSize
        var scale: Double
        var centre: Double
        /// A scene that loses its beginning keeps the rest in its place, for as long as the hand is there.
        var lead: Double
        var work: SceneWork
        var clips: [CutClip]
        var rows: [Row: CGRect]
        // Read here and not while drawing, or nobody would draw again when they change.
        var levels: [Reel.Stem: LevelMap]
        var steps: [Double]

        func x(_ time: Double) -> Double { size.width / 2 + (time + lead - centre) * scale }
        func time(_ x: Double) -> Double { centre - lead + (x - size.width / 2) / scale }
        func box(_ row: Row, _ from: Double, _ to: Double) -> CGRect? {
            guard let lane = rows[row] else { return nil }
            return CGRect(x: x(from), y: lane.minY, width: max((to - from) * scale, 2), height: lane.height)
        }
    }

    private func plot(_ size: CGSize) -> Plot {
        let work = bench.work
        var rows: [Row: CGRect] = [:], y = px(Self.ruler)
        for (row, height) in Self.rows(page, room) {
            rows[row] = CGRect(x: 0, y: y, width: size.width, height: px(height))
            y += px(height + Self.gap)
        }
        var lead = 0.0
        if let hold, case .start(.clip(0)) = hold.grip { lead = hold.work.length - work.length }
        return Plot(size: size, scale: zoom * Double(Device.scale), centre: hold?.centre ?? desk.player.time, lead: lead, work: work, clips: work.clips, rows: rows, levels: desk.levels, steps: desk.steps)
    }

    /// Where a thing lies. A line can lie in two places when a piece was taken out of its middle.
    private func boxes(_ pick: Pick, _ plot: Plot) -> [CGRect] {
        let work = plot.work
        switch pick {
        case let .clip(i):
            return plot.clips.indices.contains(i) ? [plot.box(.picture, plot.clips[i].start, plot.clips[i].end)].compactMap(\.self) : []
        case let .seam(i):
            guard let seam = work.seams.first(where: { $0.id == i }), let lane = plot.rows[.picture] else { return [] }
            return [CGRect(x: plot.x(seam.time) - px(9), y: lane.maxY - px(18), width: px(18), height: px(18))]
        case let .line(i):
            guard let line = work.performance?.lines.first(where: { $0.line.index == i })?.line else { return [] }
            let from = line.time + work.lineWork(i).shift
            return work.parts(of: line.duration, from: from).compactMap { plot.box(.sound(.voices), $0.time, $0.time + $0.source.upperBound - $0.source.lowerBound) }
        case let .noise(id):
            guard let noise = work.sound?.effects.first(where: { $0.id == id }), work.range.contains(noise.time) else { return [] }
            let from = work.filmTime(of: noise.time)
            return [plot.box(.sound(.foley), from, from + max(desk.lengths[noise.sound] ?? 0.6, 0.3))].compactMap(\.self)
        case .steps: return [plot.box(.sound(.foley), 0, work.length)].compactMap(\.self)
        case .room: return [plot.box(.sound(.room), 0, work.length)].compactMap(\.self)
        case .music:
            let cue = work.cueInHand
            return [plot.box(.sound(.music), work.filmTime(of: cue.start), work.filmTime(of: cue.end))].compactMap(\.self)
        }
    }

    /// Everything on the timeline, what lies on top first.
    private func things(_ plot: Plot) -> [Pick] {
        let work = plot.work
        var out: [Pick] = page.changesPicture ? work.seams.map { .seam($0.id) } : []
        out += plot.clips.indices.map { .clip($0) }
        out += (work.performance?.lines ?? []).map { .line($0.line.index) }
        out += (work.sound?.effects ?? []).map { .noise($0.id) }
        return out + [.steps, .room, .music]
    }

    // MARK: Fingers

    #if !os(tvOS)
    /// What the picked thing offers to a hand that comes down somewhere.
    private func grip(at point: CGPoint, _ plot: Plot) -> Hold.Grip {
        guard let picked, let first = boxes(picked, plot).first else { return .scrub }
        let reach = px(Device.hasMouse ? 9 : 18)
        guard point.y > first.minY - px(6), point.y < first.maxY + px(6) else { return .scrub }
        if hasEnds(picked) {
            if abs(point.x - first.minX) < reach { return .start(picked) }
            if abs(point.x - first.maxX) < reach { return .end(picked) }
        }
        return isLoose(picked) && first.contains(CGPoint(x: point.x, y: first.midY)) ? .body(picked) : .scrub
    }

    private func drag(_ touch: DragGesture.Value, _ plot: Plot) {
        // Two fingers change the size of everything, and not the moment.
        guard pinched == nil else { return }
        glide?.cancel()
        if hold == nil {
            let grip = grip(at: touch.startLocation, plot)
            hold = Hold(grip: grip, work: bench.work, centre: desk.player.time)
            if grip != .scrub { Haptics.click() }
        }
        guard var now = hold else { return }
        now.moved = touch.translation.width / plot.scale
        if now.grip == .scrub {
            // The scene follows the finger, so it moves against the time.
            hold = nil
            let from = scrubbed ?? desk.player.time
            scrubbed = from
            desk.player.glance(at: from - now.moved)
            return
        }
        hold = now
        work(now)
    }

    private func drop(_ touch: DragGesture.Value, _ plot: Plot) {
        if let hold, hold.grip != .scrub {
            self.hold = nil
            // Everything stays where the eye has it, also when the scene has lost its beginning.
            var lead = 0.0
            if case .start(.clip(0)) = hold.grip { lead = hold.work.length - bench.work.length }
            desk.show(bench.film, at: hold.centre - lead)
            return
        }
        scrubbed = nil
        roll(-touch.velocity.width / plot.scale)
    }

    /// The timeline runs on for a moment after a flick, like any page.
    private func roll(_ speed: Double) {
        guard abs(speed) > 0.6 else { return }
        glide = Task {
            var speed = speed
            while !Task.isCancelled, abs(speed) > 0.2 {
                desk.player.glance(at: desk.player.time + speed / 60)
                speed *= 0.94
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    private func tap(_ point: CGPoint, _ plot: Plot) {
        glide?.cancel()
        if point.y < px(Self.ruler) { travel(to: plot.time(point.x)); return }
        let near = things(plot).first { thing in boxes(thing, plot).contains { $0.insetBy(dx: -px(3), dy: -Self.gap / 2).contains(point) } }
        choose(near == picked ? nil : near)
    }
    #endif

    /// The things with a beginning and an end of their own.
    private func hasEnds(_ pick: Pick) -> Bool {
        switch pick {
        case .clip: page.changesPicture
        case .music: page == .music && bench.work.cue?.isOff != true
        default: false
        }
    }

    /// The things that may lie anywhere.
    private func isLoose(_ pick: Pick) -> Bool {
        switch pick {
        case .line: page == .sound || page == .dub
        case .noise: page == .sound
        case .music: page == .music && bench.work.cue?.isOff != true
        default: false
        }
    }

    /// Changes the scene as far as the hand has come, always from what it was in the beginning.
    private func work(_ hold: Hold) {
        let was = hold.work, clips = was.clips, way = hold.moved
        var seen: Double?
        bench.edit(as: "hold") { work in
            work = was
            switch hold.grip {
            case let .start(.clip(i)) where clips.indices.contains(i):
                if i == 0 { work.moveStart(by: way) } else { work.moveEdge(before: i, to: clips[i].start + way) }
                seen = work.clips.indices.contains(i) ? work.clips[i].start : 0
            case let .end(.clip(i)) where clips.indices.contains(i):
                if i == clips.count - 1 { work.moveEnd(by: way) } else { work.moveEdge(before: i + 1, to: clips[i].end + way) }
                seen = work.clips.indices.contains(i) ? work.clips[i].end - 0.03 : work.length
            case .start(.music): work.moveCue(start: was.stageTime(at: was.filmTime(of: was.cueInHand.start) + way))
            case .end(.music): work.moveCue(end: was.stageTime(at: was.filmTime(of: was.cueInHand.end) + way))
            case .body(.music): work.shiftCue(to: was.stageTime(at: was.filmTime(of: was.cueInHand.start) + way))
            case let .body(.line(i)): work.change(line: i) { $0.shift = min(max(was.lineWork(i).shift + way, SceneWork.shiftReach.lowerBound), SceneWork.shiftReach.upperBound) }
            case let .body(.noise(id)):
                guard let old = was.sound?.effects.first(where: { $0.id == id }) else { return }
                work.changeSound { all in
                    guard let k = all.effects.firstIndex(where: { $0.id == id }) else { return }
                    all.effects[k].time = was.stageTime(at: was.filmTime(of: old.time) + way)
                }
            default: break
            }
        }
        // Whoever moves a cut looks at the picture on it.
        if let seen { desk.show(bench.film, at: seen) }
    }

    /// Lights a thing up and brings it to the red line, so that the picture shows what was touched.
    private func choose(_ pick: Pick?) {
        picked = pick
        Haptics.click()
        guard let pick, let start = start(of: pick), !desk.isPlaying else { return }
        if !(start.lowerBound ... start.upperBound).contains(desk.player.time) { travel(to: start.lowerBound + 0.02) }
    }

    private func start(of pick: Pick) -> ClosedRange<Double>? {
        let work = bench.work
        switch pick {
        case let .clip(i):
            let clips = work.clips
            return clips.indices.contains(i) ? clips[i].start ... clips[i].end : nil
        case let .line(i):
            guard let line = work.performance?.lines.first(where: { $0.line.index == i })?.line else { return nil }
            let from = work.filmTime(of: line.time + work.lineWork(i).shift)
            return from ... from + line.duration
        case let .noise(id): return work.sound?.effects.first { $0.id == id }.map { work.filmTime(of: $0.time) }.map { $0 ... $0 + 0.5 }
        case let .seam(i): return work.seams.first { $0.id == i }.map { $0.time - 0.3 ... $0.time + 0.3 }
        case .steps, .room, .music: return nil
        }
    }

    private func travel(to time: Double) {
        glide?.cancel()
        let from = desk.player.time, to = min(max(time, 0), desk.player.duration)
        glide = Task {
            for i in 1 ... 14 where !Task.isCancelled {
                let share = Double(i) / 14, soft = share * share * (3 - 2 * share)
                desk.player.glance(at: from + (to - from) * soft)
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    // MARK: Without a finger

    /// Every thing once more, unseen, for a player who does not see the screen and for a remote.
    private func places(_ plot: Plot) -> some View {
        ForEach(things(plot), id: \.self) { thing in
            if let box = boxes(thing, plot).first?.intersection(CGRect(origin: .zero, size: plot.size)), box.width > 1 {
                Color.clear.frame(width: box.width, height: box.height).accessibilityElement().accessibilityLabel(name(thing)).accessibilityIdentifier(id(thing))
                    .accessibilityAddTraits(picked == thing ? [.isButton, .isSelected] : .isButton).accessibilityAction { choose(thing) }
                    .position(x: box.midX, y: box.midY).allowsHitTesting(false)
            }
        }
    }

    private var steps: some View {
        HStack(spacing: px(8)) {
            HoldStep(symbol: "minus") { desk.player.glance(at: desk.player.time - 0.25) }
            HoldStep(symbol: "plus") { desk.player.glance(at: desk.player.time + 0.25) }
            QuietButton(title: "The one before", symbol: "arrow.left.to.line") { pick(-1) }.accessibilityIdentifier("pickBefore")
            QuietButton(title: "The next one", symbol: "arrow.right.to.line") { pick(1) }.accessibilityIdentifier("pickNext")
        }
    }

    /// What this page works on, one after the other.
    private func pick(_ way: Int) {
        let work = bench.work
        let row: [Pick] = switch page {
        case .edit, .mix: work.clips.indices.map { .clip($0) }
        case .dub: (work.performance?.lines ?? []).map { .line($0.line.index) }
        case .sound: (work.performance?.lines ?? []).map { .line($0.line.index) } + (work.sound?.effects ?? []).map { .noise($0.id) } + [.steps, .room]
        case .music: [.music]
        }
        guard !row.isEmpty else { return }
        let now = picked.flatMap { row.firstIndex(of: $0) }
        choose(row[now.map { min(max($0 + way, 0), row.count - 1) } ?? 0])
    }

    private func id(_ thing: Pick) -> String {
        switch thing {
        case let .clip(i): "clip.\(i)"
        case let .seam(i): "seam.\(i)"
        case let .line(i): "line.\(i)"
        case let .noise(id): "noise.\(id)"
        case .steps: "steps"
        case .room: "air"
        case .music: "musicClip"
        }
    }

    private func name(_ thing: Pick) -> String {
        let work = bench.work
        switch thing {
        case let .clip(i):
            let clips = work.clips
            return clips.indices.contains(i) ? work.shot(clips[i].shot).map { work.title(of: $0, names: bench.names) } ?? "" : ""
        case .seam: return say("A piece was taken out here")
        case let .line(i):
            guard let line = work.performance?.lines.first(where: { $0.line.index == i }) else { return "" }
            return "\(bench.names[line.actor] ?? ""): \(work.spoken(line.line.text))"
        case let .noise(id): return work.sound?.effects.first { $0.id == id }.map { SoundThing.named($0.sound).name.said } ?? ""
        case .steps: return say("Footsteps")
        case .room: return say("The air of the place")
        case .music: return say("Music")
        }
    }

    // MARK: Drawing

    static let musicTone = Color(red: 0.74, green: 0.60, blue: 0.90), airTone = Color(red: 0.52, green: 0.58, blue: 0.66)

    private func draw(_ plot: Plot, _ context: GraphicsContext) {
        for lane in plot.rows.values { context.fill(Path(lane), with: .color(.white.opacity(0.045))) }
        drawRuler(plot, context)
        if plot.rows[.picture] != nil { drawPicture(plot, context) }
        if plot.rows[.sound(.voices)] != nil { drawVoices(plot, context) }
        if plot.rows[.sound(.foley)] != nil { drawNoises(plot, context) }
        if let box = plot.box(.sound(.room), 0, plot.work.length) {
            drawClip(box, Self.airTone, context, isPicked: picked == .room)
            drawWaves(.room, box, from: 0, plot, context, tone: .white.opacity(0.5))
        }
        if plot.rows[.sound(.music)] != nil { drawMusic(plot, context) }
        drawHeads(plot, context)
        // While an edge is pulled, the red line goes with it.
        let x = hold == nil ? plot.size.width / 2 : plot.x(desk.player.time)
        context.fill(Path(CGRect(x: x - px(1), y: 0, width: px(2), height: plot.size.height)), with: .color(Theme.record))
        context.fill(Path { path in
            path.move(to: CGPoint(x: x - px(6), y: 0))
            path.addLine(to: CGPoint(x: x + px(6), y: 0))
            path.addLine(to: CGPoint(x: x, y: px(8)))
        }, with: .color(Theme.record))
    }

    private func drawRuler(_ plot: Plot, _ context: GraphicsContext) {
        let step = plot.scale > px(70) ? 1.0 : plot.scale > px(26) ? 2.0 : 5.0, last = Int((plot.work.length / step).rounded(.down))
        for i in 0 ... max(last, 0) {
            let x = plot.x(Double(i) * step)
            guard x > -20, x < plot.size.width + 20 else { continue }
            context.fill(Path(CGRect(x: x, y: px(9), width: 1, height: px(5))), with: .color(.white.opacity(0.35)))
            context.draw(Text(numeral(i * Int(step))).font(.gear(11)).foregroundStyle(.white.opacity(0.6)), at: CGPoint(x: x + px(3), y: px(6.5)), anchor: .leading)
        }
    }

    private func drawClip(_ box: CGRect, _ tone: Color, _ context: GraphicsContext, isPicked: Bool, isHollow: Bool = false) {
        let shape = Path(roundedRect: box.insetBy(dx: 0.5, dy: 0), cornerRadius: px(3))
        if isHollow { context.stroke(shape, with: .color(tone.opacity(0.6)), style: StrokeStyle(lineWidth: 1, dash: [4, 3])) } else { context.fill(shape, with: .color(tone.opacity(isPicked ? 0.75 : 0.42))) }
        if isPicked { context.stroke(Path(roundedRect: box.insetBy(dx: px(1), dy: px(1)), cornerRadius: px(3)), with: .color(.white), lineWidth: px(2)) }
    }

    /// The two ends that a hand can pull.
    private func drawEnds(_ box: CGRect, _ context: GraphicsContext) {
        for x in [box.minX, box.maxX] {
            let grip = CGRect(x: x - px(4), y: box.minY - px(1), width: px(8), height: box.height + px(2))
            context.fill(Path(roundedRect: grip, cornerRadius: px(3)), with: .color(Theme.lamp))
            context.fill(Path(CGRect(x: x - 0.5, y: box.midY - px(5), width: 1, height: px(10))), with: .color(.black.opacity(0.7)))
        }
    }

    private func write(_ text: String, in box: CGRect, _ plot: Plot, _ context: GraphicsContext, tone: Color = .white, size: CGFloat = 11, from left: CGFloat = 5) {
        // The words stay in sight for as long as any of their clip does.
        let from = max(box.minX, px(Self.head)) + px(left), to = min(box.maxX, plot.size.width) - px(5)
        guard to - from > px(15) else { return }
        let words = context.resolve(Text(text).font(.label(size)).foregroundStyle(tone)), y = box.minY + px(8)
        // Persian begins on the right. Where there is no room for all of it, the beginning is what counts.
        let isPersian = text.unicodeScalars.contains { (0x0600 ... 0x06FF).contains($0.value) }, isLong = words.measure(in: CGSize(width: 2000, height: 100)).width > to - from
        context.drawLayer { layer in
            layer.clip(to: Path(box))
            if isPersian, isLong { layer.draw(words, at: CGPoint(x: to, y: y), anchor: .trailing) } else { layer.draw(words, at: CGPoint(x: from, y: y), anchor: .leading) }
        }
    }

    private func drawPicture(_ plot: Plot, _ context: GraphicsContext) {
        let work = plot.work
        for (i, clip) in plot.clips.enumerated() {
            guard let box = plot.box(.picture, clip.start, clip.end), box.maxX > 0, box.minX < plot.size.width else { continue }
            let shot = work.shot(clip.shot), isPicked = picked == .clip(i), inner = box.insetBy(dx: 0.75, dy: 0)
            context.drawLayer { layer in
                layer.clip(to: Path(roundedRect: inner, cornerRadius: px(3)))
                layer.fill(Path(inner), with: .color(Color(white: 0.24)))
                if let still = stills[clip.shot] {
                    let picture = layer.resolve(Image(decorative: still, scale: 1)), wide = box.height * Double(still.width) / Double(max(still.height, 1))
                    // The strip begins at the edge of the clip. Whatever lies outside the glass is not drawn.
                    var x = box.minX + max(0, (-box.minX / wide).rounded(.down)) * wide
                    while x < min(box.maxX, plot.size.width) {
                        layer.draw(picture, in: CGRect(x: x, y: box.minY, width: wide, height: box.height))
                        x += wide
                    }
                }
                if shot?.isPlayers == true { layer.fill(Path(CGRect(x: box.minX, y: box.maxY - px(3), width: box.width, height: px(3))), with: .color(Theme.lamp)) }
            }
            if let shot, box.height > px(30) || room.isShallow == false {
                let name = work.title(of: shot, names: bench.names), size = context.resolve(Text(name).font(.label(11))).measure(in: box.size)
                context.drawLayer { layer in
                    layer.clip(to: Path(inner))
                    let from = max(box.minX, px(Self.head)) + px(3)
                    layer.fill(Path(roundedRect: CGRect(x: from, y: box.minY + px(2), width: size.width + px(8), height: px(15)), cornerRadius: px(3)), with: .color(.black.opacity(0.65)))
                    layer.draw(Text(name).font(.label(11)).foregroundStyle(.white), at: CGPoint(x: from + px(4), y: box.minY + px(9.5)), anchor: .leading)
                }
            }
            if isPicked { context.stroke(Path(roundedRect: box.insetBy(dx: px(1), dy: px(1)), cornerRadius: px(3)), with: .color(.white), lineWidth: px(2)) }
        }
        if case let .clip(i) = picked, page.changesPicture, plot.clips.indices.contains(i), let box = plot.box(.picture, plot.clips[i].start, plot.clips[i].end) { drawEnds(box, context) }
        // A piece is missing here. Whoever wants it back touches the mark.
        for seam in work.seams {
            guard let lane = plot.rows[.picture] else { continue }
            let x = plot.x(seam.time), r = px(6), y = lane.maxY - px(8)
            let mark = Path { path in
                path.move(to: CGPoint(x: x, y: y - r))
                path.addLine(to: CGPoint(x: x + r, y: y))
                path.addLine(to: CGPoint(x: x, y: y + r))
                path.addLine(to: CGPoint(x: x - r, y: y))
                path.closeSubpath()
            }
            context.fill(mark, with: .color(picked == .seam(seam.id) ? .white : Theme.lamp))
            context.stroke(mark, with: .color(.black), lineWidth: 1)
        }
    }

    private func drawVoices(_ plot: Plot, _ context: GraphicsContext) {
        let work = plot.work
        for (actor, line) in work.performance?.lines ?? [] {
            let edit = work.lineWork(line.index), tone = actor == "a" ? Theme.lamp : Theme.sky, isPicked = picked == .line(line.index)
            for box in boxes(.line(line.index), plot) where box.maxX > 0 && box.minX < plot.size.width {
                drawClip(box, tone, context, isPicked: isPicked, isHollow: edit.isOut)
                // In a low row there is room for the words or for the waves.
                if !edit.isOut, box.height > px(22) { drawWaves(.voices, box, from: plot.time(box.minX), plot, context, tone: tone) }
                write((edit.take == nil ? "" : "● ") + work.spoken(line.text), in: box, plot, context, tone: edit.isOut ? Theme.dim : .white, size: page == .dub ? 13 : 11)
            }
        }
    }

    private func drawNoises(_ plot: Plot, _ context: GraphicsContext) {
        let work = plot.work, range = work.range
        guard let lane = plot.rows[.sound(.foley)] else { return }
        if work.sound?.hasSteps ?? true {
            for step in plot.steps where range.contains(step) && !work.isOut(step) {
                let x = plot.x(work.filmTime(of: step))
                guard x > 0, x < plot.size.width else { continue }
                context.fill(Path(roundedRect: CGRect(x: x - px(1.5), y: lane.maxY - px(9), width: px(3), height: px(7)), cornerRadius: px(1.5)), with: .color(picked == .steps ? .white : Theme.good.opacity(0.7)))
            }
        }
        for noise in work.sound?.effects ?? [] {
            for box in boxes(.noise(noise.id), plot) where box.maxX > 0 && box.minX < plot.size.width {
                drawClip(box, Theme.good, context, isPicked: picked == .noise(noise.id))
                drawWaves(.foley, box, from: plot.time(box.minX), plot, context, tone: Theme.good)
                if lane.height > px(20) { write(SoundThing.named(noise.sound).name.said, in: box, plot, context) }
            }
        }
    }

    private func drawMusic(_ plot: Plot, _ context: GraphicsContext) {
        guard let box = boxes(.music, plot).first else { return }
        let cue = plot.work.cueInHand, isPicked = picked == .music
        drawClip(box, Self.musicTone, context, isPicked: isPicked, isHollow: cue.isOff)
        guard !cue.isOff else { return write(say("No music in this scene"), in: box, plot, context, tone: Theme.dim) }
        drawWaves(.music, box, from: plot.time(box.minX), plot, context, tone: Self.musicTone)
        if plot.work.cue != nil {
            // The music comes and goes along these lines.
            let up = min(cue.fadeIn * plot.scale, box.width / 2), down = min(cue.fadeOut * plot.scale, box.width / 2)
            let slope = Path { path in
                path.move(to: CGPoint(x: box.minX, y: box.maxY))
                path.addLine(to: CGPoint(x: box.minX + up, y: box.minY + px(2)))
                path.addLine(to: CGPoint(x: box.maxX - down, y: box.minY + px(2)))
                path.addLine(to: CGPoint(x: box.maxX, y: box.maxY))
            }
            context.stroke(slope, with: .color(.white.opacity(0.7)), lineWidth: px(1.2))
        }
        let piece = cue.piece ?? bench.film.music
        if box.height > px(20) { write(bench.film.words(for: piece).name.said, in: box, plot, context, size: 12, from: 8) }
        if isPicked, hasEnds(.music) { drawEnds(box, context) }
    }

    /// How loud it is at every moment, from what can really be heard.
    private func drawWaves(_ stem: Reel.Stem, _ box: CGRect, from start: Double, _ plot: Plot, _ context: GraphicsContext, tone: Color) {
        guard let map = plot.levels[stem] else { return }
        let step = px(2.5), first = max(box.minX, 0), last = min(box.maxX, plot.size.width), base = box.maxY - px(1), tall = box.height * (box.height > px(26) ? 0.62 : 0.8)
        guard last - first > step else { return }
        var bars = Path()
        for x in stride(from: first + step / 2, to: last, by: step) {
            let time = plot.time(x), peak = Double(map.peak(from: time, to: time + step / plot.scale))
            guard peak > 0.004 else { continue }
            let high = min(pow(peak, 0.55) * 1.25, 1) * tall
            bars.addRect(CGRect(x: x - step * 0.34, y: base - high, width: step * 0.68, height: high))
        }
        context.fill(bars, with: .color(tone.opacity(0.95)))
    }

    /// What each row holds, at its left end.
    private func drawHeads(_ plot: Plot, _ context: GraphicsContext) {
        for (row, lane) in plot.rows {
            let symbol = switch row {
            case .picture: "film"
            case .sound(.voices): "person.wave.2.fill"
            case .sound(.foley): "shoeprints.fill"
            case .sound(.room): "wind"
            case .sound(.music): "music.note"
            }
            let box = CGRect(x: 0, y: lane.minY, width: px(Self.head), height: lane.height)
            context.fill(Path(box), with: .color(Theme.slate.opacity(0.94)))
            context.draw(Text(Image(systemName: symbol)).font(.symbol(10, .semibold)).foregroundStyle(.white.opacity(0.75)), at: CGPoint(x: box.midX, y: box.midY))
        }
    }
}
