import FilmScience
import Observation
import StageModel
import StudioCore
import SwiftUI
import Wording

/// The film as a real production: every setup, lamp, day and bill, and what will go wrong. Worked out from the film on the stage.
struct PlanScreen: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    var id: UUID
    @State private var desk: PlanDesk
    @State private var tab = Tab.overview

    enum Tab: String, CaseIterable {
        case overview, shots, things, light, days, todo, kit, money

        var name: String {
            switch self {
            case .overview: "What to expect"
            case .shots: "Storyboard"
            case .things: "Set and clothes"
            case .light: "Light and power"
            case .days: "Days"
            case .todo: "Do not forget"
            case .kit: "What I have"
            case .money: "Money"
            }
        }
    }

    init(film: FilmProject) {
        id = film.id
        _desk = State(initialValue: PlanDesk(film))
    }

    var body: some View {
        VStack(spacing: px(6)) {
            HStack(spacing: px(8)) {
                BackButton()
                Text(say("The plan|of a film")).font(.title(22)).lineLimit(1).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                #if !os(tvOS)
                if desk.plan != nil { BookButton(desk: desk) }
                #endif
            }
            .remoteRegion()
            if let plan = desk.plan {
                Choices(options: Tab.allCases.filter { desk.film.isOwn || $0 != .kit && $0 != .money }.map { ($0, $0.name) }, selection: $tab).remoteRegion()
                ScrollView { sheet(plan).padding(.bottom, px(40)).frame(maxWidth: px(940)).frame(maxWidth: .infinity) }.scrollIndicators(.never).leavesKeyboard().id(tab).remoteRegion()
            } else {
                Spacer()
                Working(text: desk.crew.note.isEmpty ? say("The assistant director counts the days") : desk.crew.note, share: desk.crew.share)
                Spacer()
            }
        }
        .padding(.horizontal, px(14)).padding(.top, px(8)).background(Theme.black.ignoresSafeArea()).reads()
        .task { await desk.work(out: game) }
        .onChange(of: game.sheet, initial: true) { if let sheet = game.sheet.flatMap(Tab.init) { tab = sheet } }
        .onDisappear { game.clear { $0.pilot = nil } }
    }

    @ViewBuilder private func sheet(_ plan: ProductionPlan) -> some View {
        switch tab {
        case .overview: Overview(film: desk.film, plan: plan)
        case .shots: Storyboard(desk: desk, plan: plan)
        case .things: ThingsSheet(desk: desk, plan: plan)
        case .light: LightSheet(film: desk.film, plan: plan)
        case .days: DaySheet(film: desk.film, plan: plan)
        case .todo: TodoSheet(desk: desk, plan: plan)
        case .kit: KitSheet(desk: desk, plan: plan)
        case .money: MoneySheet(desk: desk, plan: plan)
        }
    }
}

/// The film on the assistant director's desk, and the plan that was made from it.
@Observable
final class PlanDesk {
    private(set) var film: FilmProject
    private(set) var plan: ProductionPlan?
    private(set) var stills: [String: CGImage] = [:]
    let crew = CrewRoom()
    @ObservationIgnored private var calls: [CrewCall] = []
    @ObservationIgnored private var manifests: [String: SetManifest] = [:]

    init(_ film: FilmProject) { self.film = film }

    /// The crew goes through the whole film once, and then somebody adds it all up.
    func work(out game: Game) async {
        guard plan == nil else { return }
        do {
            film = try await crew.prepare(film, for: .shots, game: game)
            game.store(film)
            calls = try film.scenes.map(game.company.call)
            for work in film.scenes { manifests[work.state.set] = try game.content.manifest(work.state.set) }
            await count()
            await develop(game)
        } catch is CancellationError {} catch {
            game.problem = say("The set could not be prepared. \(error.localizedDescription)")
            if !game.path.isEmpty { game.path.removeLast() }
        }
    }

    private func count() async {
        let film = film, calls = calls, manifests = manifests
        plan = await Task.detached(priority: .userInitiated) {
            ProductionPlan(film, manifests: { manifests[$0] }, people: { i, t in film.scenes[i].performance.map { calls[i].people(film.scenes[i].state, $0, at: t) } ?? [:] })
        }.value
    }

    /// One frame of every setup.
    private func develop(_ game: Game) async {
        for setup in plan?.setups ?? [] {
            try? await Task.sleep(for: .milliseconds(30))
            guard !Task.isCancelled, let shot = film.scenes[setup.scene].shot(setup.shot) else { return }
            stills[setup.id] = game.still(film.scenes[setup.scene], shot: shot, at: setup.time, grade: film.grade, width: 800, samples: 4)
        }
    }

    // MARK: What the player says

    func tick(_ item: String, game: Game) {
        var ticks = film.ticks ?? []
        if ticks.contains(item) { ticks.remove(item) } else { ticks.insert(item) }
        film.ticks = ticks
        game.store(film)
    }

    var kit: Kit { film.own?.kit ?? Kit() }

    /// Changes what there is, and counts again.
    func change(_ game: Game, _ edit: (inout Kit) -> Void) {
        var kit = kit
        edit(&kit)
        guard kit != self.kit else { return }
        film.own?.kit = kit
        game.store(film)
        Task { await count() }
    }

    func manifest(_ set: String) -> SetManifest? { manifests[set] }
}

// MARK: The overview

private struct Figure: View {
    var value: String
    var name: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.gear(34)).lineLimit(1).minimumScaleFactor(0.6)
            Text(name.said).font(.label(13)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(px(12)).frame(maxWidth: .infinity, alignment: .leading).background(Theme.slate, in: .rect(cornerRadius: px(6))).accessibilityElement(children: .combine)
    }
}

private struct Overview: View {
    var film: FilmProject
    var plan: ProductionPlan

    var body: some View {
        VStack(alignment: .leading, spacing: px(14)) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: px(118)), spacing: px(8))], spacing: px(8)) {
                Figure(value: clock(plan.seconds), name: "Length")
                Figure(value: numeral(plan.days.count), name: "Days of shooting")
                Figure(value: numeral(plan.setups.count), name: "Setups")
                Figure(value: numeral(plan.places.count), name: "Locations")
                Figure(value: numeral(plan.calls.count), name: "Actors")
                Figure(value: numeral(plan.crew), name: "Behind the camera")
            }
            Text(plan.warnings.isEmpty ? say("Nothing stands in the way that the plan can see. Now go and find what it cannot.") : say("What will not work by itself")).font(.title(20)).accessibilityAddTraits(.isHeader)
            ForEach(plan.warnings) { WarningCard(warning: $0) }
        }
        .accessibilityIdentifier("overview")
    }
}

struct WarningCard: View {
    @Environment(Game.self) private var game
    var warning: ProductionPlan.Warning

    var body: some View {
        HStack(alignment: .top, spacing: px(12)) {
            Image(systemName: warning.weight.symbol).font(.symbol(18)).foregroundStyle(warning.weight.colour).frame(width: px(26))
            VStack(alignment: .leading, spacing: px(3)) {
                Text(warning.title.said).font(.label(17))
                Text(warning.advice.said).font(.script(14)).foregroundStyle(.white.opacity(0.8))
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(px(12)).frame(maxWidth: .infinity, alignment: .leading).background(Theme.slate, in: .rect(cornerRadius: px(6)))
        .accessibilityElement(children: .combine).accessibilityLabel(say("\(warning.weight.name): \(warning.title.said). \(warning.advice.said)")).readByRemote()
    }
}

extension ProductionPlan.Warning.Weight {
    var symbol: String {
        switch self {
        case .stops: "exclamationmark.octagon.fill"
        case .costs: "exclamationmark.triangle.fill"
        case .mind: "eye.fill"
        }
    }

    var colour: Color {
        switch self {
        case .stops: Theme.record
        case .costs: Theme.lamp
        case .mind: Color(red: 0.62, green: 0.82, blue: 1)
        }
    }

    var name: String {
        switch self {
        case .stops: say("Stops the shoot")
        case .costs: say("Costs time or money")
        case .mind: say("Keep in mind")
        }
    }
}

// MARK: The storyboard

private struct Storyboard: View {
    var desk: PlanDesk
    var plan: ProductionPlan

    var body: some View {
        LazyVStack(alignment: .leading, spacing: px(16)) {
            ForEach(plan.scenes) { scene in
                Text(say("\(scene.index + 1). \(scene.heading)")).font(.script(16, bold: true))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: px(230)), spacing: px(12), alignment: .top)], spacing: px(12)) { ForEach(scene.setups) { SetupCard(setup: $0, picture: desk.stills[$0.id], cast: desk.film) } }
            }
        }
        .accessibilityIdentifier("storyboard")
    }
}

private struct SetupCard: View {
    var setup: ProductionPlan.Setup
    var picture: CGImage?
    var cast: FilmProject

    var body: some View {
        VStack(alignment: .leading, spacing: px(5)) {
            ZStack {
                Theme.slate
                if let picture { Image(decorative: picture, scale: 1).resizable().scaledToFit() } else { ProgressView().tint(.white) }
            }
            .aspectRatio(picture.map { CGFloat($0.width) / CGFloat($0.height) } ?? 2.39, contentMode: .fit).clipShape(.rect(cornerRadius: px(3)))
            HStack(alignment: .firstTextBaseline) {
                Text(setup.number).font(.gear(22)).foregroundStyle(Theme.lamp)
                Text(setup.title).font(.label(15)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Text(say("\(setup.minutes) min")).font(.gear(16)).foregroundStyle(Theme.dim)
            }
            Text(setup.camera).font(.script(12)).foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(px(10)).background(.white.opacity(0.06), in: .rect(cornerRadius: px(6))).accessibilityElement(children: .combine).readByRemote()
    }
}

extension ProductionPlan.Setup {
    var title: String { size.map { $0.name.said } ?? name.said }

    /// Everything the camera assistant asks before the case is opened.
    var camera: String {
        let far = distance.map { say("\($0, digits: 1) m away") }, sharpness = sharp.upperBound > 60 ? say("sharp from \(sharp.lowerBound, digits: 1) m on") : say("sharp from \(sharp.lowerBound, digits: 1) to \(sharp.upperBound, digits: 1) m")
        return [say("\(lens, digits: 0) mm"), say("\(height, digits: 1) m high"), far, say("T\(stop, digits: 1)"), filter > 0.05 ? say("ND \(filter, digits: 0)") : nil, sharpness, move.name.said].compactMap(\.self).joined(separator: say(", "))
    }
}

// MARK: Light

private struct LightSheet: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    var film: FilmProject
    var plan: ProductionPlan

    var body: some View {
        VStack(alignment: .leading, spacing: px(18)) {
            Text(say("To order: \(plan.lamps.isEmpty ? say("nothing, the sun is enough") : plan.lamps.map { say("\($0.count) × \($0.fixture.name)") }.joined(separator: say(", ")))")).font(.label(16)).foregroundStyle(Theme.lamp).fixedSize(horizontal: false, vertical: true)
            ForEach(plan.scenes) { scene in
                let layout = room.isNarrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: px(10))) : AnyLayout(HStackLayout(alignment: .top, spacing: px(16)))
                layout {
                    LightPlan(work: film.scenes[scene.index], manifest: try? game.content.manifest(scene.set), location: film.own?.location(scene.set), setups: scene.setups, names: film.names(in: film.scenes[scene.index]))
                        .frame(maxWidth: room.isNarrow ? .infinity : px(380)).aspectRatio(1.05, contentMode: .fit)
                    VStack(alignment: .leading, spacing: px(6)) {
                        Text(say("\(scene.index + 1). \(scene.heading)")).font(.script(15, bold: true)).fixedSize(horizontal: false, vertical: true)
                        ForEach(film.scenes[scene.index].state.lights.filter(\.isOn)) { lamp in
                            Text(say("\(lamp.name.said): \(Fixture.named(lamp.fixture).name), \(Double(lamp.position.y), digits: 1) m high, \(lamp.dimmer * 100, digits: 0)%")).font(.script(13)).fixedSize(horizontal: false, vertical: true)
                        }
                        if scene.lamps.isEmpty { Text(say("No lamps. Bring a white board and something black.")).font(.script(13)) }
                        Text(say("\(scene.watts, digits: 0) watts, \(scene.amperes, digits: 1) amperes at 230 volts")).font(.gear(17)).foregroundStyle(scene.amperes > 13 ? Theme.record : Theme.lamp)
                    }
                }
                .accessibilityElement(children: .combine).readByRemote()
            }
        }
        .accessibilityIdentifier("lightSheet")
    }
}

// MARK: Set and clothes

private struct ThingsSheet: View {
    @Environment(\.room) private var room
    var desk: PlanDesk
    var plan: ProductionPlan

    var body: some View {
        VStack(alignment: .leading, spacing: px(18)) {
            ForEach(Breakdown.all(in: desk.film, plan: plan)) { scene in
                let layout = room.isNarrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: px(10))) : AnyLayout(HStackLayout(alignment: .top, spacing: px(16)))
                layout {
                    if let picture = plan.widest(scene.id).flatMap({ desk.stills[$0.id] }) {
                        Image(decorative: picture, scale: 1).resizable().scaledToFit().clipShape(.rect(cornerRadius: px(3))).frame(maxWidth: room.isNarrow ? .infinity : px(380))
                    }
                    BreakdownList(scene: scene).frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine).readByRemote()
            }
        }
        .accessibilityIdentifier("things")
    }
}

/// People, clothes, objects, furniture and colours of one scene.
private struct BreakdownList: View {
    var scene: Breakdown

    var body: some View {
        VStack(alignment: .leading, spacing: px(8)) {
            Text(say("\(scene.id + 1). \(scene.heading)")).font(.script(15, bold: true)).fixedSize(horizontal: false, vertical: true)
            ForEach(scene.people) { person in
                HStack(spacing: px(10)) {
                    Face(member: .named(person.member)).frame(width: px(40), height: px(40))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(person.name).font(.label(15))
                        Text(person.clothes.isEmpty ? say("Nobody has written what they wear.") : person.clothes).font(.script(13)).foregroundStyle(person.clothes.isEmpty ? Theme.dim : .white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if let dye = person.dye { Swatch(colour: dye) }
                }
            }
            line("In their hands", scene.objects)
            line("In the room", scene.things.map { $0.count == 1 ? $0.name.said : say("\($0.count) × \($0.name)") }.joined(separator: say(", ")))
            if !scene.paint.isEmpty {
                HStack(spacing: px(12)) { ForEach(scene.paint) { paint in HStack(spacing: px(6)) { Swatch(colour: paint.colour); Text(paint.id.said).font(.label(13)) } } }
            }
        }
    }

    @ViewBuilder private func line(_ title: String, _ text: String) -> some View {
        if !text.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(title.said).font(.label(12)).foregroundStyle(Theme.dim)
                Text(text).font(.script(13)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct Swatch: View {
    var colour: RGB

    var body: some View { RoundedRectangle(cornerRadius: px(3)).fill(Color(colour)).frame(width: px(24), height: px(24)).overlay(RoundedRectangle(cornerRadius: px(3)).stroke(.white.opacity(0.4), lineWidth: px(1))) }
}

extension ProductionPlan {
    /// The setup that shows most of the set.
    func widest(_ scene: Int) -> Setup? { setups.filter { $0.scene == scene }.min { ($0.angle == .master ? 0 : 1, $0.lens) < ($1.angle == .master ? 0 : 1, $1.lens) } }
}

// MARK: Days

struct DaySheet: View {
    var film: FilmProject
    var plan: ProductionPlan

    var body: some View {
        VStack(alignment: .leading, spacing: px(12)) {
            ForEach(plan.days) { day in
                VStack(alignment: .leading, spacing: px(6)) {
                    HStack(alignment: .firstTextBaseline, spacing: px(10)) {
                        Text(say("Day \(day.number)")).font(.title(20))
                        if let date = film.own?.kit?.date(of: day.number) { Text(date).font(.label(15)).foregroundStyle(Theme.dim) }
                        Spacer(minLength: 0)
                        Text(plan.hours(of: day)).font(.gear(20)).foregroundStyle(Theme.lamp)
                    }
                    Text(plan.place(of: day)).font(.label(15))
                    ForEach(Array(day.slots.enumerated()), id: \.offset) { _, slot in Text(plan.work(in: slot)).font(.script(14)).foregroundStyle(.white.opacity(0.85)) }
                    Text(plan.people(on: day, of: film)).font(.script(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                }
                .padding(px(14)).frame(maxWidth: .infinity, alignment: .leading).background(Theme.slate, in: .rect(cornerRadius: px(6))).accessibilityElement(children: .combine).readByRemote()
            }
            Text(say("Counted for a crew that has done it before: twenty minutes from one setup to the next, five takes of each, an hour for lunch.")).font(.script(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityIdentifier("daySheet")
    }
}

/// A day in words, the same ones on the screen and in the book.
extension ProductionPlan {
    func hours(of day: Day) -> String {
        func clock(_ hour: Double) -> String { let m = Int((hour * 60 / 15).rounded()) * 15; return numerals(String(format: "%02d:%02d", m / 60 % 24, m % 60)) }
        return say("\(clock(day.call)) to \(clock(day.wrap))")
    }

    func place(of day: Day) -> String {
        switch day.light {
        case .day: say("\(day.place), by day")
        case .dusk: say("\(day.place), in the last light")
        case .night: say("\(day.place), at night")
        }
    }

    func work(in slot: Slot) -> String {
        slot.isRest ? say("Scene \(slot.scene + 1), the rest of it: \(slot.minutes) minutes") : say("Scene \(slot.scene + 1), \(scenes[slot.scene].setups.count) setups: \(slot.minutes) minutes")
    }

    func people(on day: Day, of film: FilmProject) -> String {
        let here = calls.filter { $0.value.contains(day.number) }.keys.sorted().map { film.script.character($0) }
        return here.isEmpty ? say("No actors") : say("With \(here.joined(separator: say(", ")))")
    }
}

/// A day in the calendar that the language counts in.
func calendarDay(_ date: Date, isWhole: Bool = false) -> String {
    var style = Date.FormatStyle(locale: Wording.language.locale, calendar: Calendar(identifier: Wording.language == .persian ? .persian : .gregorian)).day()
    style = isWhole ? style.weekday(.wide).month(.wide) : style.month(.abbreviated)
    return date.formatted(style)
}

extension Kit {
    /// The date of a day of shooting, if the first one is known.
    func date(of number: Int) -> String? {
        guard let firstDay, let date = Calendar.current.date(byAdding: .day, value: number - 1, to: firstDay) else { return nil }
        return calendarDay(date, isWhole: true)
    }
}

// MARK: What must not be forgotten

private struct TodoSheet: View {
    @Environment(Game.self) private var game
    var desk: PlanDesk
    var plan: ProductionPlan
    @State private var open: String?

    var body: some View {
        let answered = Checklist.answered(in: desk.film, plan: plan), ticks = desk.film.ticks ?? []
        VStack(alignment: .leading, spacing: px(8)) {
            Text(say("The game has ticked what your film in here already answers. The rest is for you, out there.")).font(.script(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            ForEach(Checklist.lists(for: desk.film, plan: plan)) { list in
                let done = list.items.count { answered.contains($0.id) || ticks.contains($0.id) }, isOpen = open == list.id
                Button { withAnimation(.easeOut(duration: 0.2)) { open = isOpen ? nil : list.id }; Haptics.click() } label: {
                    HStack(spacing: px(12)) {
                        Image(systemName: list.symbol).font(.symbol(17)).frame(width: px(28))
                        Text(list.name.said).font(.label(18))
                        Spacer(minLength: 0)
                        Text(say("\(done) of \(list.items.count)")).font(.gear(18)).foregroundStyle(done == list.items.count ? .green : Theme.lamp)
                        Image(systemName: "chevron.down").font(.symbol(12, .semibold)).rotationEffect(.degrees(isOpen ? 180 : 0)).opacity(0.6)
                    }
                    .foregroundStyle(.white).padding(.horizontal, px(14)).frame(minHeight: px(52)).background(Theme.slate, in: .rect(cornerRadius: px(6))).contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityIdentifier("list.\(list.id)")
                if isOpen { ForEach(list.items) { item in row(item, isAnswered: answered.contains(item.id), isTicked: ticks.contains(item.id)) } }
            }
        }
    }

    private func row(_ item: Checklist.Item, isAnswered: Bool, isTicked: Bool) -> some View {
        let isDone = isAnswered || isTicked
        return Button { desk.tick(item.id, game: game); Haptics.thump() } label: {
            HStack(alignment: .top, spacing: px(12)) {
                Image(systemName: isDone ? "checkmark.square.fill" : "square").font(.symbol(20)).foregroundStyle(isAnswered ? Theme.dim : isDone ? .green : .white).frame(width: px(28))
                VStack(alignment: .leading, spacing: px(2)) {
                    Text(item.title.said).font(.label(16)).strikethrough(isDone, color: Theme.dim)
                    Text(item.why.said).font(.script(13)).foregroundStyle(.white.opacity(0.7))
                }
                .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white).padding(.horizontal, px(14)).padding(.vertical, px(6)).frame(minHeight: px(44)).contentShape(.rect)
        }
        .buttonStyle(Press()).disabled(isAnswered).accessibilityLabel(item.title.said).accessibilityValue(isDone ? say("Done") : say("Not done yet")).accessibilityHint(item.why.said).accessibilityIdentifier("todo.\(item.id)")
    }
}
