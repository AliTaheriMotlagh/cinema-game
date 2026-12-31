import FilmScience
import simd
import StageModel
import StudioCore
import SwiftUI
import Wording

/// The side panel for tools that need more than a dial.
struct SetPanel: View {
    var tool: Tool
    /// Lamps may be ordered from the truck, not only moved.
    var ordersLamps = false

    var body: some View {
        PanelScroll {
            Group {
                switch tool {
                case .lights: LampPanel(canOrder: ordersLamps)
                case .grip: GripPanel()
                case .practicals: PracticalPanel()
                case .paint: PaintPanel()
                case .wardrobe: WardrobePanel()
                case .dressing: DressingPanel()
                case .blocking: BlockingPanel()
                case .grade: GradePanel()
                case .key: KeyPanel()
                default: EmptyView()
                }
            }
            .padding(px(12))
        }
        .reads()
        .background(.black.opacity(0.72), in: .rect(cornerRadius: px(10))).overlay(RoundedRectangle(cornerRadius: px(10)).stroke(Theme.line))
        .clipShape(.rect(cornerRadius: px(10)))
        .accessibilityElement(children: .contain).accessibilityIdentifier("panel.\(tool.rawValue)")
    }
}

/// On a phone the plan and what can be set on a thing take turns, so that neither hides under the other.
private struct PanelPages: View {
    var other: String
    @Binding var isSetting: Bool

    var body: some View { Choices(options: [(false, "Place|where a thing stands on the set"), (true, other)], selection: $isSetting) }
}

private struct PanelTitle: View {
    var text: String
    var body: some View { Text(text.said).font(.label(13)).foregroundStyle(Theme.dim).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader) }
}

/// Lamps: where they stand, how strong, how warm, how wide and how soft.
struct LampPanel: View {
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room
    var canOrder = false
    @State private var picked: String?
    @State private var isOrdering = false
    @State private var isSetting = false

    private var index: Int? { stage.setup.state.lights.firstIndex { $0.id == picked } ?? stage.setup.state.lights.indices.first }

    var body: some View {
        VStack(alignment: .leading, spacing: px(10)) {
            if !stage.setup.state.lights.isEmpty {
                Choices(options: stage.setup.state.lights.map { ($0.id, $0.name) }, selection: Binding(get: { index.map { stage.setup.state.lights[$0].id } ?? "" }, set: { picked = $0 }))
            }
            if room.isShallow, index != nil { PanelPages(other: "Light|how a lamp is set", isSetting: $isSetting) }
            if !room.isShallow || !isSetting { SetPlan(movesLamps: true, selection: $picked).frame(maxWidth: .infinity, maxHeight: room.isShallow ? px(158) : .infinity) }
            if let index, !room.isShallow || isSetting { controls(index) }
            if canOrder { order }
        }
        .onAppear { picked = picked ?? stage.setup.state.lights.first?.id }
    }

    private func edit(_ i: Int, _ change: (inout FilmLight) -> Void) {
        guard stage.setup.state.lights.indices.contains(i) else { return }
        change(&stage.setup.state.lights[i])
    }

    @ViewBuilder private func controls(_ i: Int) -> some View {
        let lamp = stage.setup.state.lights[i], kind = lamp.kind
        Breaker(title: kind.name, isOn: Binding(get: { lamp.isOn }, set: { on in edit(i) { $0.isOn = on } }))
        // A dimmer works in stops, the way the eye does.
        Fader(title: "Level", value: Binding(get: { log2(max(lamp.dimmer, pow(2, -9))) }, set: { v in edit(i) { $0.dimmer = pow(2, v); $0.isOn = true } }), range: -9 ... 0, label: { say("\(pow(2, $0) * 100, digits: $0 > -3.4 ? 0 : 1)%") })
        Fader(title: "Height", value: Binding(get: { Double(lamp.position.y) }, set: { v in edit(i) { $0.position.y = Float(v) }; stage.aimLamp(i) }), range: 0.3 ... Double(max(stage.manifest?.high.y ?? 3, 2)), label: { say("\($0, digits: 1) m") })
        if kind.kelvin.upperBound > kind.kelvin.lowerBound {
            Fader(title: "Colour", value: Binding(get: { lamp.kelvin }, set: { v in edit(i) { $0.kelvin = (v / 100).rounded() * 100 } }), range: kind.kelvin, label: { String(format: "%.0f K", $0) })
        }
        if kind.beam.upperBound > kind.beam.lowerBound {
            Fader(title: "Beam", value: Binding(get: { lamp.beam }, set: { v in edit(i) { $0.beam = v } }), range: kind.beam, label: { numeral($0, digits: 0, unit: "°") })
        }
        if kind.shape == .spot {
            PanelTitle(text: "Diffusion")
            Choices(options: Diffusion.allCases.map { ($0, $0.name) }, selection: Binding(get: { lamp.diffusion }, set: { v in edit(i) { $0.diffusion = v } }))
        } else if kind.shape == .panel {
            Breaker(title: "Honeycomb grid", isOn: Binding(get: { lamp.hasGrid }, set: { v in edit(i) { $0.hasGrid = v } }))
        }
        if kind.isFullColour {
            Fader(title: "Hue", value: Binding(get: { lamp.hue }, set: { v in edit(i) { $0.hue = v } }), range: 0 ... 359, label: { numeral($0, digits: 0, unit: "°") })
            Fader(title: "Gel strength", value: Binding(get: { lamp.saturation }, set: { v in edit(i) { $0.saturation = v } }))
        }
    }

    @ViewBuilder private var order: some View {
        HStack {
            QuietButton(title: isOrdering ? say("Close the truck") : say("Order a lamp"), symbol: isOrdering ? "xmark" : "plus") { isOrdering.toggle() }.accessibilityIdentifier("order")
            if let index {
                MonitorButton(symbol: "trash", label: "Send this lamp back") { stage.setup.state.lights.remove(at: index); picked = stage.setup.state.lights.first?.id }
            }
        }
        if isOrdering {
            if stage.setup.state.lights.count >= 6 { Text(say("The generator can run six lamps. Send one back first.")).font(.label(14)).foregroundStyle(Theme.lamp) } else {
                ForEach(Fixture.all) { fixture in
                    Button { bring(fixture) } label: {
                        VStack(alignment: .leading, spacing: px(2)) {
                            Text(fixture.name.said).font(.label(15)).foregroundStyle(.white)
                            Text(fixture.note.said).font(.label(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, minHeight: px(44), alignment: .leading).contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityIdentifier("fixture.\(fixture.id)")
                }
            }
        }
    }

    private func bring(_ fixture: Fixture) {
        let target = stage.people["a"]?.eyes ?? stage.people.values.first?.eyes ?? SIMD3(0, 1.5, 0), camera = stage.setup.camera
        let toCamera = simd_normalize(SIMD3(camera.position.x - target.x, 0, camera.position.z - target.z) + SIMD3(0, 0, 1e-4)), side = SIMD3(toCamera.z, 0, -toCamera.x)
        var place = target + simd_normalize(toCamera + side) * 1.9 + SIMD3(0, 0.8, 0)
        if let m = stage.manifest { place = simd_clamp(place, m.low + 0.2, m.high - 0.2) }
        var lamp = FilmLight(id: UUID().uuidString, name: say("Lamp \(stage.setup.state.lights.count + 1)"), fixture: fixture.id, position: place, target: target, kelvin: camera.whiteBalance)
        // Arrive at a useful level: half a stop under grey.
        lamp.dimmer = min(1, max(0.002, Gaffer.lux(stops: -0.5, camera: camera) / max(lamp.illuminance(at: Double(simd_distance(place, target))), 1e-3)))
        stage.setup.state.lights.append(lamp)
        picked = lamp.id
        isOrdering = false
        Haptics.thump()
    }
}

struct GripPanel: View {
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room
    @State private var picked: String?
    @State private var isSetting = false

    private var index: Int? { stage.setup.state.grip.firstIndex { $0.id == picked } ?? stage.setup.state.grip.indices.first }

    var body: some View {
        VStack(alignment: .leading, spacing: px(10)) {
            if stage.setup.state.grip.count > 1 {
                Choices(options: stage.setup.state.grip.map { ($0.id, $0.kind.name) }, selection: Binding(get: { index.map { stage.setup.state.grip[$0].id } ?? "" }, set: { picked = $0 }))
            }
            if room.isShallow, index != nil { PanelPages(other: "Size|and height of a flag", isSetting: $isSetting) }
            if !room.isShallow || !isSetting { SetPlan(movesGrip: true, selection: $picked).frame(maxWidth: .infinity, maxHeight: room.isShallow ? px(210) : .infinity) }
            if let index, !room.isShallow || isSetting {
                let piece = stage.setup.state.grip[index]
                Text(piece.kind.name.said).font(.label(16)).foregroundStyle(.white)
                Text(piece.kind.note.said).font(.label(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                Fader(title: "Height", value: Binding(get: { Double(piece.position.y) }, set: { v in stage.setup.state.grip[index].position.y = Float(v); stage.aimGrip(index) }), range: 0.4 ... Double(min(stage.manifest?.high.y ?? 3, 4)), label: { say("\($0, digits: 1) m") })
                Fader(title: "Size", value: Binding(get: { Double(piece.width) }, set: { v in
                    stage.setup.state.grip[index].height *= Float(v) / max(piece.width, 0.1)
                    stage.setup.state.grip[index].width = Float(v)
                }), range: 0.6 ... 2.6, label: { say("\($0, digits: 1) m") })
            }
        }
        .onAppear { picked = stage.setup.state.grip.first?.id }
    }
}

struct PracticalPanel: View {
    @Environment(Stage.self) private var stage

    var body: some View {
        VStack(alignment: .leading, spacing: px(10)) {
            PanelTitle(text: "Lamps that belong to the set")
            ForEach(stage.manifest?.practicals(without: stage.setup.state.struck) ?? []) { lamp in
                let now = stage.setup.state.practicals[lamp.id] ?? PracticalSetting()
                Breaker(title: lamp.label, isOn: Binding(get: { now.isOn }, set: { stage.setup.state.practicals[lamp.id] = PracticalSetting(isOn: $0, dimmer: now.dimmer) }))
                if now.isOn {
                    Fader(title: say("\(lamp.label) level"), value: Binding(get: { now.dimmer }, set: { stage.setup.state.practicals[lamp.id] = PracticalSetting(isOn: true, dimmer: $0) }))
                }
            }
        }
    }
}

struct PaintPanel: View {
    @Environment(Stage.self) private var stage
    @State private var group = "walls"

    private var groups: [String] { Set(stage.manifest?.materials.compactMap(\.paint) ?? []).subtracting(["screen"]).sorted { ($0 == "walls" ? "" : $0) < ($1 == "walls" ? "" : $1) } }

    var body: some View {
        VStack(alignment: .leading, spacing: px(10)) {
            if groups.isEmpty {
                Text(say("Nothing here takes paint. The desert is as it is.")).font(.label(14)).foregroundStyle(Theme.dim)
            } else {
                if groups.count > 1 { Choices(options: groups.map { ($0, $0.said.capitalized) }, selection: $group) }
                ColourWheel(title: say("Paint for the \(group)"), colour: Binding(get: { stage.setup.state.paint[group] ?? .one }, set: { stage.setup.state.paint[group] = $0 }), other: stage.setup.state.actors.first?.wardrobe)
                QuietButton(title: say("Bare \(group)"), symbol: "arrow.uturn.backward") { stage.setup.state.paint[group] = nil }
            }
        }
        .onAppear { if !groups.contains(group) { group = groups.first ?? "walls" } }
    }
}

struct WardrobePanel: View {
    @Environment(Stage.self) private var stage
    @State private var part = "a"

    var body: some View {
        let actors = stage.setup.state.actors
        VStack(alignment: .leading, spacing: px(10)) {
            if actors.count > 1 { Choices(options: actors.map { ($0.id, CastMember.named($0.cast).name) }, selection: $part) }
            if let i = actors.firstIndex(where: { $0.id == part }) ?? actors.indices.first {
                ColourWheel(title: say("Dye for \(CastMember.named(actors[i].cast).name)"), colour: Binding(get: { stage.setup.state.actors[i].wardrobe }, set: { stage.setup.state.actors[i].wardrobe = $0 }), other: stage.setup.state.paint["walls"], darkest: 0.25)
                QuietButton(title: "As it came", symbol: "arrow.uturn.backward") { stage.setup.state.actors[i].wardrobe = .one }
            }
        }
    }
}

struct DressingPanel: View {
    @Environment(Stage.self) private var stage

    /// Parts of the building stay. Everything else can go to the props truck.
    /// What is built and not brought: without it there would be a hole.
    private static let fixed: Set<String> = [
        "view", "walls", "floor", "ceiling", "trim", "wild wall", "window frame", "panelling", "ground", "street", "city", "cliffs", "mountains", "kerb", "lighting grid", "windows", "air duct", "manhole", "door",
        "tiles", "pavement", "mirror frame", "ceiling grid", "doors", "swing doors", "handrails", "window sill", "parapet", "roof door", "skylight", "stairhead",
        "lane", "neighbours", "terrace", "steps", "pool", "water", "gate", "coloured window", "cornice", "tile frieze", "dome", "wind tower",
    ]

    /// The second chair of somebody's own location is called `chair 2`, and shares its name with the first.
    private func name(of item: String) -> String {
        let parts = item.split(separator: " "), count = parts.count > 1 ? Int(parts.last ?? "") : nil, base = count == nil ? item : parts.dropLast().joined(separator: " ")
        let name = Prop.all.first { $0.name.lowercased() == base }?.name.said ?? base.said
        return name.prefix(1).uppercased() + name.dropFirst() + (count.map { " " + numeral($0) } ?? "")
    }

    private func isFixed(_ item: String) -> Bool { Self.fixed.contains(item) || Self.fixed.contains(item.replacing(/\ \d+$/, with: "")) }

    var body: some View {
        let items = Set(stage.manifest?.instances.map(\.item) ?? []).filter { !isFixed($0) }.sorted()
        VStack(alignment: .leading, spacing: px(8)) {
            PanelTitle(text: "Tap to strike, tap again to bring back")
            Flow(spacing: px(6)) {
                ForEach(items, id: \.self) { item in
                    let isStruck = stage.setup.state.struck.contains(item)
                    Button {
                        if isStruck { stage.setup.state.struck.remove(item) } else { stage.setup.state.struck.insert(item) }
                        Haptics.thump()
                    } label: {
                        Text(name(of: item)).font(.label(14)).strikethrough(isStruck).foregroundStyle(isStruck ? Theme.dim : .white)
                            .padding(.horizontal, px(11)).frame(minHeight: px(38)).background(.white.opacity(isStruck ? 0.04 : 0.14), in: .rect(cornerRadius: px(5)))
                    }
                    .buttonStyle(Press())
                    .accessibilityLabel(name(of: item)).accessibilityValue(isStruck ? say("Struck") : say("On set")).accessibilityIdentifier("prop.\(item)")
                }
            }
        }
    }
}

struct BlockingPanel: View {
    @Environment(Stage.self) private var stage
    @State private var picked: String?

    var body: some View {
        VStack(alignment: .leading, spacing: px(8)) {
            if stage.setup.state.players.count > 1 {
                Choices(options: stage.setup.state.players.map { ($0.id, CastMember.named($0.cast).name) }, selection: Binding(get: { picked ?? "a" }, set: { picked = $0 }))
                if let a = stage.people["a"], let b = stage.people["b"] {
                    Text(say("\(DistanceFormat.metres(Double(simd_distance(SIMD2(a.feet.x, a.feet.z), SIMD2(b.feet.x, b.feet.z))))) apart")).font(.gear(20)).foregroundStyle(.white).accessibilityIdentifier("apart")
                }
            }
            SetPlan(movesActors: true, selection: $picked)
            Text(say("Drag the actors on the plan. They turn to each other by themselves.")).font(.label(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { picked = stage.setup.state.actors.first?.id }
    }
}

struct GradePanel: View {
    @Environment(Stage.self) private var stage
    var showsWheels = false

    var body: some View {
        @Bindable var stage = stage
        VStack(alignment: .leading, spacing: px(9)) {
            PanelTitle(text: "Film stock")
            Choices(options: FilmLook.all.map { ($0.id, $0.name) }, selection: $stage.setup.grade.look)
            Text(FilmLook.named(stage.setup.grade.look).note.said).font(.label(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            Fader(title: "Look strength", value: $stage.setup.grade.lookStrength)
            Fader(title: "Exposure", value: $stage.setup.grade.exposure, range: -2 ... 2, label: { say("\($0, digits: 1, isSigned: true) stops") })
            Fader(title: "Contrast", value: $stage.setup.grade.contrast, range: 0.6 ... 1.6)
            Fader(title: "Saturation", value: $stage.setup.grade.saturation, range: 0 ... 1.6)
            Fader(title: "Cool to warm", value: $stage.setup.grade.temperature, range: -1 ... 1, label: { numeral($0 * 100, digits: 0, isSigned: true) })
            Fader(title: "Green to magenta", value: $stage.setup.grade.tint, range: -1 ... 1, label: { numeral($0 * 100, digits: 0, isSigned: true) })
            if showsWheels {
                GradeBall(title: "Shadows", offset: $stage.setup.grade.lift)
                GradeBall(title: "Middle", offset: $stage.setup.grade.gamma)
                GradeBall(title: "Highlights", offset: $stage.setup.grade.gain)
            }
            QuietButton(title: "Start again", symbol: "arrow.uturn.backward") { stage.setup.grade = Grade(look: stage.setup.grade.look, lookStrength: stage.setup.grade.lookStrength) }
        }
    }
}

/// A colourist's trackball: push the shadows, the middle or the highlights towards a colour.
struct GradeBall: View {
    var title: String
    @Binding var offset: RGB
    @State private var grip = CGSize.zero
    private static let reach = 0.35

    var body: some View {
        VStack(alignment: .leading, spacing: px(4)) {
            Text(title.said).font(.label(13)).foregroundStyle(Theme.dim)
            if Device.canPoint { ball } else {
                Fader(title: say("\(title), red"), value: $offset.x, range: -Self.reach ... Self.reach, label: number)
                Fader(title: say("\(title), green"), value: $offset.y, range: -Self.reach ... Self.reach, label: number)
                Fader(title: say("\(title), blue"), value: $offset.z, range: -Self.reach ... Self.reach, label: number)
            }
        }
    }

    private func number(_ v: Double) -> String { numeral(v * 100, digits: 0, isSigned: true) }

    /// Red at the right, then green and blue a third of a turn apart, like a vectorscope for people.
    private static let axes = [SIMD2(1.0, 0), SIMD2(cos(2 * .pi / 3), sin(2 * .pi / 3)), SIMD2(cos(4 * .pi / 3), sin(4 * .pi / 3))]

    private var place: SIMD2<Double> { (Self.axes[0] * offset.x + Self.axes[1] * offset.y + Self.axes[2] * offset.z) * (2.0 / 3) / Self.reach }

    private var ball: some View {
        GeometryReader { g in
            let r = min(g.size.width, g.size.height) / 2, p = place
            ZStack {
                Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .pink, .red], center: .center)).opacity(0.55)
                Circle().fill(RadialGradient(colors: [Theme.slate, Theme.slate.opacity(0)], center: .center, startRadius: 0, endRadius: r))
                Circle().stroke(Theme.line)
                Circle().fill(.white).frame(width: px(24), height: px(24)).shadow(color: .black.opacity(0.5), radius: px(3)).offset(x: p.x * r, y: p.y * r)
            }
            .frame(width: r * 2, height: r * 2).frame(maxWidth: .infinity, maxHeight: .infinity)
            .handles(handles(middle: CGPoint(x: g.size.width / 2, y: g.size.height / 2), r))
        }
        .keepsItsSides()
        .frame(height: px(112))
        .accessibilityElement().accessibilityLabel(title.said).accessibilityValue(say("Red \(number(offset.x)), green \(number(offset.y)), blue \(number(offset.z))"))
        .accessibilityAction(named: say("Centre")) { offset = .zero }
        .accessibilityIdentifier("ball.\(title)")
    }
}

private extension GradeBall {
    /// As on the colour wheel: the ball is dragged, and everything round it scrolls. A tap does nothing here, because a grade
    /// that jumps is never what a colourist wants.
    func handles(middle: CGPoint, _ r: CGFloat) -> Handles {
        let ball = CGPoint(x: middle.x + place.x * r, y: middle.y + place.y * r)
        func isOnBall(_ p: CGPoint) -> Bool { hypot(p.x - ball.x, p.y - ball.y) < px(26) }
        return Handles(
            holds: { Device.hasMouse || isOnBall($0) },
            begin: { grip = isOnBall($0) ? CGSize(width: ball.x - $0.x, height: ball.y - $0.y) : .zero; Haptics.click() },
            move: { p in
                var v = SIMD2((p.x + grip.width - middle.x) / r, (p.y + grip.height - middle.y) / r)
                let length = simd_length(v)
                if length > 1 { v /= length }
                offset = RGB(simd_dot(v, Self.axes[0]), simd_dot(v, Self.axes[1]), simd_dot(v, Self.axes[2])) * Self.reach
            }
        )
    }
}

struct KeyPanel: View {
    @Environment(Stage.self) private var stage

    private func value(_ path: WritableKeyPath<KeySettings, Double>) -> Binding<Double> {
        Binding(get: { stage.setup.key?[keyPath: path] ?? 0 }, set: { stage.setup.key?[keyPath: path] = $0 })
    }

    var body: some View {
        @Bindable var stage = stage
        VStack(alignment: .leading, spacing: px(9)) {
            Choices(options: [(Monitor.View.graded, "Picture"), (.matte, "Matte")], selection: $stage.monitor.view)
            PanelTitle(text: "Pull the green")
            Fader(title: "Key strength", value: value(\.strength))
            Fader(title: "Tolerance", value: value(\.tolerance), range: 0 ... 0.8)
            Fader(title: "Edge softness", value: value(\.softness), range: 0 ... 0.6)
            Fader(title: "Spill removed", value: value(\.spill))
            PanelTitle(text: "Place the background")
            Fader(title: "Plate exposure", value: value(\.plateExposure), range: -3 ... 3, label: { say("\($0, digits: 1, isSigned: true) stops") })
            Fader(title: "Plate blur", value: value(\.plateBlur))
            Fader(title: "Plate size", value: value(\.plateScale), range: 0.8 ... 1.6)
            Fader(title: "Black level", value: value(\.blackLift))
            Fader(title: "Grain match", value: value(\.grainMatch))
        }
    }
}
