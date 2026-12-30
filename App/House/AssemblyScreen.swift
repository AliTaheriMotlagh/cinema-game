import StageEngine
import StudioCore
import SwiftUI
import Wording

/// Everything lies apart on the table. Put together in an order that works in the hands, and not only on paper.
struct AssemblyScreen: View {
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(\.scenePhase) private var scenePhase
    var item: Equipment
    var model: String
    @State private var table = Turntable()
    @State private var work: Assembly
    @State private var tray: [String] = []
    @State private var spent = 0.0
    /// What the last part said, or why it did not go on.
    @State private var word: (text: String, isGood: Bool)?
    @State private var wrong: String?
    @State private var refusals = 0
    @State private var score: Int?

    init(item: Equipment, model: String) {
        self.item = item
        self.model = model
        _work = State(initialValue: Self.work(item, model))
    }

    private static func work(_ item: Equipment, _ model: String) -> Assembly { Assembly(item, model: model, present: Set(EquipmentModel.find(item.id, model)?.parts.map(\.id) ?? [])) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            TableScreen(table: table, parts: work.parts.map { PartName(id: $0.id, name: $0.name.said) }, showsNames: score == nil, pick: { if let id = $0 { add(id) } }) {
                if let score { verdict(score) } else { bench }
            } desk: {
                TableSteps(table: table)
            }
            BackButton().inCorner(isOverWords: true)
        }
        .onAppear(perform: lay)
        .task(id: score == nil) { await runClock() }
        .task { if let guide = game.guide { await demonstrate(guide) } }
    }

    private var bench: some View {
        VStack(alignment: .leading, spacing: px(16)) {
            VStack(alignment: .leading, spacing: px(5)) {
                Text(item.name.said).font(.label(14)).foregroundStyle(Theme.paper(item.department))
                Text(say("Put it together")).font(.title(28)).accessibilityAddTraits(.isHeader)
                Text(say("What do you take first, and what next? Touch the parts in the order in which they go on.")).font(.script(15)).foregroundStyle(.white.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: px(12)) {
                ProgressRing(done: work.done.count, of: work.parts.count)
                if let word {
                    Text(word.text).font(.label(15)).foregroundStyle(word.isGood ? .white : Theme.lamp).fixedSize(horizontal: false, vertical: true).id(word.text).transition(.opacity)
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: px(62)).modifier(Refusal(count: refusals))
            Flow(spacing: px(8)) {
                ForEach(tray, id: \.self) { id in
                    if let part = work.parts.first(where: { $0.id == id }), !work.done.contains(id) {
                        Button { add(id) } label: {
                            Text(part.name.said).font(.label(15.5)).foregroundStyle(wrong == id ? Theme.black : .white).padding(.horizontal, px(13)).frame(minHeight: px(44))
                                .background(wrong == id ? AnyShapeStyle(Theme.lamp) : AnyShapeStyle(Theme.key), in: .rect(cornerRadius: px(6))).overlay(RoundedRectangle(cornerRadius: px(6)).stroke(Theme.line)).contentShape(.rect)
                        }
                        .buttonStyle(Press()).transition(.scale(scale: 0.6).combined(with: .opacity)).accessibilityIdentifier("loose.\(id)")
                    }
                }
            }
            QuietButton(title: "A hint", symbol: "lightbulb") { if let next = work.help() { wrong = next; table.picked = next; Haptics.click() } }.accessibilityIdentifier("hint").comesLast()
        }
    }

    private func verdict(_ score: Int) -> some View {
        VStack(alignment: .leading, spacing: px(16)) {
            Text(item.name.said).font(.label(14)).foregroundStyle(Theme.paper(item.department))
            Text(score >= Scoring.pass ? say("It stands. Nothing rattles.") : say("It stands, but the crew was watching.")).font(.title(28)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityIdentifier("built")
            HStack(spacing: px(16)) {
                Text(numeral(score)).font(.gear(54)).foregroundStyle(score >= Scoring.pass ? .white : Theme.record).accessibilityLabel(say("Score \(score) of 100"))
                Stars(count: Scoring.stars(score), size: 22)
            }
            Notes(notes: work.notes(seconds: spent))
            Text(item.care.said).font(.script(15)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            ActionButton(title: say("Next: \(next.name)"), symbol: "play.fill") { game.path[game.path.count - 1] = .assembly(next.id, next.models[0].id) }.accessibilityIdentifier("nextThing")
            HStack(spacing: px(10)) {
                QuietButton(title: "Go again", symbol: "arrow.counterclockwise", action: again).accessibilityIdentifier("again")
                QuietButton(title: "Put it back") { game.path.removeLast() }.accessibilityIdentifier("leave")
            }
        }
    }

    /// The next thing on the same shelf that this player cannot put together yet.
    private var next: Equipment {
        let all = Equipment.all, here = all.firstIndex(of: item) ?? 0, rest = all[(here + 1)...] + all[..<here]
        return rest.first { !game.progress.isPassed(Assembly.record($0.id)) } ?? rest.first ?? item
    }

    // MARK: Work

    private func lay() {
        table.open(item.id, model, on: stage)
        table.turnsByItself = false
        table.spread = 1
        table.places = Dictionary(uniqueKeysWithValues: work.parts.map { ($0.id, 1) })
        // Never in the order of the book.
        var dice = Dice(seed: UInt64(game.progress.attempts(Assembly.record(item.id)) + item.id.count * 7))
        tray = work.parts.map(\.id).shuffled(using: &dice)
    }

    private func add(_ id: String) {
        guard score == nil, let part = work.loose.first(where: { $0.id == id }) else { return }
        switch work.add(id) {
        case .fits:
            wrong = nil
            table.picked = nil
            table.places[id] = 0
            word = (part.note.said, true)
            game.sound.play(.tick, gain: 0.8)
            Haptics.thump()
        case let .needs(first):
            wrong = id
            refusals += 1
            word = (say("Not yet. First comes this: \(first.name)"), false)
            Haptics.failure()
        }
        if work.isDone { finish() }
    }

    private func finish() {
        let points = work.score(seconds: spent)
        game.record(Assembly.record(item.id), score: points)
        Task {
            // The last part has to arrive first.
            try? await Task.sleep(for: .milliseconds(650))
            table.places = [:]
            table.spread = 0
            table.turnsByItself = true
            withAnimation(.easeOut(duration: 0.3)) { score = points }
            game.sound.play(.stamp, gain: 0.6)
            Haptics.verdict(points >= Scoring.pass)
        }
    }

    private func again() {
        work = Self.work(item, model)
        spent = 0
        word = nil
        wrong = nil
        score = nil
        lay()
    }

    private func runClock() async {
        guard score == nil else { return }
        var last = Date()
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(200))
            let time = Date()
            if scenePhase == .active, !work.isDone { spent += time.timeIntervalSince(last) }
            last = time
        }
    }

    private func demonstrate(_ guide: (String) async -> Void) async {
        try? await Task.sleep(for: .seconds(2))
        await guide("loose")
        if let late = work.parts.last { add(late.id) }
        while let next = work.ready.first, work.done.count * 2 < work.parts.count { add(next.id); try? await Task.sleep(for: .milliseconds(200)) }
        try? await Task.sleep(for: .seconds(1))
        await guide("half")
        while let next = work.ready.first { add(next.id); try? await Task.sleep(for: .milliseconds(120)) }
        try? await Task.sleep(for: .seconds(2.5))
        await guide("built")
    }
}

/// How many of how many, as a ring that closes.
struct ProgressRing: View {
    var done: Int
    var of: Int

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.18), lineWidth: px(4))
            Circle().trim(from: 0, to: CGFloat(done) / CGFloat(max(of, 1))).stroke(Theme.good, style: StrokeStyle(lineWidth: px(4), lineCap: .round)).rotationEffect(.degrees(-90))
            Text(numerals("\(done)/\(of)")).font(.gear(17))
        }
        .frame(width: px(52), height: px(52)).animation(.easeOut(duration: 0.3), value: done).accessibilityElement().accessibilityLabel(say("\(done) of \(of) parts in place"))
    }
}
