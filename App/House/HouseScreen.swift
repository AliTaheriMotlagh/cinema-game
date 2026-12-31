import StageModel
import StudioCore
import SwiftUI
import Wording

/// The rental house: everything a crew works with, on shelves. One thing stands on the turntable, a different one every day.
struct HouseScreen: View {
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var table = Turntable()

    /// What is on the table today, the same for everybody.
    private var today: Equipment {
        let day = Calendar(identifier: .gregorian).dateComponents([.day], from: Date(timeIntervalSinceReferenceDate: 0), to: .now).day ?? 0
        return Equipment.all[(day * 17 + 5) % Equipment.all.count]
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            StageView().ignoresSafeArea().accessibilityHidden(true)
            LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.1), .black.opacity(0.88)], startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false)
            Returning { if case let .item(id) = $0, id != today.id { Equipment.named(id).map { "shelf.\($0.department.id)" } } else { nil } } list: { ScrollView {
                VStack(alignment: .leading, spacing: px(26)) {
                    front
                    games
                    ForEach(Equipment.departments) { shelf($0).id("shelf.\($0.id)") }
                }
                .padding(.bottom, px(60))
            }
            .scrollClipDisabled()
            }
            BackButton().inCorner()
        }
        .background(Theme.black)
        .onAppear {
            game.sound.ambience(set: nil)
            table.turnsByItself = !reduceMotion
            let thing = today
            table.open(thing.id, thing.models[0].id, on: stage)
            place()
        }
        .onChange(of: room) { place() }
        .onDisappear { table.leave(stage) }
    }

    /// The thing stands beside the words where there is room, and above them where there is none.
    private func place() {
        let isWide = room.width > room.height * 1.15, mirrored = game.language.isRightToLeft, side = room.width * 0.42
        stage.insets = isWide ? EdgeInsets(top: px(10), leading: mirrored ? 0 : side, bottom: room.height * 0.2, trailing: mirrored ? side : 0) : EdgeInsets(top: px(20), leading: 0, bottom: room.height * 0.5, trailing: 0)
    }

    private var front: some View {
        let thing = today, isWide = room.width > room.height * 1.15
        return VStack(alignment: .leading, spacing: px(8)) {
            Spacer(minLength: 0)
            Text(say("The rental house")).font(.title(40)).accessibilityAddTraits(.isHeader)
            Text(say("Everything a crew works with. Turn it, take it apart, put it back together.")).font(.label(17)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            Text(say("\(game.progress.known) of \(Equipment.all.count) things you can put together")).font(.label(14)).foregroundStyle(Theme.dim)
            Button { game.path.append(.item(thing.id)); Haptics.click() } label: {
                HStack(spacing: px(12)) {
                    Image(systemName: "circle.dotted.circle").font(.symbol(19)).foregroundStyle(Theme.lamp)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(say("On the table today")).font(.label(12)).opacity(0.72)
                        Text(thing.name.said).font(.label(18)).fixedSize()
                    }
                    Image(systemName: "arrow.forward").font(.symbol(14, .semibold)).opacity(0.7)
                }
                .padding(.horizontal, px(15)).frame(minHeight: px(54)).background(Theme.key, in: .rect(cornerRadius: px(7))).overlay(RoundedRectangle(cornerRadius: px(7)).stroke(Theme.line)).contentShape(.rect)
            }
            .buttonStyle(Press()).accessibilityIdentifier("today").comesFirst(game.marks[game.path] == nil).padding(.top, px(4))
        }
        .shadow(color: .black.opacity(0.8), radius: 6).frame(maxWidth: px(isWide ? 380 : 520), minHeight: room.height * (isWide ? 0.72 : 0.62), alignment: .leading).padding(.horizontal, px(26))
    }

    private var games: some View {
        ScrollView(.horizontal) {
            HStack(spacing: px(12)) {
                ForEach(RentalGame.allCases) { quiz in card(quiz.symbol, quiz.title.said, quiz.line.said, record: quiz.id) { game.path.append(.rental(quiz)) }.accessibilityIdentifier("rental.\(quiz.rawValue)") }
                // Whichever menu has been learned least comes next.
                let menu = CameraMenu.all.min { game.progress.stars(MenuTask.record($0.id)) < game.progress.stars(MenuTask.record($1.id)) } ?? CameraMenu.all[0]
                card("slider.horizontal.3", say("The camera menus"), say("Four cameras, four menus, and a crew that needs something from you now."), record: MenuTask.record(menu.id)) { game.path += [.item("camera"), .menu(menu.id)] }.accessibilityIdentifier("menus")
            }
            .padding(.horizontal, px(26))
        }
        .scrollIndicators(.never).scrollClipDisabled(!Device.canPoint).remoteRegion()
    }

    private func card(_ symbol: String, _ title: String, _ line: String, record: String, action: @escaping () -> Void) -> some View {
        Button { action(); Haptics.click() } label: {
            VStack(alignment: .leading, spacing: px(6)) {
                HStack {
                    Image(systemName: symbol).font(.symbol(20, .semibold)).foregroundStyle(Theme.lamp)
                    Spacer()
                    if game.progress.attempts(record) > 0 { Stars(count: game.progress.stars(record), size: 13) }
                }
                Text(title).font(.title(19)).multilineTextAlignment(.leading)
                Text(line).font(.label(14)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(px(16)).frame(width: px(268), alignment: .leading).frame(minHeight: px(150)).background(Theme.slate.opacity(0.94), in: .rect(cornerRadius: px(8)))
            .overlay(RoundedRectangle(cornerRadius: px(8)).stroke(Theme.line)).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityElement(children: .combine)
    }

    private func shelf(_ department: Department) -> some View {
        let things = Equipment.all.filter { $0.department == department }, wide = px(room.isNarrow ? 158 : 190)
        return VStack(alignment: .leading, spacing: px(10)) {
            Text(department.name.said).font(.title(21)).foregroundStyle(Theme.paper(department)).padding(.horizontal, px(26)).accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: px(12)) {
                    ForEach(things) { thing in
                        ThingCard(item: thing).frame(width: wide)
                    }
                }
                .padding(.horizontal, px(26))
            }
            .scrollIndicators(.never).scrollClipDisabled(!Device.canPoint).remoteRegion()
        }
    }
}

/// One thing on a shelf.
struct ThingCard: View {
    @Environment(Game.self) private var game
    var item: Equipment

    var body: some View {
        let isBuilt = game.progress.isPassed(Assembly.record(item.id))
        Button { game.path.append(.item(item.id)); Haptics.click() } label: {
            VStack(alignment: .leading, spacing: px(6)) {
                GearPhoto(item: item.id, model: item.models[0].id).clipShape(.rect(cornerRadius: px(7)))
                    .overlay(RoundedRectangle(cornerRadius: px(7)).stroke(isBuilt ? Theme.lamp.opacity(0.7) : Theme.line))
                    .overlay(alignment: .topTrailing) { if isBuilt { Image(systemName: "checkmark.seal.fill").font(.symbol(16)).foregroundStyle(Theme.lamp).padding(px(7)) } }
                Text(item.name.said).font(.label(16)).foregroundStyle(.white).lineLimit(2).multilineTextAlignment(.leading)
                Text(item.models.count > 1 ? say("\(item.models.count) models") : item.models[0].name.said).font(.label(12.5)).foregroundStyle(Theme.dim).lineLimit(1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityElement(children: .ignore).accessibilityLabel(isBuilt ? say("\(item.name). You can put it together") : item.name.said).accessibilityAddTraits(.isButton).accessibilityIdentifier("item.\(item.id)")
    }
}

extension RentalGame {
    var symbol: String {
        switch self {
        case .truck: "box.truck.fill"
        case .missing: "puzzlepiece.extension.fill"
        case .name: "quote.bubble.fill"
        }
    }
}
