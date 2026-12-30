import StageEngine
import StageModel
import StudioCore
import SwiftUI
import Wording

/// One thing in the hand: turned, looked into, taken apart, switched on.
struct ItemScreen: View {
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room
    var item: Equipment
    @State private var table = Turntable()
    @State private var model: String

    init(item: Equipment) {
        self.item = item
        _model = State(initialValue: item.models[0].id)
    }

    /// Before the thing is on the table for the first time there is nothing to count.
    private var parts: [Equipment.Part] { item.parts(of: model, present: Set(EquipmentModel.find(item.id, model)?.parts.map(\.id) ?? [])) }

    var body: some View {
        let parts = parts
        ZStack(alignment: .topLeading) {
            TableScreen(table: table, parts: parts.map { PartName(id: $0.id, name: $0.name.said) }, showsNames: table.spread > 0.35, pick: { table.picked = $0 == table.picked ? nil : $0; Haptics.click() }) {
                words(parts)
            } desk: {
                desk
            }
            BackButton().inCorner(isOverWords: true)
        }
        .onAppear {
            table.open(item.id, model, on: stage)
            game.sound.ambience(set: nil)
        }
        .onChange(of: model) { table.put(item.id, model); game.sound.play(.page(model.count), gain: 0.3) }
        .task { if let guide = game.guide { await demonstrate(guide) } }
    }

    // MARK: Handles

    @ViewBuilder private var desk: some View {
        let width = px(room.isHandheld ? 142 : 200)
        Fader(title: "Take it apart", value: $table.spread).frame(width: width)
        ForEach(item.actions.filter { table.moves[$0.id] != nil }) { action in
            Fader(title: action.name, value: Binding(get: { table.moves[action.id] ?? 0 }, set: { table.moves[action.id] = $0 })).frame(width: width)
        }
        if table.isLamp { Breaker(title: "Light", isOn: $table.isBurning).frame(width: px(110)) }
        TableSteps(table: table)
    }

    // MARK: Words

    private func words(_ parts: [Equipment.Part]) -> some View {
        let model = item.model(model)
        return VStack(alignment: .leading, spacing: px(20)) {
            VStack(alignment: .leading, spacing: px(6)) {
                HStack(alignment: .top, spacing: px(8)) {
                    VStack(alignment: .leading, spacing: px(6)) {
                        Text(item.department.name.said).font(.label(14)).foregroundStyle(Theme.paper(item.department))
                        Text(item.name.said).font(.title(32)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    }
                    Spacer(minLength: 0)
                    // The voice in the headphones that a museum lends out. A part in the hand comes first.
                    let part = parts.first { $0.id == table.picked }
                    ReadAloud(name: part.map { "\(item.id).\($0.id)" } ?? "\(item.id).\(self.model)", lines: part.map { [$0.name, $0.note] } ?? [item.name, item.does, model.name, model.call, item.care], voice: "guide")
                }
                Text(item.does.said).font(.script(16)).lineSpacing(3).foregroundStyle(.white.opacity(0.92)).fixedSize(horizontal: false, vertical: true)
            }
            build(parts.count)
            if item.id == "camera" { switchOn }
            VStack(alignment: .leading, spacing: px(10)) {
                if item.models.count > 1 { Choices(options: item.models.map { ($0.id, $0.name) }, selection: $model).padding(.horizontal, -px(2)) }
                Text(model.spec.said).font(.gear(16)).foregroundStyle(Theme.lamp).fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .top, spacing: px(10)) {
                    Image(systemName: "phone.fill").font(.symbol(13)).foregroundStyle(Theme.good).padding(.top, px(3))
                    Text(model.call.said).font(.script(15)).fixedSize(horizontal: false, vertical: true)
                }
                .padding(px(12)).frame(maxWidth: .infinity, alignment: .leading).background(.white.opacity(0.07), in: .rect(cornerRadius: px(7)))
                if !model.known.isEmpty {
                    VStack(alignment: .leading, spacing: px(1)) {
                        Text(say("Real ones")).font(.label(12)).foregroundStyle(Theme.dim)
                        Text(model.known).font(.label(14)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true).keepsItsSides()
                    }
                }
            }
            if !item.actions.isEmpty {
                VStack(alignment: .leading, spacing: px(9)) {
                    heading(say("What the hand does"))
                    ForEach(item.actions) { action in
                        VStack(alignment: .leading, spacing: px(1)) {
                            Text(action.name.said).font(.label(15))
                            Text(action.note.said).font(.label(14)).foregroundStyle(.white.opacity(0.72)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: px(4)) {
                heading(say("What it is made of"))
                ForEach(Array(parts.enumerated()), id: \.element.id) { i, part in row(i, part) }
            }
            advice("wrench.and.screwdriver.fill", say("Look after it"), item.care.said)
            advice("lightbulb.fill", say("If you do not have one"), item.instead.said)
            VStack(alignment: .leading, spacing: px(8)) {
                heading(say("In whose hands"))
                Flow(spacing: px(7)) {
                    ForEach(item.jobs, id: \.self) { id in
                        let role = Role.named(id)
                        Button { game.path.append(.role(id)); Haptics.click() } label: {
                            Text(role.title.said).font(.label(14)).foregroundStyle(Theme.ink).padding(.horizontal, px(12)).frame(height: px(34)).background(Theme.paper(role.department), in: .rect(cornerRadius: px(4))).frame(minHeight: px(44)).contentShape(.rect)
                        }
                        .buttonStyle(Press()).accessibilityIdentifier("hand.\(id)")
                    }
                }
            }
        }
    }

    private func heading(_ words: String) -> some View { Text(words).font(.title(18)).accessibilityAddTraits(.isHeader) }

    private func build(_ count: Int) -> some View {
        let record = Assembly.record(item.id)
        return Button { game.path.append(.assembly(item.id, model)); Haptics.click() } label: {
            HStack(spacing: px(12)) {
                Image(systemName: "puzzlepiece.extension.fill").font(.symbol(18))
                VStack(alignment: .leading, spacing: 0) {
                    Text(say("Put it together")).font(.label(18))
                    Text(say("\(count) parts, in the right order")).font(.label(12.5)).opacity(0.65)
                }
                Spacer(minLength: px(6))
                if game.progress.attempts(record) > 0 { PaperStars(count: game.progress.stars(record)) } else { Image(systemName: "arrow.forward").font(.symbol(14, .semibold)) }
            }
            .foregroundStyle(Theme.black).padding(.horizontal, px(15)).frame(minHeight: px(54)).background(.white, in: .rect(cornerRadius: px(7))).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityIdentifier("build")
    }

    /// The other half of every camera.
    private var switchOn: some View {
        let record = MenuTask.record(model)
        return Button { game.path.append(.menu(model)); Haptics.click() } label: {
            HStack(spacing: px(12)) {
                Image(systemName: "slider.horizontal.3").font(.symbol(18))
                VStack(alignment: .leading, spacing: 0) {
                    Text(say("Into its menu")).font(.label(18))
                    Text(say("Five calls from the set")).font(.label(12.5)).opacity(0.65)
                }
                Spacer(minLength: px(6))
                if game.progress.attempts(record) > 0 { Stars(count: game.progress.stars(record), size: 14) } else { Image(systemName: "arrow.forward").font(.symbol(14, .semibold)) }
            }
            .padding(.horizontal, px(15)).frame(minHeight: px(54)).background(Theme.key, in: .rect(cornerRadius: px(7))).overlay(RoundedRectangle(cornerRadius: px(7)).stroke(Theme.line)).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityIdentifier("menu")
    }

    private func row(_ i: Int, _ part: Equipment.Part) -> some View {
        let isPicked = table.picked == part.id
        return Button { withAnimation(.easeOut(duration: 0.2)) { table.picked = isPicked ? nil : part.id }; Haptics.click() } label: {
            HStack(alignment: .firstTextBaseline, spacing: px(11)) {
                Text(numeral(i + 1)).font(.gear(15)).foregroundStyle(isPicked ? Theme.lamp : Theme.dim).frame(width: px(20), alignment: .leading)
                VStack(alignment: .leading, spacing: px(3)) {
                    Text(part.name.said).font(.label(16)).foregroundStyle(isPicked ? Theme.lamp : .white)
                    if isPicked { Text(part.note.said).font(.label(14)).foregroundStyle(.white.opacity(0.82)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, px(9)).frame(minHeight: px(44)).contentShape(.rect)
        }
        .buttonStyle(Press()).overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.09)).frame(height: 1) }
        .accessibilityElement(children: .ignore).accessibilityLabel(part.name.said).accessibilityValue(part.note.said).accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("part.\(part.id)")
    }

    private func advice(_ symbol: String, _ title: String, _ words: String) -> some View {
        HStack(alignment: .top, spacing: px(12)) {
            Image(systemName: symbol).font(.symbol(16)).foregroundStyle(Theme.lamp).frame(width: px(24)).padding(.top, px(2))
            VStack(alignment: .leading, spacing: px(3)) {
                Text(title).font(.label(15)).foregroundStyle(Theme.dim)
                Text(words).font(.label(15.5)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Shows itself to the photographer.
    private func demonstrate(_ guide: (String) async -> Void) async {
        try? await Task.sleep(for: .seconds(1.5))
        await guide("whole")
        table.spread = 1
        try? await Task.sleep(for: .seconds(1.6))
        await guide("apart")
        table.spread = 0
        table.picked = table.parts.last
        if table.isLamp { table.isBurning = true }
        for action in table.moves.keys { table.moves[action] = (table.moves[action] ?? 0) > 0.5 ? 0 : 1 }
        try? await Task.sleep(for: .seconds(2))
        await guide("over")
    }
}
