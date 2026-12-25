import FilmScience
import simd
import StageModel
import StudioCore
import SwiftUI
import Wording

/// A real place, drawn from above to its real measures. Then the wall lies down, and one walks in.
struct LocationScreen: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    var film: UUID
    @State private var place: Location
    @State private var tab = Tab.shape
    @State private var picked: String?
    @State private var isInside = false
    @State private var isLeaving = false
    /// Nil when everything that was moved is kept.
    @State private var saving: Task<Void, Never>?

    enum Tab: String, CaseIterable {
        case shape, holes, props, marks, sun

        var name: String {
            switch self {
            case .shape: "Room"
            case .holes: "Doors, windows"
            case .props: "Furniture"
            case .marks: "People"
            case .sun: "Sun and power"
            }
        }
    }

    init(film: UUID, place: Location) {
        self.film = film
        _place = State(initialValue: place)
    }

    var body: some View {
        ZStack {
            Theme.black.ignoresSafeArea()
            if isInside {
                WalkScreen(place: place) { isInside = false }
            } else {
                VStack(spacing: px(8)) {
                    bar.remoteRegion()
                    let layout = room.isNarrow || room.isTall ? AnyLayout(VStackLayout(spacing: px(8))) : AnyLayout(HStackLayout(alignment: .top, spacing: px(12)))
                    layout {
                        LocationPlan(place: $place, picked: $picked, tab: $tab).frame(maxWidth: .infinity, maxHeight: .infinity).remoteRegion()
                        VStack(alignment: .leading, spacing: px(4)) {
                            Choices(options: Tab.allCases.map { ($0, $0 == .shape && place.isOutside ? "Ground" : $0.name) }, selection: $tab)
                            ScrollView { panel.padding(.bottom, px(20)).frame(maxWidth: .infinity, alignment: .leading) }.scrollIndicators(.never).leavesKeyboard()
                        }
                        .reads().frame(width: room.isNarrow || room.isTall ? nil : px(room.isShallow ? 330 : 390)).frame(maxHeight: room.isNarrow || room.isTall ? room.height * 0.46 : .infinity).remoteRegion()
                    }
                }
                .padding(.horizontal, px(14)).padding(.top, px(8))
            }
        }
        .onChange(of: place) { keepSoon() }
        .onChange(of: game.sheet, initial: true) {
            isInside = game.sheet == "walk"
            if let sheet = game.sheet.flatMap(Tab.init) { tab = sheet; picked = sheet == .holes ? place.openings.first?.id : sheet == .props ? place.pieces.first?.id : nil }
        }
        .onChange(of: tab) { if !owns(picked) { picked = nil } }
        .onDisappear { if saving != nil { keep() } }
        .animation(.easeInOut(duration: 0.3), value: isInside)
    }

    private var bar: some View {
        HStack(spacing: px(10)) {
            BackButton()
            PaperField(title: nil, prompt: "What do you call this place?", text: $place.name, name: "placeName").frame(maxWidth: px(340))
            Spacer(minLength: 0)
            MonitorButton(symbol: "trash", label: "Forget this place") { forget() }.accessibilityIdentifier("dropPlace")
            ActionButton(title: "Walk in", symbol: "figure.walk") { keep(); isInside = true }.accessibilityIdentifier("walkIn")
        }
        .reads()
    }

    private func owns(_ id: String?) -> Bool {
        guard let id else { return true }
        return switch tab {
        case .holes: place.openings.contains { $0.id == id }
        case .props: place.pieces.contains { $0.id == id }
        case .marks: place.marks.contains { $0.id == id }
        default: false
        }
    }

    // MARK: Panels

    @ViewBuilder private var panel: some View {
        switch tab {
        case .shape: ShapePanel(place: $place)
        case .holes: HolesPanel(place: $place, picked: $picked)
        case .props: PropsPanel(place: $place, picked: $picked)
        case .marks: MarksPanel(place: $place, picked: $picked)
        case .sun: SunPanel(place: $place)
        }
    }

    // MARK: Keeping it

    private func keepSoon() {
        saving?.cancel()
        saving = Task {
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { keep() }
        }
    }

    private func keep() {
        saving?.cancel()
        saving = nil
        if !isLeaving { game.keep(place, in: film) }
    }

    private func forget() {
        isLeaving = true
        game.forget(place, in: film)
        Haptics.thump()
        if !game.path.isEmpty { game.path.removeLast() }
    }
}

extension Game {
    /// Takes a measured place into a film, and builds it.
    func keep(_ place: Location, in id: UUID) {
        guard var story = film(id)?.own else { return }
        story.keep(place)
        for place in story.locations ?? [] { content.add(place) }
        rewrite(id, as: story)
    }

    func forget(_ place: Location, in id: UUID) {
        guard var story = film(id)?.own, let stage = try? content.manifest("stage") else { return }
        story.drop(place, for: stage)
        rewrite(id, as: story)
    }
}

/// A measure that is set with two thumbs or typed in steps: walls, sills, the height of a ceiling.
struct Measure: View {
    var title: String
    @Binding var value: Float
    var range: ClosedRange<Float>
    var step: Float = 0.05
    var label: (Float) -> String = { say("\(Double($0), digits: 2) m") }

    var body: some View {
        HStack(spacing: px(6)) {
            Text(title.said).font(.label(14)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: px(4))
            button(-1, "minus")
            Text(label(value)).font(.gear(19)).lineLimit(1).minimumScaleFactor(0.7).frame(width: px(76)).accessibilityHidden(true)
            button(1, "plus")
        }
        .frame(minHeight: px(44)).accessibilityElement(children: .contain).accessibilityLabel(title.said).accessibilityValue(label(value)).accessibilityIdentifier("measure.\(title)")
    }

    private func button(_ way: Float, _ symbol: String) -> some View {
        Button {
            let new = min(max(((value + way * step) / step).rounded() * step, range.lowerBound), range.upperBound)
            if new != value { value = new; Haptics.click() }
        } label: { Image(systemName: symbol).font(.symbol(13, .bold)).foregroundStyle(.white).frame(width: px(44), height: px(36)).background(.white.opacity(0.13), in: .rect(cornerRadius: px(5))).frame(minHeight: px(44)).contentShape(.rect) }
            .buttonStyle(Press()).buttonRepeatBehavior(.enabled).accessibilityLabel(way > 0 ? say("\(title) up") : say("\(title) down")).accessibilityIdentifier("measure.\(title).\(way > 0 ? "up" : "down")")
    }
}

/// A row of choices with a line above it that says what is being chosen.
struct Question<Value: Hashable>: View {
    var title: String
    var options: [(Value, String)]
    @Binding var selection: Value

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title.said).font(.label(14)).foregroundStyle(Theme.dim)
            Choices(options: options.map { (value: $0.0, name: $0.1) }, selection: $selection)
        }
    }
}

private struct ShapePanel: View {
    @Binding var place: Location

    /// Colours that walls are really painted in.
    private static let paints: [(name: String, colour: RGB)] = [
        ("White", RGB(1.25, 1.25, 1.27)), ("Cream", RGB(1.2, 1.08, 0.84)), ("Grey", RGB(0.62, 0.64, 0.68)), ("Sage", RGB(0.6, 0.78, 0.56)), ("Blue", RGB(0.42, 0.62, 0.92)), ("Terracotta", RGB(1, 0.5, 0.33)),
        ("Dark green", RGB(0.14, 0.27, 0.19)), ("Charcoal", RGB(0.14, 0.15, 0.17)),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: px(8)) {
            Choices(options: [(false, "Inside"), (true, "Outside")], selection: Binding(get: { place.isOutside }, set: { outside in
                guard outside != place.isOutside else { return }
                // A yard has other walls, floors and furniture than a flat, so it begins as a yard.
                var new: Location = outside ? .outside(named: place.name) : .room(named: place.name)
                new.key = place.key
                new.facing = place.facing
                new.latitude = place.latitude
                new.day = place.day
                place = new
            }))
            Measure(title: "Width", value: $place.width, range: Location.widths)
            Measure(title: "Depth", value: $place.depth, range: Location.depths)
            Measure(title: place.isOutside ? "Height of the walls" : "Height", value: $place.height, range: Location.heights)
            if place.isOutside {
                Text(say("Where is there a wall?")).font(.label(14)).foregroundStyle(Theme.dim)
                Flow(spacing: px(6)) { ForEach(Location.Wall.allCases, id: \.self) { wall in Breaker(title: wall.name, isOn: Binding(get: { place.walls.contains(wall) }, set: { if $0 { place.walls.insert(wall) } else { place.walls.remove(wall) } })).fixedSize() } }
            } else {
                Breaker(title: "The front wall can be taken out", isOn: $place.opensUp)
                Text(place.opensUp ? say("As on a sound stage: the camera may stand where the wall was.") : say("A real room. The camera has only the space that there is.")).font(.script(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            }
            Question(title: "The ground", options: Location.Ground.allCases.map { ($0, $0.name) }, selection: $place.ground)
            Question(title: "The walls", options: Location.Surface.allCases.map { ($0, $0.name) }, selection: $place.surface)
            Text(say("Their colour")).font(.label(14)).foregroundStyle(Theme.dim)
            Flow(spacing: px(8)) {
                swatch("As it is|the colour of a wall", .one)
                ForEach(Self.paints, id: \.name) { swatch($0.name, $0.colour) }
            }
        }
    }

    private func swatch(_ name: String, _ colour: RGB) -> some View {
        let isOn = place.paint == colour
        return Button { place.paint = colour; Haptics.click() } label: {
            Circle().fill(Color(colour * (place.surface == .paint ? 0.75 : 0.6))).overlay(Circle().stroke(.white.opacity(isOn ? 1 : 0.3), lineWidth: px(isOn ? 3 : 1))).frame(width: px(36), height: px(36)).frame(width: px(44), height: px(44)).contentShape(.circle)
        }
        .buttonStyle(Press(shape: .circle)).accessibilityLabel(name.said).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

extension Location.Wall {
    var name: String {
        switch self {
        case .back: "Back wall"
        case .right: "Right wall"
        case .front: "Front wall"
        case .left: "Left wall"
        }
    }
}

private struct HolesPanel: View {
    @Binding var place: Location
    @Binding var picked: String?

    var body: some View {
        VStack(alignment: .leading, spacing: px(8)) {
            if place.openings.count < Location.mostOpenings {
                Flow(spacing: px(8)) {
                    QuietButton(title: "A window", symbol: "window.casement") { add(isDoor: false) }.accessibilityIdentifier("addWindow")
                    QuietButton(title: "A door", symbol: "door.left.hand.closed") { add(isDoor: true) }.accessibilityIdentifier("addDoor")
                }
            }
            if let i = place.openings.firstIndex(where: { $0.id == picked }) {
                detail($place.openings[i], i)
            } else {
                ForEach(place.openings) { hole in
                    QuietButton(title: hole.isDoor ? say("Door, \(hole.wall.name)") : say("Window, \(hole.wall.name)"), symbol: hole.isDoor ? "door.left.hand.closed" : "window.casement") { picked = hole.id }
                }
                Text(say("Tap a door or a window to measure it, or drag it along its wall.")).font(.script(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            }
            if !place.isOutside { Question(title: "What is behind the windows?", options: [(Location.View.street, "A street"), (.city, "A city at night"), (.nothing, "Only sky")], selection: $place.view) }
        }
    }

    private func add(isDoor: Bool) {
        let walls = Location.Wall.allCases.filter { place.standing.contains($0) }
        guard let wall = walls.min(by: { a, b in place.openings.count { $0.wall == a } < place.openings.count { $0.wall == b } }) else { return }
        let hole = Location.Opening(isDoor: isDoor, wall: wall)
        place.openings.append(hole)
        place.tidy()
        picked = hole.id
        Haptics.click()
    }

    @ViewBuilder private func detail(_ hole: Binding<Location.Opening>, _ i: Int) -> some View {
        let wall = place.length(of: hole.wrappedValue.wall)
        HStack {
            Text(hole.wrappedValue.isDoor ? say("The door") : say("The window")).font(.label(16))
            Spacer()
            MonitorButton(symbol: "checkmark", label: "Done") { picked = nil }
            MonitorButton(symbol: "trash", label: "Take it out") { picked = nil; place.openings.remove(at: i); Haptics.thump() }.accessibilityIdentifier("dropHole")
        }
        Choices(options: Location.Wall.allCases.filter { place.standing.contains($0) }.map { ($0, $0.name) }, selection: Binding(get: { hole.wrappedValue.wall }, set: { hole.wrappedValue.wall = $0; place.tidy() }))
        Measure(title: "Width", value: hole.width, range: 0.4 ... max(wall - 0.2, 0.5))
        Measure(title: "Height", value: hole.height, range: 0.4 ... max(place.height - hole.wrappedValue.sill - 0.1, 0.5))
        if !hole.wrappedValue.isDoor {
            Measure(title: "Above the floor", value: hole.sill, range: 0 ... max(place.height - 0.5, 0.1))
            Question(title: "What hangs in front of it?", options: [(Location.Cover.bare, "Nothing"), (.curtains, "Curtains"), (.blinds, "Blinds")], selection: hole.cover)
        }
        Measure(title: "From the middle of the wall", value: hole.offset, range: -max((wall - hole.wrappedValue.width) / 2, 0.05) ... max((wall - hole.wrappedValue.width) / 2, 0.05))
    }
}

private struct PropsPanel: View {
    @Binding var place: Location
    @Binding var picked: String?
    @State private var shelf = Prop.Shelf.seats

    var body: some View {
        VStack(alignment: .leading, spacing: px(8)) {
            if let i = place.pieces.firstIndex(where: { $0.id == picked }), let prop = Prop.named(place.pieces[i].prop) {
                HStack(spacing: px(8)) {
                    Text(prop.name.said).font(.label(16)).lineLimit(1)
                    Spacer(minLength: 0)
                    if prop.stands != .hanging {
                        MonitorButton(symbol: "rotate.left", label: "Turn left") { turn(i, 1) }.accessibilityIdentifier("turnLeft")
                        MonitorButton(symbol: "rotate.right", label: "Turn right") { turn(i, -1) }.accessibilityIdentifier("turnRight")
                    }
                    MonitorButton(symbol: "trash", label: "Take it out") { picked = nil; place.pieces.remove(at: i); Haptics.thump() }.accessibilityIdentifier("dropPiece")
                    MonitorButton(symbol: "checkmark", label: "Done") { picked = nil }.accessibilityIdentifier("pieceDone")
                }
                Text(size(prop)).font(.script(12)).foregroundStyle(Theme.dim)
            }
            Choices(options: Prop.Shelf.allCases.map { ($0, $0.name) }, selection: $shelf)
            Flow(spacing: px(6)) {
                ForEach(Prop.all.filter { $0.shelf == shelf }) { prop in
                    Button { bring(prop) } label: {
                        Label(prop.name.said, systemImage: "plus").font(.label(14)).foregroundStyle(.white).padding(.horizontal, px(11)).frame(minHeight: px(40)).background(.white.opacity(0.14), in: .rect(cornerRadius: px(5)))
                    }
                    .buttonStyle(Press()).disabled(place.pieces.count >= Location.mostPieces || prop.stands == .hanging && place.standing.isEmpty).accessibilityIdentifier("bring.\(prop.id)")
                }
            }
            Text(place.pieces.count >= Location.mostPieces ? say("The room is full.") : say("Tap to bring something in. Drag it on the plan.")).font(.script(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func size(_ prop: Prop) -> String { say("\(Double(prop.size.x), digits: 2) by \(Double(prop.size.z), digits: 2) metres, \(Double(prop.size.y), digits: 2) high") }

    private func turn(_ i: Int, _ way: Float) {
        // In eighths. Nobody furnishes a room to the degree.
        place.pieces[i].turn = ((place.pieces[i].turn / (.pi / 12)).rounded() + way) * (.pi / 12)
        place.settle(&place.pieces[i])
        Haptics.click()
    }

    private func bring(_ prop: Prop) {
        var spot = SIMD2<Float>.zero
        // Small things go onto a table, if there is a free one. The rest looks for an empty piece of floor.
        if prop.stands == .onTop, let table = place.pieces.first(where: { t in Prop.named(t.prop)?.top != nil && !place.pieces.contains { Prop.named($0.prop)?.stands == .onTop && place.covers(t, $0.x, $0.z) } }) {
            spot = SIMD2(table.x, table.z)
        } else if prop.stands == .floor {
            let half = max(prop.size.x, prop.size.z) / 2
            let tries = stride(from: -place.depth / 2 + half, through: place.depth / 2 - half, by: 0.3).flatMap { z in stride(from: -place.width / 2 + half, through: place.width / 2 - half, by: 0.3).map { SIMD2($0, z) } }
            spot = tries.first { p in !place.pieces.contains { place.covers($0, p.x, p.y, air: half) } } ?? .zero
        }
        var piece = Location.Piece(prop: prop.id, x: spot.x, z: spot.y)
        place.settle(&piece)
        place.pieces.append(piece)
        picked = piece.id
        Haptics.thump()
    }
}

private struct MarksPanel: View {
    @Binding var place: Location
    @Binding var picked: String?

    var body: some View {
        VStack(alignment: .leading, spacing: px(8)) {
            Text(say("Places where somebody can stand. The script and the director send people from one to the next.")).font(.script(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            if let i = place.marks.firstIndex(where: { $0.id == picked }) {
                PaperField(title: "What do you call this spot?", prompt: "At the window", text: Binding(get: { place.marks[i].label.said }, set: { place.marks[i].label = $0 }), name: "markName")
                HStack(spacing: px(8)) {
                    MonitorButton(symbol: "rotate.left", label: "Turn left") { place.marks[i].facing += .pi / 8; Haptics.click() }
                    MonitorButton(symbol: "rotate.right", label: "Turn right") { place.marks[i].facing -= .pi / 8; Haptics.click() }
                    Spacer()
                    if place.marks.count > 2 { MonitorButton(symbol: "trash", label: "Take it out") { picked = nil; place.marks.remove(at: i); Haptics.thump() } }
                    MonitorButton(symbol: "checkmark", label: "Done") { picked = nil }
                }
            } else {
                Flow(spacing: px(6)) { ForEach(place.marks) { mark in QuietButton(title: mark.label, symbol: "figure.stand") { picked = mark.id } } }
            }
            if place.marks.count < Location.mostMarks {
                QuietButton(title: "Another spot", symbol: "plus") {
                    let mark = Mark(id: UUID().uuidString, label: say("Spot \(place.marks.count + 1)"), position: SIMD3(0, 0, 0), facing: 0)
                    place.marks.append(mark)
                    picked = mark.id
                }
                .accessibilityIdentifier("addMark")
            }
        }
    }
}

private struct SunPanel: View {
    @Binding var place: Location

    private static let winds: [(Double, String)] = [(0, "North"), (45, "North-east"), (90, "East"), (135, "South-east"), (180, "South"), (225, "South-west"), (270, "West"), (315, "North-west")]

    var body: some View {
        VStack(alignment: .leading, spacing: px(8)) {
            Question(title: "You look at the back wall. Which way is that?", options: Self.winds, selection: $place.facing)
            Measure(title: "The day of the shoot", value: Binding(get: { Float(place.day) }, set: { place.day = Int($0.rounded()) }), range: 1 ... 365, step: 1) { Self.date(Int($0.rounded())) }
            Measure(title: "Latitude", value: Binding(get: { Float(place.latitude) }, set: { place.latitude = Double($0) }), range: -65 ... 65, step: 0.5) { numeral(Double($0), digits: 1, unit: "°") }
            if !place.isOutside { Measure(title: "What the fuse gives", value: Binding(get: { Float(place.amperes) }, set: { place.amperes = Double($0) }), range: 6 ... 63, step: 1) { say("\(Double($0), digits: 0) A") } }
            VStack(alignment: .leading, spacing: px(6)) {
                if let light = place.daylight { Label(say("The sun rises at \(clock(light.lowerBound)) and sets at \(clock(light.upperBound))"), systemImage: "sunrise") } else { Label(say("The sun does not set, or does not rise, on that day."), systemImage: "sunrise") }
                if !place.isOutside {
                    ForEach(place.openings.filter { !$0.isDoor }) { window in
                        let hours = place.sunlit(through: window)
                        Label(hours.isEmpty ? say("\(window.wall.name): never any sun in this window") : say("\(window.wall.name): sun in this window from \(hours.map { say("\(clock($0.lowerBound)) to \(clock($0.upperBound))") }.joined(separator: say(" and ")))"), systemImage: hours.isEmpty ? "sun.min" : "sun.max.fill")
                    }
                }
            }
            .font(.label(14)).foregroundStyle(Theme.lamp).fixedSize(horizontal: false, vertical: true)
            Text(say("Sun time, in which it stands highest at twelve. Your clock may say something else by up to an hour or two.")).font(.script(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func clock(_ hour: Double) -> String { let m = Int((hour * 60 / 5).rounded()) * 5; return numerals(String(format: "%d:%02d", m / 60, m % 60)) }

    /// The day by its number, in the calendar of the reader.
    static func date(_ day: Int) -> String {
        var start = DateComponents()
        (start.year, start.month, start.day) = (2027, 1, 1)
        let world = Calendar(identifier: .gregorian)
        guard let first = world.date(from: start), let date = world.date(byAdding: .day, value: day - 1, to: first) else { return numeral(day) }
        let format = DateFormatter()
        format.locale = Wording.language.locale
        format.calendar = Calendar(identifier: Wording.language == .persian ? .persian : .gregorian)
        format.setLocalizedDateFormatFromTemplate("d MMM")
        return format.string(from: date)
    }
}
