import SoundLab
import StageModel
import StudioCore
import SwiftUI
import Wording

/// Lights down. The crew finishes what is open, the film plays with its credits, and then the papers arrive.
struct PremiereScreen: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    @Environment(\.scenePhase) private var scenePhase
    @State private var film: FilmProject
    @State private var crew = CrewRoom()
    @State private var player: FilmPlayer?
    @State private var phase = Phase.preparing
    @State private var showsControls = false
    @State private var showsPrints = false

    private enum Phase { case preparing, playing, judging, reviews }

    init(film: FilmProject) { _film = State(initialValue: film) }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch phase {
            case .preparing, .judging: curtain
            case .playing: if let player { screening(player) }
            case .reviews: if let report = film.premiere { Papers(film: film, report: report, player: player, watch: watch) }
            }
        }
        .animation(.easeInOut(duration: 0.4), value: phase)
        .task { await prepare() }
        .onChange(of: film.printID) { player?.project(film); game.store(film) }
        .onDisappear { player?.stop(); game.clear { _ in } }
        #if os(visionOS)
        .preferredSurroundingsEffect(phase == .playing ? .systemDark : nil)
        #endif
        .onChange(of: scenePhase) { if scenePhase != .active, phase == .playing { player?.pause(); showsControls = true } }
    }

    private var curtain: some View {
        VStack(spacing: px(20)) {
            Text(film.title.said).font(.title(38)).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            Working(text: phase == .judging ? say("The papers go to print") : crew.note.isEmpty ? say("The house fills up") : crew.note, share: phase == .judging ? nil : crew.share)
        }
        .padding(px(24)).frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topLeading) { BackButton(symbol: "xmark").inCorner() }
    }

    // MARK: The screening

    private func screening(_ player: FilmPlayer) -> some View {
        ZStack {
            StageView().ignoresSafeArea().accessibilityHidden(true)
            // Whoever reads why a print looks as it does has no eyes for the words of the film, and they would lie on top of each other.
            Marquee(film: film, moment: player.moment, credits: film.credits(player: game.playerName, earned: game.progress.earned), subtitle: film.showsSubtitles && !(showsPrints && hasControls) ? film.subtitle(at: player.time) : [], card: film.card(at: player.time), isLifted: hasControls && !room.isTall)
                .animation(.easeOut(duration: 0.2), value: hasControls)
            #if !os(tvOS)
            Color.clear.contentShape(.rect).onTapGesture { withAnimation(.easeOut(duration: 0.2)) { showsControls.toggle() } }
                .accessibilityElement().accessibilityLabel(say("The film")).accessibilityHint(say("Shows the controls")).accessibilityAddTraits(.isButton).accessibilityIdentifier("screen")
            #endif
            if hasControls { controls(player).transition(.opacity) }
        }
    }

    private var hasControls: Bool { showsControls || !Device.canPoint }

    private func controls(_ player: FilmPlayer) -> some View {
        VStack {
            HStack {
                BackButton(symbol: "xmark")
                Spacer()
                QuietButton(title: "To the reviews", symbol: "newspaper") { finish() }.accessibilityIdentifier("toReviews")
            }
            Spacer()
            if showsPrints { PrintPanel(film: $film).monitorPanel(10).background(.black.opacity(0.65), in: .rect(cornerRadius: px(10))).transition(.opacity) }
            HStack(spacing: px(12)) {
                MonitorButton(symbol: player.isPlaying ? "pause.fill" : "play.fill", label: player.isPlaying ? say("Pause") : say("Play")) { player.isPlaying ? player.pause() : player.play() }.accessibilityIdentifier("play")
                #if !os(tvOS)
                Slider(value: Binding(get: { player.time }, set: { player.seek($0) }), in: 0 ... max(player.duration, 1)).tint(.white).accessibilityLabel(say("Place in the film"))
                #else
                ProgressView(value: min(player.time, player.duration), total: max(player.duration, 1)).tint(.white)
                #endif
                Text("\(clock(player.time)) / \(clock(player.duration))").font(.gear(17)).monospacedDigit().accessibilityIdentifier("filmTime")
                if !film.script.prints.isEmpty { MonitorButton(symbol: "paintpalette", label: "Colours", isOn: showsPrints) { withAnimation(.easeOut(duration: 0.2)) { showsPrints.toggle() } }.accessibilityIdentifier("prints") }
                MonitorButton(symbol: "captions.bubble", label: "Subtitles", isOn: film.showsSubtitles) { film.hasSubtitles = !film.showsSubtitles; game.store(film) }.accessibilityIdentifier("subtitles")
            }
            .keepsItsSides()
            .monitorPanel(8)
        }
        .padding(px(16))
    }

    // MARK: Work

    private func prepare() async {
        guard player == nil else { return }
        do {
            film = try await crew.prepare(film, for: .shots, game: game)
        } catch is CancellationError { return } catch {
            game.problem = say("The film could not be finished. \(error.localizedDescription)")
            if !game.path.isEmpty { game.path.removeLast() }
            return
        }
        game.store(film)
        let new = FilmPlayer(game: game, film: film)
        new.onEnd = { finish() }
        await new.prepare()
        guard !Task.isCancelled else { return }
        player = new
        if film.premiere == nil { watch() } else { phase = .reviews }
    }

    private func watch() {
        guard let player else { return }
        showsControls = false
        phase = .playing
        game.stage.insets = EdgeInsets()
        // In a cinema there is nothing round the picture.
        game.stage.monitor.outsideDim = 0
        player.play(from: 0)
        if let guide = game.guide { Task { await demonstrate(guide) } }
    }

    /// The tour hangs up every print of a real film, one after the other.
    private func demonstrate(_ guide: (String) async -> Void) async {
        try? await Task.sleep(for: .seconds(FilmProject.titleLength + 2))
        if player?.isPlaying != true || player?.time == 0 { LaunchPlan.log("problem: the lights are down, and the film stands still") }
        (showsControls, showsPrints) = (true, true)
        for print in film.script.prints {
            film.project(print)
            try? await Task.sleep(for: .seconds(1))
            await guide("print-\(print.id)")
        }
        (showsControls, showsPrints) = (false, false)
        await guide("prints-over")
    }

    private func finish() {
        player?.stop()
        guard film.premiere == nil, let player else { phase = .reviews; return }
        phase = .judging
        Task {
            film.premiere = await crew.judge(film, player: player, game: game)
            game.store(film)
            phase = .reviews
            if let report = film.premiere, report.stars >= 3 { game.sound.play(.applause, gain: Float(report.stars) * 0.16) }
            Haptics.success()
        }
    }
}

/// The title card and the rolling credits, over a black screen.
struct Marquee: View {
    var film: FilmProject
    var moment: FilmProject.Moment
    var credits: [(role: Role, name: String)]
    var subtitle: [String] = []
    var card: TitleCard?
    /// Whether controls lie along the lower edge, so that the words of the film stand above them.
    var isLifted = false

    var body: some View {
        GeometryReader { g in
            // The same proportions as in the exported file: a 16:9 card in the middle of the screen.
            let h = min(g.size.height, g.size.width * 9 / 16), unit = h / 1080
            ZStack {
                switch moment {
                case let .title(t):
                    Color.black
                    Text(film.title.said).font(.card(.title, 88 * unit)).kerning(Typeface.tracking(2 * unit)).multilineTextAlignment(.center).opacity(min(1, t / 0.8) * min(1, max(0, (FilmProject.titleLength - 0.4 - t) / 0.6)))
                case let .credits(t):
                    Color.black
                    let y = CreditsLayout.scroll(at: t, length: film.creditsLength, rows: credits.count)
                    ZStack {
                        Text(film.title.said).font(.card(.title, 60 * unit)).position(x: g.size.width / 2, y: h * y)
                        ForEach(Array(credits.enumerated()), id: \.offset) { i, credit in
                            let row = h * (y + CreditsLayout.head + Double(i) * CreditsLayout.row)
                            if row > -80, row < h + 80 {
                                HStack(spacing: 48 * unit) {
                                    Text(credit.role.credit.said).foregroundStyle(.white.opacity(0.68)).frame(maxWidth: .infinity, alignment: .trailing)
                                    Text(credit.name.said).frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .reads().font(.card(.title, 30 * unit)).lineLimit(1).position(x: g.size.width / 2, y: row)
                            }
                        }
                    }
                    .frame(height: h).clipped()
                case .black, .end: Color.black
                case .scene where card != nil: if let card { SilentCard(card: card, unit: unit) }
                case .scene:
                    VStack(spacing: 6 * unit) { ForEach(subtitle, id: \.self) { Text($0) } }
                        .font(.card(.label, 44 * unit)).shadow(color: .black, radius: 3 * unit).shadow(color: .black.opacity(0.8), radius: 9 * unit)
                        .frame(height: 260 * unit, alignment: .bottom).position(x: g.size.width / 2, y: g.size.height / 2 + (isLifted ? 155 : 235) * unit)
                }
            }
            .foregroundStyle(.white).frame(width: g.size.width, height: g.size.height)
        }
        .keepsItsSides()
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The rule the film gave itself, and whether it held.
private struct PromiseLine: View {
    var promise: FilmReport.Promise

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: px(10)) {
            Image(systemName: promise.isKept ? "hand.raised.fill" : "hand.raised.slash").font(.symbol(15)).foregroundStyle(promise.isKept ? Theme.good : Theme.record)
            VStack(alignment: .leading, spacing: px(2)) {
                Text(promise.isKept ? say("\(promise.name): kept") : say("\(promise.name): broken")).font(.label(16))
                Text(promise.note.said).font(.script(14)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine).accessibilityIdentifier("promise")
    }
}

/// The morning after: what the papers said, what it won, and what to do with the film.
private struct Papers: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    var film: FilmProject
    var report: FilmReport
    var player: FilmPlayer?
    var watch: () -> Void
    @State private var exporter = Exporter()
    @State private var note: String?

    private var isTight: Bool { room.isNarrow }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView {
                VStack(alignment: .leading, spacing: px(20)) {
                    HStack(alignment: .top, spacing: px(20)) {
                        if !isTight { Poster(film: film).frame(width: px(150), height: px(225)) }
                        VStack(alignment: .leading, spacing: px(8)) {
                            Text(film.title.said).font(.title(32)).accessibilityAddTraits(.isHeader).accessibilityIdentifier("reviews")
                            HStack(spacing: px(4)) { ForEach(0 ..< 5, id: \.self) { Image(systemName: $0 < report.stars ? "star.fill" : "star").font(.symbol(18)).foregroundStyle($0 < report.stars ? Theme.lamp : .white.opacity(0.3)) } }
                                .accessibilityElement().accessibilityLabel(say("\(report.stars) of 5 stars"))
                            Text(say("\(money(Double(report.tickets))) tickets. \(report.audience)% of the audience would see it again.")).font(.label(16)).foregroundStyle(Theme.dim)
                            ForEach(report.awards, id: \.self) { award in Label(award.said, systemImage: "laurel.leading").font(.label(16)).foregroundStyle(Theme.lamp) }
                        }
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: px(230)), spacing: px(12), alignment: .top)], spacing: px(12)) {
                        ForEach(report.reviews, id: \.self) { review in Clipping(review: review).readByRemote() }
                    }
                    if let promise = report.promise { PromiseLine(promise: promise).readByRemote() }
                    VStack(spacing: px(8)) { ForEach(report.crafts) { CraftLine(craft: $0) } }.readByRemote()
                    actions
                }
                .frame(maxWidth: px(760)).padding(px(20)).padding(.leading, px(54)).frame(maxWidth: .infinity)
            }
            BackButton().inCorner()
        }
        .background(Theme.black)
        .onDisappear { exporter.cancel() }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: px(12)) {
            Flow(spacing: px(10)) {
                ActionButton(title: "Watch again", symbol: "play.fill", action: watch).accessibilityIdentifier("watchAgain")
                switch exporter.state {
                case .idle, .failed:
                    // A television has nowhere to put a file.
                    #if !os(tvOS)
                    QuietButton(title: "Make a movie file", symbol: "square.and.arrow.down") { export() }.accessibilityIdentifier("export")
                    #endif
                case .working: QuietButton(title: "Stop", symbol: "xmark") { exporter.cancel() }.accessibilityIdentifier("stopExport")
                case let .done(url):
                    #if !os(tvOS)
                    ShareLink(item: url, preview: SharePreview(film.title.said)) {
                        HStack(spacing: px(7)) { Image(systemName: "square.and.arrow.up"); Text(say("Share")) }.font(.label(16)).foregroundStyle(.white).padding(.horizontal, px(15)).frame(minHeight: px(44)).overlay(RoundedRectangle(cornerRadius: px(5)).stroke(Theme.line)).contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityIdentifier("share")
                    #endif
                    if Exporter.canSaveToPhotos {
                        QuietButton(title: "Save to Photos", symbol: "photo") { Task { note = await Exporter.saveToPhotos(url) ? say("The film is in Photos.") : say("Photos did not take the film. Allow Roll Credits to add to your library in Settings.") } }.accessibilityIdentifier("savePhotos")
                    }
                }
            }
            switch exporter.state {
            case let .working(share):
                VStack(alignment: .leading, spacing: px(5)) {
                    ProgressView(value: share).tint(Theme.lamp)
                    Text(say("The lab prints every frame: \(Int(share * 100))%. Go to another app if you like: the work waits, and goes on when you are back.")).font(.label(14)).foregroundStyle(Theme.dim)
                }
                .accessibilityElement(children: .combine).accessibilityIdentifier("exporting")
            case let .failed(why): Text(say("The lab stopped. \(why)")).font(.label(15)).foregroundStyle(Theme.record).fixedSize(horizontal: false, vertical: true)
            case .done: Text(note ?? say("The movie file is ready.")).font(.label(15)).foregroundStyle(Theme.good).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("exported")
            case .idle: EmptyView()
            }
        }
    }

    private func export() {
        guard let sound = player?.soundtrack else { return }
        let isDraft = LaunchPlan.current.exportsDraft
        exporter.start(film, game: game, soundtrack: sound, height: isDraft ? 180 : 1080, samples: isDraft ? 1 : 6)
    }
}

/// A review torn out of a paper.
private struct Clipping: View {
    var review: FilmReport.Review

    var body: some View {
        VStack(alignment: .leading, spacing: px(8)) {
            Text(review.paper.said).font(.title(16)).foregroundStyle(Theme.ink)
            Rectangle().fill(Theme.ink.opacity(0.35)).frame(height: 1)
            Text(quoted(say(review.quote))).font(.script(14)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: px(2)) { ForEach(0 ..< 5, id: \.self) { Image(systemName: $0 < review.stars ? "star.fill" : "star").font(.symbol(11)).foregroundStyle(Theme.ink.opacity($0 < review.stars ? 0.9 : 0.3)) } }
        }
        .padding(px(14)).frame(maxWidth: .infinity, alignment: .leading).background(Color(red: 0.93, green: 0.91, blue: 0.86), in: .rect(cornerRadius: px(1)))
        .accessibilityElement(children: .ignore).accessibilityLabel(say("\(review.paper): \(review.quote) \(review.stars) of 5 stars"))
    }
}

private struct CraftLine: View {
    var craft: FilmReport.Craft

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: px(14)) {
            Text(craft.name.said).font(.label(16)).frame(width: px(90), alignment: .leading)
            Text(numeral(craft.score)).font(.gear(22)).foregroundStyle(craft.score >= 70 ? Theme.good : craft.score >= 50 ? Theme.lamp : Theme.record).frame(width: px(36), alignment: .trailing)
            Text(craft.note.said).font(.label(14)).foregroundStyle(Theme.dim).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
