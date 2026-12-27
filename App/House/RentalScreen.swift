import StageEngine
import StudioCore
import SwiftUI
import Wording

/// Six quick questions with things instead of words: load the truck, find what is missing, call it by its name.
struct RentalScreen: View {
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room
    @Environment(\.wings) private var wings
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var isReadAloud
    var quiz: RentalGame

    @State private var table = Turntable()
    @State private var rounds: [RentalGame.Round] = []
    @State private var place = 0
    @State private var answers: [(isRight: Bool, left: Double)] = []
    @State private var choice: Int?
    @State private var left = 1.0
    @State private var full = 1.0
    @State private var score: Int?

    private var round: RentalGame.Round? { rounds.indices.contains(place) ? rounds[place] : nil }
    private var isAnswered: Bool { answers.count > place }
    /// How many in a row, up to now.
    private var streak: Int { answers.reversed().prefix { $0.isRight }.count }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Theme.black.ignoresSafeArea()
            if let score {
                verdict(score)
            } else if let round {
                if quiz == .truck { truck(round) } else { bench(round) }
            }
            BackButton(symbol: "xmark").inCorner()
        }
        .animation(.easeOut(duration: 0.25), value: place)
        .animation(.easeOut(duration: 0.25), value: isAnswered)
        .onAppear(perform: start)
        .task(id: [place, isAnswered ? 1 : 0, score == nil ? 0 : 1, rounds.count]) { await runClock() }
        .task { if let guide = game.guide { await demonstrate(guide) } }
    }

    // MARK: The truck

    private func truck(_ round: RentalGame.Round) -> some View {
        let thing = Equipment.named(round.item), model = thing?.model(round.model), caller = Role.named(thing?.jobs.first ?? "gaffer"), isWide = room.width > room.height * 1.15
        let layout = isWide ? AnyLayout(HStackLayout(spacing: px(26))) : AnyLayout(VStackLayout(alignment: .leading, spacing: px(18)))
        return ScrollView {
            layout {
                VStack(alignment: .leading, spacing: px(14)) {
                    header
                    HStack(spacing: px(10)) {
                        Image(systemName: "phone.connection.fill").font(.symbol(18)).foregroundStyle(Theme.good)
                        Text(caller.title.said).font(.label(16)).foregroundStyle(Theme.paper(caller.department))
                    }
                    Text(model?.call.said ?? "").font(.script(19)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    if isAnswered, let model, let thing { answer(model.name.said, [model.spec.said, thing.does.said].joined(separator: "\n")) }
                }
                .padding(.leading, isWide && wings == 0 ? px(40) : 0).frame(maxWidth: isWide ? px(440) : .infinity, alignment: .leading)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: px(12)), GridItem(.flexible(), spacing: px(12))], spacing: px(12)) {
                    ForEach(Array(round.options.enumerated()), id: \.offset) { i, option in card(i, option, round) }
                }
                .remoteRegion()
            }
            .frame(maxWidth: px(1080)).padding(.horizontal, px(26)).padding(.top, px(isWide ? 34 : 70)).padding(.bottom, px(30)).frame(maxWidth: .infinity, minHeight: isWide ? room.height : 0)
        }
        .id(place).transition(.opacity)
    }

    private func card(_ i: Int, _ option: RentalGame.Option, _ round: RentalGame.Round) -> some View {
        let name = Equipment.named(option.item)?.model(option.model).name.said ?? ""
        return Button { choose(i) } label: {
            VStack(spacing: 0) {
                GearPhoto(item: option.item, model: option.model)
                Text(name).font(.label(14.5)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75).padding(.horizontal, px(8)).frame(maxWidth: .infinity, minHeight: px(34)).background(Theme.slate)
            }
            .clipShape(.rect(cornerRadius: px(8))).overlay(RoundedRectangle(cornerRadius: px(8)).stroke(edge(i, round), lineWidth: px(isAnswered && (i == round.answer || i == choice) ? 3 : 1)))
            .overlay(alignment: .topTrailing) { mark(i, round).padding(px(8)) }.opacity(isAnswered && i != round.answer && i != choice ? 0.35 : 1).contentShape(.rect)
        }
        .buttonStyle(Press()).allowsHitTesting(!isAnswered).accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityAddTraits(.isButton).accessibilityIdentifier("option.\(i)")
    }

    // MARK: On the table

    private func bench(_ round: RentalGame.Round) -> some View {
        let thing = Equipment.named(round.item), known = thing?.parts(of: round.model, present: Set(EquipmentModel.find(round.item, round.model)?.parts.map(\.id) ?? [])) ?? []
        return TableScreen(table: table, parts: isAnswered ? known.map { PartName(id: $0.id, name: $0.name.said) } : []) {
            VStack(alignment: .leading, spacing: px(16)) {
                header
                Text(thing?.name.said ?? "").font(.title(26)).fixedSize(horizontal: false, vertical: true)
                VStack(spacing: px(room.isShallow ? 7 : 9)) {
                    ForEach(Array(round.options.enumerated()), id: \.offset) { i, option in
                        Button { choose(i) } label: {
                            HStack {
                                Text(known.first { $0.id == option.part }?.name.said ?? "").font(.label(17)).multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                mark(i, round)
                            }
                            .foregroundStyle(.white).padding(.horizontal, px(15)).frame(maxWidth: .infinity, minHeight: px(room.isShallow ? 46 : 50)).background(Theme.key, in: .rect(cornerRadius: px(7)))
                            .overlay(RoundedRectangle(cornerRadius: px(7)).stroke(edge(i, round), lineWidth: px(isAnswered && (i == round.answer || i == choice) ? 2.5 : 1))).opacity(isAnswered && i != round.answer && i != choice ? 0.4 : 1).contentShape(.rect)
                        }
                        .buttonStyle(Press()).allowsHitTesting(!isAnswered).accessibilityIdentifier("option.\(i)")
                    }
                }
                if isAnswered, let part = known.first(where: { $0.id == round.part }) { answer(part.name.said, part.note.said) }
            }
        } desk: {
            TableSteps(table: table)
        }
    }

    // MARK: Both

    private var header: some View {
        VStack(alignment: .leading, spacing: px(8)) {
            HStack(spacing: px(12)) {
                Text(quiz.title.said).font(.title(22)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if !isReadAloud, !isAnswered { ClockFace(left: left, full: full) }
            }
            HStack(spacing: px(6)) {
                ForEach(rounds.indices, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1.5).fill(answers.indices.contains(i) ? (answers[i].isRight ? Theme.good : Theme.record) : .white.opacity(i == place ? 0.75 : 0.18)).frame(width: px(24), height: px(5))
                }
                if streak > 1 { Text(say("\(streak) in a row")).font(.label(13)).foregroundStyle(Theme.lamp).padding(.leading, px(4)) }
            }
            .accessibilityElement().accessibilityLabel(say("Question \(place + 1) of \(rounds.count)"))
        }
    }

    private func answer(_ title: String, _ words: String) -> some View {
        VStack(alignment: .leading, spacing: px(10)) {
            Text(title).font(.label(17)).foregroundStyle(Theme.good)
            Text(words).font(.label(15.5)).foregroundStyle(.white.opacity(0.9)).fixedSize(horizontal: false, vertical: true)
            ActionButton(title: place + 1 < rounds.count ? say("Next one") : say("How did I do?"), symbol: "arrow.forward", action: goOn).accessibilityIdentifier("goOn")
        }
        .transition(.opacity)
    }

    private func edge(_ i: Int, _ round: RentalGame.Round) -> Color { !isAnswered ? Theme.line : i == round.answer ? Theme.good : i == choice ? Theme.record : Theme.line }

    @ViewBuilder private func mark(_ i: Int, _ round: RentalGame.Round) -> some View {
        if isAnswered, i == round.answer { Image(systemName: "checkmark.circle.fill").font(.symbol(19)).foregroundStyle(Theme.good) } else if isAnswered, i == choice { Image(systemName: "xmark.circle.fill").font(.symbol(19)).foregroundStyle(Theme.record) }
    }

    private func verdict(_ score: Int) -> some View {
        let right = answers.count { $0.isRight }, isBeside = room.isShallow && !room.isTall
        // What went wrong is worth a second look, and it is only one step away.
        let missed = zip(rounds, answers).filter { !$1.isRight }.map(\.0), layout = isBeside ? AnyLayout(HStackLayout(alignment: .center, spacing: px(34))) : AnyLayout(VStackLayout(alignment: .leading, spacing: px(18)))
        return ScrollView {
            layout {
                VStack(alignment: .leading, spacing: px(18)) {
                    Text(score >= Scoring.pass ? (right == rounds.count ? say("Nobody had to call twice.") : say("Good. They can work with that.")) : say("The truck comes back half full.")).font(.title(30)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityIdentifier("verdict")
                    HStack(spacing: px(18)) {
                        Text(numeral(score)).font(.gear(64)).foregroundStyle(score >= Scoring.pass ? .white : Theme.record).accessibilityLabel(say("Score \(score) of 100"))
                        VStack(alignment: .leading, spacing: px(4)) { Stars(count: Scoring.stars(score), size: 22); Text(say("\(right) of \(rounds.count) right")).font(.label(15)).foregroundStyle(Theme.dim) }
                    }
                    if isBeside { farewell }
                }
                if !missed.isEmpty {
                    VStack(alignment: .leading, spacing: px(10)) {
                        Text(say("Look at these again")).font(.label(15)).foregroundStyle(Theme.dim)
                        RowScroll { HStack(alignment: .top, spacing: px(12)) { ForEach(missed, id: \.item) { round in if let thing = Equipment.named(round.item) { ThingCard(item: thing).frame(width: px(150)) } } } }
                    }
                }
                if !isBeside { farewell }
            }
            .frame(maxWidth: px(isBeside ? 860 : 620), alignment: .leading).padding(px(28)).padding(.top, px(isBeside ? 0 : 40)).frame(maxWidth: .infinity, minHeight: room.height)
        }
    }

    private var farewell: some View {
        Flow(spacing: px(10)) {
            ActionButton(title: "Another round", symbol: "arrow.counterclockwise", action: start).accessibilityIdentifier("again")
            QuietButton(title: "Back to the shelves") { game.path.removeLast() }.accessibilityIdentifier("leave")
        }
    }

    // MARK: The round

    private func start() {
        rounds = quiz.rounds(seed: game.progress.attempts(quiz.id) + 1) { item, model in EquipmentModel.find(item, model)?.parts.map(\.id) ?? [] }
        place = 0
        answers = []
        choice = nil
        score = nil
        lay()
    }

    private func lay() {
        guard let round else { return }
        game.sound.play(quiz == .truck ? .telephone : .page(place), gain: 0.4)
        guard quiz != .truck else { return }
        if table.item.isEmpty { table.open(round.item, round.model, on: stage) } else { table.put(round.item, round.model) }
        guard let part = round.part else { return }
        if quiz == .missing { table.missing = [part] } else { table.picked = part }
    }

    private func choose(_ i: Int?) {
        guard let round, !isAnswered else { return }
        choice = i
        let isRight = i == round.answer
        answers.append((isRight, full > 0 ? left / full : 1))
        Haptics.verdict(isRight)
        game.sound.play(isRight ? .stamp : .page2, gain: 0.5)
        if quiz == .missing, let part = round.part {
            // It comes back from where it belongs.
            table.places = [part: 1]
            table.missing = []
            table.picked = part
            Task { try? await Task.sleep(for: .milliseconds(180)); table.places = [part: 0] }
        }
    }

    private func goOn() {
        guard isAnswered else { return }
        if place + 1 < rounds.count {
            place += 1
            choice = nil
            lay()
        } else {
            let points = RentalGame.score(answers, of: rounds.count)
            game.record(quiz.id, score: points)
            score = points
            table.leave(stage)
            Haptics.verdict(points >= Scoring.pass)
        }
    }

    private func runClock() async {
        guard round != nil, score == nil, !isAnswered else { return }
        full = quiz.seconds(wins: game.progress.stars(quiz.id) * 2) * (Device.canPoint ? 1 : 1.5)
        left = full
        guard !isReadAloud else { return }
        var last = Date(), second = 6
        while left > 0, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
            let time = Date()
            if scenePhase == .active, game.guide == nil { left = max(0, left - time.timeIntervalSince(last)) }
            if left > 0, Int(left) < min(second, 5) { second = Int(left); game.sound.play(.tick, gain: 0.5) }
            last = time
        }
        if !Task.isCancelled { choose(nil) }
    }

    private func demonstrate(_ guide: (String) async -> Void) async {
        for i in 0 ..< 2 {
            try? await Task.sleep(for: .seconds(1.6))
            await guide("question\(i)")
            choose(i == 0 ? round?.answer : 0)
            try? await Task.sleep(for: .seconds(1.4))
            await guide("answer\(i)")
            goOn()
        }
        while score == nil, !Task.isCancelled { choose(round?.answer); try? await Task.sleep(for: .milliseconds(100)); goOn() }
        await guide("verdict")
    }
}
