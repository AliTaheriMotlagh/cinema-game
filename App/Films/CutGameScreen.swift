import StageModel
import StudioCore
import SwiftUI
import Wording

/// A scene of a real film plays as the film was cut. Now and then it stops just before a cut, and somebody has to say what the
/// audience saw next. Then the film goes on and shows it, and says why.
struct CutGameScreen: View {
    private enum Moment: Equatable { case preparing, rolling, asking, answered, over }

    @Environment(Game.self) private var game
    @Environment(\.room) private var room
    @Environment(\.scenePhase) private var scenePhase
    var story: Story

    @State private var crew = CrewRoom()
    @State private var film: FilmProject?
    @State private var player: FilmPlayer?
    @State private var questions: [CutQuestion] = []
    @State private var answers: [String] = []
    @State private var stills: [String: CGImage] = [:]
    @State private var moment = Moment.preparing
    @State private var job: Task<Void, Never>?
    /// The glass, and the part of it that is free for the picture. The card of a silent film has to cover the picture to the edge.
    @State private var whole = CGRect.zero
    @State private var window = CGRect.zero

    private var question: CutQuestion? { questions.indices.contains(place) ? questions[place] : nil }
    /// The question that is asked, or the one that has just been answered.
    private var place: Int { moment == .answered ? answers.count - 1 : answers.count }
    private var score: Int { CutGame.score(answers, questions) }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let film, let player {
                StageView().onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { whole = $0; frame() }.ignoresSafeArea().accessibilityHidden(true)
                Picture(film: film, player: player).onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { window = $0; frame() }.padding(edges)
                VStack(spacing: 0) {
                    head.frame(height: edges.top)
                    Spacer(minLength: 0)
                    foot(film).frame(maxWidth: px(980)).frame(height: edges.bottom, alignment: .top)
                }
                .padding(.horizontal, px(14))
            } else {
                Working(text: crew.note.isEmpty ? say("The house fills up") : crew.note, share: crew.share)
            }
            if moment == .over { verdict.transition(.opacity) }
        }
        .overlay(alignment: .topLeading) { BackButton(symbol: "xmark").inCorner() }
        .animation(.easeOut(duration: 0.25), value: moment)
        .task { await prepare() }
        .onChange(of: film?.printID) { if let film { player?.project(film) } }
        .onChange(of: scenePhase) { if scenePhase != .active { job?.cancel(); player?.pause() } else if moment == .rolling { roll() } }
        .onDisappear { job?.cancel(); player?.stop(); game.sound.silence() }
        .task { if let guide = game.guide { await demonstrate(guide) } }
    }

    // MARK: Round the picture

    /// The picture never moves: the words have their place under it from the beginning.
    private var edges: EdgeInsets { EdgeInsets(top: px(room.isShallow ? 40 : 66), leading: 0, bottom: px(room.isShallow ? 142 : room.isNarrow ? 350 : 226), trailing: 0) }

    private func frame() { if let free = whole.edges(around: window) { game.stage.insets = free } }

    private var head: some View {
        HStack(spacing: px(6)) {
            ForEach(questions.indices, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1.5).fill(answers.indices.contains(i) ? (answers[i] == questions[i].answer ? Theme.good : Theme.record) : .white.opacity(i == answers.count ? 0.75 : 0.18)).frame(width: px(24), height: px(5))
            }
        }
        .accessibilityElement().accessibilityLabel(say("Question \(min(place + 1, max(questions.count, 1))) of \(questions.count)"))
    }

    @ViewBuilder private func foot(_ film: FilmProject) -> some View {
        switch moment {
        case .asking, .answered:
            if let question { ask(question, film) }
        case .rolling:
            VStack(spacing: px(4)) {
                Text(film.title.said).font(.title(room.isShallow ? 18 : 24)).multilineTextAlignment(.center)
                if answers.isEmpty { Text(say("Watch the scene. At some cuts it stops, and you say what the film shows next.")).font(.label(14.5)).foregroundStyle(Theme.dim).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(.top, px(12)).accessibilityElement(children: .combine)
            if !room.isShallow || !answers.isEmpty { PrintPanel(film: Binding(get: { self.film ?? film }, set: { self.film = $0 })).padding(.top, px(6)) }
        case .preparing, .over: EmptyView()
        }
    }

    private func ask(_ question: CutQuestion, _ film: FilmProject) -> some View {
        let isAnswered = moment == .answered, given = answers.last
        return VStack(spacing: px(room.isShallow ? 5 : 9)) {
            if isAnswered {
                HStack(alignment: .center, spacing: px(12)) {
                    VStack(alignment: .leading, spacing: px(2)) {
                        Text(given == question.answer ? say("That is what the film does.") : say("The film does something else:")).font(.label(room.isShallow ? 14 : 17)).foregroundStyle(given == question.answer ? Theme.good : Theme.lamp).accessibilityIdentifier(given == question.answer ? "right" : "wrong")
                        Text(question.why.said).font(.script(room.isShallow ? 13 : 15)).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ActionButton(title: "Go on", symbol: "arrow.forward", action: goOn).accessibilityIdentifier("goOn")
                }
            } else {
                Text(say("What does the audience see next?")).font(.title(room.isShallow ? 17 : 22)).accessibilityAddTraits(.isHeader)
            }
            let columns = room.isNarrow ? 2 : question.options.count
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(maximum: px(room.isShallow ? 116 : 210)), spacing: px(8)), count: columns), spacing: px(8)) {
                ForEach(question.options, id: \.self) { option($0, question, film, isAnswered: isAnswered, given: given) }
            }
            .remoteRegion()
        }
        .padding(.top, px(room.isShallow ? 5 : 10))
    }

    private func option(_ id: String, _ question: CutQuestion, _ film: FilmProject, isAnswered: Bool, given: String?) -> some View {
        let isRight = id == question.answer, isGiven = id == given
        let name = id == question.now ? say("Stay on this picture") : (film.scenes[0].shot(id)?.name ?? "").said
        // A wide film card keeps the shape of the old screen, so that nothing of the picture is cut away.
        return Button { answer(id) } label: {
            Color.black.aspectRatio(room.isShallow ? 1.75 : 1.5, contentMode: .fit)
                .overlay { if let still = stills[id] { Image(decorative: still, scale: 1).resizable().scaledToFit() } }
                .overlay(alignment: .bottom) { Text(name).font(.label(room.isShallow ? 10.5 : 12.5)).lineLimit(1).minimumScaleFactor(0.65).padding(.horizontal, px(5)).padding(.vertical, px(3)).frame(maxWidth: .infinity).background(.black.opacity(0.72)) }
                .overlay(alignment: .topTrailing) { if isAnswered, isRight || isGiven { Image(systemName: isRight ? "checkmark.circle.fill" : "xmark.circle.fill").font(.symbol(17)).foregroundStyle(isRight ? Theme.good : Theme.record).background(.black, in: .circle).padding(px(5)) } }
                .clipShape(.rect(cornerRadius: px(5)))
                .overlay(RoundedRectangle(cornerRadius: px(5)).stroke(isAnswered && isRight ? Theme.good : isAnswered && isGiven ? Theme.record : Theme.line, lineWidth: px(isAnswered && (isRight || isGiven) ? 3 : 1)))
                .opacity(isAnswered && !isRight && !isGiven ? 0.4 : 1).contentShape(.rect)
        }
        .buttonStyle(Press()).disabled(isAnswered).accessibilityLabel(name).accessibilityIdentifier("option.\(id)")
    }

    private var verdict: some View {
        ZStack {
            Color.black.opacity(0.88).ignoresSafeArea()
            Scrolled {
                VStack(spacing: px(room.isShallow ? 10 : 18)) {
                    Text(score > 99 ? say("You cut like the film.") : score >= Scoring.pass ? say("Nearly the cut of the film. One picture was another one.") : say("You have your own film in your head. Now you know theirs as well.")).font(.title(room.isShallow ? 24 : 30)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityIdentifier("verdict")
                    HStack(spacing: px(18)) {
                        Text(numeral(score)).font(.gear(60)).accessibilityLabel(say("Score \(score) of 100"))
                        Stars(count: Scoring.stars(score), size: 22)
                    }
                    if let homage = story.homage, !homage.watch.isEmpty { WatchLine(text: homage.watch) }
                    Flow(spacing: px(10)) {
                        ActionButton(title: "Film it yourself", symbol: "film") { game.path = [.films, .film(game.begin(story).id)] }.accessibilityIdentifier("filmIt")
                        if CallSheet.hasBothHands, let scene = story.scenes.first { QuietButton(title: FloorTask.inside.title, symbol: FloorTask.inside.symbol) { game.path = [.sets, .inside(scene.id)] }.accessibilityIdentifier("inside") }
                        QuietButton(title: "Watch it again", symbol: "arrow.counterclockwise") { again() }.accessibilityIdentifier("again")
                    }
                    .remoteRegion()
                }
                .frame(maxWidth: px(560)).padding(px(24)).frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: Work

    private func prepare() async {
        guard player == nil else { return }
        do {
            // A fresh company makes it like the film. Whatever the player has made of the scene stays as it is.
            let new = FilmProject(story: story) { try? game.content.manifest($0) }
            let made = try await crew.prepare(new, for: .shots, game: game)
            let projector = FilmPlayer(game: game, film: made, only: 0, isCut: true)
            projector.onEnd = { finish() }
            await projector.prepare()
            guard !Task.isCancelled else { return }
            (film, questions, player) = (made, CutGame.questions(made.scenes[0]), projector)
            frame()
            game.stage.monitor.outsideDim = 0
            moment = .rolling
            roll()
        } catch is CancellationError { return } catch {
            game.problem = say("The film could not be finished. \(error.localizedDescription)")
            if !game.path.isEmpty { game.path.removeLast() }
        }
    }

    /// Plays on to the next question.
    private func roll() {
        guard let player else { return }
        player.play()
        job?.cancel()
        job = Task {
            while !Task.isCancelled, player.isPlaying {
                // A breath before the cut, or a piece of the next picture would be on the screen.
                if let question, player.time >= question.time - 0.06 { player.pause(); stop(at: question); return }
                try? await Task.sleep(for: .milliseconds(10))
            }
        }
    }

    private func stop(at question: CutQuestion) {
        guard let film else { return }
        player?.glance(at: question.time - 0.05)
        stills = [:]
        moment = .asking
        Haptics.click()
        let work = film.scenes[0]
        job = Task {
            for id in question.options {
                await game.whenPresent()
                guard !Task.isCancelled, let shot = work.shot(id) else { return }
                stills[id] = game.still(work, shot: shot, at: min(question.time + work.range.lowerBound + 0.4, work.range.upperBound), grade: film.shown, width: 360)
            }
        }
    }

    private func answer(_ id: String) {
        guard moment == .asking, let question else { return }
        answers.append(id)
        moment = .answered
        if id == question.answer { Haptics.success(); game.sound.play(.stamp, gain: 0.45) } else { Haptics.failure() }
    }

    private func goOn() {
        job?.cancel()
        moment = .rolling
        roll()
    }

    private func finish() {
        guard moment == .rolling else { return }
        game.record(CutGame.record(story.scenes[0].id), score: score)
        if score >= Scoring.pass { game.sound.play(.applause, gain: 0.4) }
        moment = .over
    }

    private func again() {
        answers = []
        player?.seek(0)
        moment = .rolling
        roll()
    }

    /// The tour answers by itself, the second time wrongly.
    private func demonstrate(_ guide: (String) async -> Void) async {
        for i in 0 ..< 12 {
            for _ in 0 ..< 1200 where moment != .asking && moment != .over { try? await Task.sleep(for: .milliseconds(100)) }
            guard moment == .asking, let question, !Task.isCancelled else { break }
            try? await Task.sleep(for: .seconds(1))
            if i < 2 { await guide("question\(i)") }
            answer(i == 1 ? question.options.first { $0 != question.answer } ?? question.answer : question.answer)
            try? await Task.sleep(for: .seconds(0.5))
            if i < 2 { await guide("answer\(i)") }
            goOn()
        }
        for _ in 0 ..< 600 where moment != .over { try? await Task.sleep(for: .milliseconds(100)) }
        try? await Task.sleep(for: .seconds(0.6))
        await guide("verdict")
    }
}

/// What lies over the picture: the card of a silent film, or what is said.
private struct Picture: View {
    var film: FilmProject
    var player: FilmPlayer

    var body: some View {
        // The player knows the time of the scene, and the film counts its title as well.
        let time = film.start(ofScene: 0) + player.time
        Marquee(film: film, moment: player.moment, credits: [], subtitle: film.showsSubtitles ? film.subtitle(at: time) : [], card: film.card(at: time))
    }
}
