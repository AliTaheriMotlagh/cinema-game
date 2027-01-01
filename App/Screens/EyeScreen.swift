import StageModel
import StudioCore
import SwiftUI
import Wording

/// Practice for the eye: a moment of a real film, and beside it the same moment with one thing changed. Five of them make a round, and there is always another
/// one. Whoever has said what it is, right or wrong, reads what it does to people.
struct EyeScreen: View {
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room

    /// A question with its two pictures.
    private struct Ready {
        var question: EyeTraining.Question
        var film: CGImage
        var other: CGImage
        var shifts: [Beside.Shift]
    }

    @State private var training: EyeTraining?
    @State private var place = 0
    @State private var ready: [Int: Ready] = [:]
    @State private var picked: Variation?
    @State private var right = 0
    @State private var isOver = false
    @State private var single: Bool?

    private var now: Ready? { ready[place] }
    private var isWide: Bool { !room.isTall && room.width > px(620) }

    var body: some View {
        ZStack {
            Theme.black.ignoresSafeArea()
            VStack(spacing: px(8)) {
                head
                if isOver { verdict } else if let now { page(now) } else {
                    VStack(spacing: px(12)) { ProgressView().tint(.white); Text(say("The crew is at it")).font(.label(15)).foregroundStyle(Theme.dim) }.frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, px(14)).padding(.vertical, px(8)).reads()
        }
        .animation(.easeOut(duration: 0.25), value: picked).animation(.easeOut(duration: 0.25), value: place).animation(.easeOut(duration: 0.25), value: isOver)
        .task(id: training) { await develop() }
        .onAppear { if training == nil { begin() } }
        .onDisappear { game.clear { _ in } }
        .task { if let guide = game.guide { await demonstrate(guide) } }
    }

    private var head: some View {
        HStack(alignment: .center, spacing: px(12)) {
            BackButton(symbol: "xmark")
            VStack(alignment: .leading, spacing: px(1)) {
                Text(say("What has been changed?")).font(.label(17)).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                if let film = now.flatMap({ Story.of($0.question.scene).source?.film }), !isOver { Text(verbatim: "\(film.title.said) · \(film.credit)").font(.label(12.5)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7) }
            }
            Spacer(minLength: 0)
            HStack(spacing: px(6)) { ForEach(0 ..< EyeTraining.length, id: \.self) { i in Capsule().fill(i < place || isOver ? Theme.lamp : .white.opacity(i == place ? 0.75 : 0.22)).frame(width: px(i == place ? 22 : 12), height: px(5)) } }
                .accessibilityElement().accessibilityLabel(say("Question \(min(place + 1, EyeTraining.length)) of \(EyeTraining.length)"))
        }
        .remoteRegion()
    }

    // MARK: One of them

    private func page(_ now: Ready) -> some View {
        let layout = isWide ? AnyLayout(HStackLayout(alignment: .center, spacing: px(20))) : AnyLayout(VStackLayout(spacing: px(12)))
        return layout {
            TwoPictures(film: now.film, other: now.other, name: say("Changed"), size: CGSize(width: isWide ? (room.width - px(48)) * 0.6 : room.width - px(28), height: isWide ? room.height - px(90) : room.height * 0.44), single: $single)
                .frame(maxWidth: .infinity)
            // The way on is always there, however long the reason is.
            VStack(alignment: .leading, spacing: px(8)) {
                PanelScroll { answers(now) }
                if picked != nil {
                    ActionButton(title: place + 1 < EyeTraining.length ? say("The next pictures") : say("How did I do?"), symbol: "arrow.forward", action: goOn).accessibilityIdentifier("goOn").comesFirst()
                }
            }
            .frame(maxWidth: isWide ? room.width * 0.38 : px(640)).id(place)
        }
        .frame(maxHeight: .infinity)
    }

    private func answers(_ now: Ready) -> some View {
        VStack(alignment: .leading, spacing: px(8)) {
            if picked == nil { Text(say("Tap the pictures to see them large.")).font(.label(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true) }
            // On a phone the wrong answers make room for the reason.
            ForEach(Array(now.question.ways.enumerated()).filter { picked == nil || !room.isShallow || [picked, now.question.answer].contains($0.element) }, id: \.element.id) { i, way in
                Button { answer(way) } label: {
                    HStack(spacing: px(10)) {
                        Image(systemName: way.station.symbol).font(.symbol(15, .medium)).frame(width: px(24)).foregroundStyle(Theme.lamp)
                        Text(Self.name(way)).font(.label(16)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if picked != nil, way == now.question.answer { Image(systemName: "checkmark").font(.symbol(14, .bold)) } else if picked == way { Image(systemName: "xmark").font(.symbol(14, .bold)) }
                    }
                    .foregroundStyle(.white).padding(.horizontal, px(13)).padding(.vertical, px(5)).frame(maxWidth: .infinity, minHeight: px(46))
                    .background(ground(way, now.question), in: .rect(cornerRadius: px(7))).overlay(RoundedRectangle(cornerRadius: px(7)).stroke(Theme.line)).contentShape(.rect)
                }
                .buttonStyle(Press()).disabled(picked != nil).accessibilityIdentifier("option.\(i)")
            }
            if picked != nil {
                VStack(alignment: .leading, spacing: px(9)) {
                    Text(now.question.answer.why.said).font(.label(15.5)).lineSpacing(px(2)).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("reason")
                    ForEach(now.shifts) { ShiftLine(shift: $0) }
                }
                .padding(.top, px(4)).readByRemote()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// What it is about, and what has been done to it.
    private static func name(_ way: Variation) -> String { "\(way.station.short.said): \(way.name.said)" }

    private func ground(_ way: Variation, _ question: EyeTraining.Question) -> Color {
        guard let picked else { return Theme.key }
        return way == question.answer ? Theme.good.opacity(0.5) : way == picked ? Theme.record.opacity(0.6) : Theme.key
    }

    // MARK: The end

    private var verdict: some View {
        VStack(alignment: .leading, spacing: px(14)) {
            Text(say("You saw \(right) of \(EyeTraining.length) differences.")).font(.title(28)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityIdentifier("verdict")
            Stars(count: Scoring.stars(EyeTraining.score(right: right)), size: 22)
            Text(say("The next round asks about other scenes. There is always another one.")).font(.label(16)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            Flow(spacing: px(10)) {
                ActionButton(title: "Another round", symbol: "arrow.counterclockwise", action: begin).accessibilityIdentifier("again").comesFirst()
                if let scene = training?.scenes.last, CallSheet.hasBothHands { QuietButton(title: FloorTask.inside.title, symbol: FloorTask.inside.symbol) { game.path.append(.inside(scene)) }.accessibilityIdentifier("inside") }
            }
        }
        .frame(maxWidth: px(640), maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Hands

    private func begin() {
        (place, ready, picked, right, isOver, single) = (0, [:], nil, 0, false, nil)
        training = EyeTraining(seed: UInt64(max(training.map { Int($0.seed) } ?? 0, game.progress.attempts(EyeTraining.record)) + 1))
    }

    private func answer(_ way: Variation) {
        guard let now, picked == nil else { return }
        picked = way
        let isRight = way == now.question.answer
        if isRight { right += 1 }
        game.sound.play(isRight ? .stamp : .tick, gain: 0.5)
        Haptics.verdict(isRight)
    }

    private func goOn() {
        guard picked != nil else { return }
        Haptics.click()
        (picked, single) = (nil, nil)
        if place + 1 < EyeTraining.length { place += 1 } else {
            let points = EyeTraining.score(right: right)
            game.record(EyeTraining.record, score: points)
            isOver = true
            Haptics.verdict(points >= Scoring.pass)
        }
    }

    // MARK: The laboratory

    /// Makes the pictures of the whole round, one question after the other, while the player looks at those that are there.
    private func develop() async {
        guard let training else { return }
        for i in 0 ..< EyeTraining.length where ready[i] == nil {
            guard !Task.isCancelled else { return }
            // A scene without a question would be a fault, and the tests look for it. The player gets the next one.
            for id in [training.scenes[i]] + training.scenes where ready[i] == nil {
                let made = try? await picture(id, i, training)
                guard !Task.isCancelled else { return }
                ready[i] = made
            }
        }
    }

    private func picture(_ id: String, _ i: Int, _ training: EyeTraining) async throws -> Ready? {
        let (film, index) = try await game.rehearsal(of: id), work = film.scenes[index], story = Story.of(id)
        let manifest = try game.content.manifest(work.state.set), troupe = try await game.company.gathered(Array(Set(work.state.actors.map(\.cast))))
        let made = await Task.detached(priority: .userInitiated) { () -> (EyeTraining.Question, Beside)? in
            let scene = InsideScene(film: work, story: story, manifest: manifest, call: CrewCall(troupe: troupe, manifest: manifest))
            return training.question(i, in: scene, troupe: troupe).flatMap { question in Beside(scene, troupe, Keepsake(version: question.version)).map { (question, $0) } }
        }.value
        guard !Task.isCancelled, let (question, pair) = made, let one = pair.side(isMine: false, at: question.share), let two = pair.side(isMine: true, at: question.share) else { return nil }
        await game.whenPresent()
        guard !Task.isCancelled else { return nil }
        stage.open(one.setup, performance: one.play)
        let wide = room.isNarrow ? 800 : 1100
        guard let left = stage.photograph(one.setup, performance: one.play, time: one.time, width: wide) else { return nil }
        await Task.yield()
        guard !Task.isCancelled, let changed = stage.photograph(two.setup, performance: two.play, time: two.time, width: wide) else { return nil }
        return Ready(question: question, film: left, other: changed, shifts: Beside.shifts(one, two))
    }

    /// Answers by itself for the photographer: right, wrong, and right again.
    private func demonstrate(_ guide: (String) async -> Void) async {
        for i in 0 ..< EyeTraining.length {
            for _ in 0 ..< 240 where now == nil { try? await Task.sleep(for: .milliseconds(250)) }
            guard !Task.isCancelled, let now else { break }
            try? await Task.sleep(for: .milliseconds(500))
            await guide("\(i)")
            answer(i == 1 ? now.question.ways.first { $0 != now.question.answer } ?? now.question.answer : now.question.answer)
            try? await Task.sleep(for: .milliseconds(600))
            await guide("\(i)-after")
            goOn()
            try? await Task.sleep(for: .milliseconds(400))
        }
        await guide("over")
    }
}

/// The door to it, for the pages that show it.
struct EyeCard: View {
    @Environment(Game.self) private var game

    var body: some View {
        let rounds = game.progress.attempts(EyeTraining.record)
        Button { game.path.append(.eye); Haptics.click() } label: {
            HStack(alignment: .center, spacing: px(14)) {
                Image(systemName: "eye").font(.symbol(20, .semibold)).foregroundStyle(Theme.lamp).frame(width: px(30))
                VStack(alignment: .leading, spacing: px(3)) {
                    Text(say("What has been changed?")).font(.label(18))
                    Text(say("A moment of a film, and beside it the same moment with one thing changed. Train your eye, as often as you like.")).font(.label(13.5)).opacity(0.85).fixedSize(horizontal: false, vertical: true)
                    if rounds > 0 { Stars(count: game.progress.stars(EyeTraining.record), size: 12) }
                }
                Spacer(minLength: px(6))
                Image(systemName: "arrow.forward").font(.symbol(15, .semibold)).foregroundStyle(Theme.lamp)
            }
            .multilineTextAlignment(.leading).foregroundStyle(.white).padding(.horizontal, px(15)).padding(.vertical, px(12)).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.slate.opacity(0.92), in: .rect(cornerRadius: px(6))).overlay(RoundedRectangle(cornerRadius: px(6)).stroke(Theme.line)).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityElement(children: .combine).accessibilityIdentifier("eye")
    }
}
