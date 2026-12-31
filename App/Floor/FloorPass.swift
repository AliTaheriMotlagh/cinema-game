import StageModel
import StudioCore
import SwiftUI
import Wording

/// A short break: what the job is about and how it is done, or who has work today, then what the hands do, and the ways out.
struct FloorPause: View {
    @Environment(Game.self) private var game
    @Environment(\.room) private var room
    var host: FloorHost
    var goHome: () -> Void

    /// Room for two pages side by side.
    private var isWide: Bool { !room.isTall && room.width > px(680) }

    var body: some View {
        ZStack {
            Theme.black.opacity(0.74).ignoresSafeArea()
            VStack(spacing: px(12)) {
                if isWide {
                    HStack(alignment: .center, spacing: px(22)) {
                        Scrolled { card }.frame(maxWidth: px(host.task == nil ? 440 : 540))
                        Scrolled { controls }.frame(maxWidth: px(380))
                    }
                    .frame(maxHeight: room.isShallow ? .infinity : nil)
                } else {
                    Scrolled { VStack(spacing: px(16)) { card; controls }.frame(maxWidth: px(540)) }
                }
                ways
            }
            .padding(.vertical, px(room.isShallow ? 14 : 26)).padding(.horizontal, px(18)).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .reads()
    }

    /// The job in hand, and for whoever has none who could use them.
    @ViewBuilder private var card: some View {
        if let task = host.task { Paper(colour: Theme.paper(Role.named(task.role).department)) { page(task) }.readByRemote() } else { jobs }
    }

    /// Always in sight, however long the pages are.
    private var ways: some View {
        Flow(spacing: px(10)) {
            ActionButton(title: "Go on", symbol: "play.fill") { host.closeRequest() }.accessibilityIdentifier("goOn")
            if host.task != nil {
                QuietButton(title: "Show me how", symbol: "eye") { host.showHow() }.accessibilityIdentifier("showHow")
                QuietButton(title: "Give the job back", symbol: "arrow.uturn.backward") { host.giveBack() }.accessibilityIdentifier("giveBack")
            }
            QuietButton(title: "Leave the set", symbol: "door.left.hand.open", action: goHome).accessibilityIdentifier("goHome")
        }
        .frame(maxWidth: px(640)).remoteRegion()
    }

    private func page(_ task: FloorTask) -> some View {
        VStack(alignment: .leading, spacing: px(11)) {
            HStack(spacing: px(11)) {
                Image(systemName: task.symbol).font(.symbol(22))
                VStack(alignment: .leading, spacing: 0) {
                    Text(task.title.said).font(.title(26)).accessibilityAddTraits(.isHeader)
                    Text(task.job.said).font(.label(13)).opacity(0.65)
                }
            }
            Text(task.note.said).font(.script(15)).fixedSize(horizontal: false, vertical: true)
            Rectangle().fill(Theme.ink.opacity(0.25)).frame(height: 1)
            Text(say("How it is done")).font(.label(14)).opacity(0.7)
            ForEach(Array(task.steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .firstTextBaseline, spacing: px(9)) {
                    Text(numeral(i + 1)).font(.gear(17)).frame(width: px(18), alignment: .trailing)
                    Text(step.said).font(.script(14.5)).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("pauseCard")
    }

    /// Whoever only walks about sees who has work for them, and can start at once.
    private var jobs: some View {
        VStack(alignment: .leading, spacing: px(8)) {
            Text(say("Who needs a hand?")).font(.title(24)).accessibilityAddTraits(.isHeader)
            ForEach(FloorTask.offered(in: host.story)) { task in
                let isOut = task.needsBothHands && !CallSheet.hasBothHands
                JobRow(symbol: task.symbol, title: task.title, note: isOut ? "This one needs a game controller." : task.note, colour: Theme.paper(Role.named(task.role).department), stars: game.progress.stars("\(task.id).\(host.scene.id)"), isOn: false) { host.again(task) }
                    .disabled(isOut).accessibilityIdentifier("job.\(task.id)")
            }
        }
        .remoteRegion(fills: false).accessibilityElement(children: .contain).accessibilityIdentifier("pauseCard")
    }

    private var controls: some View {
        VStack(spacing: px(8)) {
            VStack(alignment: .leading, spacing: px(9)) {
                Text(say("What your hands do")).font(.title(20)).accessibilityAddTraits(.isHeader)
                let list = host.board == nil ? FloorControl.all(for: host.hands.kind) : FloorControl.desk(for: host.hands.kind), most = list.map(\.caps.count).max() ?? 1
                ForEach(list) { ControlCaps(control: $0, most: most) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).monitorPanel(14).readByRemote()
            Breaker(title: "Background sound", isOn: Binding(get: { !game.isMuted }, set: { game.isMuted = !$0 })).padding(.horizontal, px(14))
        }
    }
}

/// The job is done: a card for the door with the player's face on it, what the crew says, and where the scene goes now.
struct FloorWrap: View {
    @Environment(Game.self) private var game
    @Environment(\.room) private var room
    var host: FloorHost
    var wrap: FloorHost.Wrap
    @State private var face: CGImage?
    @State private var film: UUID?
    @State private var isBusy = false

    /// A large window has room for a large card.
    private var scale: CGFloat { min(1.5, max(1, min(room.width / px(900), room.height / px(620)))) }

    var body: some View {
        ZStack {
            LinearGradient(colors: [.black.opacity(0.45), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 0) {
                PanelScroll { pages }
                // On a phone that lies down the ways on stay in sight below the pages.
                if room.isShallow {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: px(10)) { steps }
                        HStack(spacing: px(6)) { steps }
                        RowScroll { HStack(spacing: px(10)) { steps } }
                    }
                    .remoteRegion().padding(.horizontal, px(8)).padding(.vertical, px(10)).frame(maxWidth: .infinity)
                }
            }
        }
        .reads()
        .task { if !wrap.isShown { face = game.headshot(.named(host.cast)) } }
    }

    private var pages: some View {
        let layout = room.isTall ? AnyLayout(VStackLayout(spacing: px(20))) : AnyLayout(HStackLayout(alignment: .top, spacing: px(34)))
        return layout {
            if !wrap.isShown { CrewPass(name: game.playerName, job: wrap.task.job, department: Role.named(wrap.task.role).department, face: face, stars: Scoring.stars(wrap.verdict.score), film: host.story.title.said, scale: room.isShallow ? 0.9 : scale, isLow: room.isShallow) }
            VStack(alignment: .leading, spacing: px(14)) {
                Text(wrap.isShown ? say("That is how it is done.") : say("That is a wrap for you.")).font(.title(26 * scale)).accessibilityAddTraits(.isHeader)
                TakePaper(verdict: wrap.verdict, name: host.name(of: wrap.verdict.by), scale: scale).readByRemote()
                if let homage = Homage.of(.floor(wrap.task.id)) { HomageCard(homage: homage).readByRemote() }
                if !room.isShallow { ways }
            }
            .frame(maxWidth: px(440 * scale), alignment: .leading)
        }
        .padding(.top, px(room.isShallow ? 14 : 24)).padding(.bottom, px(room.isShallow ? 8 : 24)).padding(.horizontal, px(22)).frame(maxWidth: .infinity, minHeight: room.isShallow ? nil : room.height)
    }

    private var ways: some View { Flow(spacing: px(10)) { steps }.remoteRegion() }

    private var steps: some View {
        let next = game.progress.nextOnSet
        return Group {
            if wrap.isShown {
                ActionButton(title: "Now it is my turn", symbol: "hand.raised.fill") { host.again(wrap.task) }.accessibilityIdentifier("myTurn")
            } else {
                ActionButton(title: "Stay on the set", symbol: "figure.walk") { host.stay() }.accessibilityIdentifier("stay")
            }
            if wrap.hasPrint, !wrap.isShown {
                QuietButton(title: "Watch the scene", symbol: "play.rectangle") { host.request = .screening }.accessibilityIdentifier("watch")
                if let film {
                    QuietButton(title: "Open the film", symbol: "film") { game.path = [.films, .film(film)] }.accessibilityIdentifier("openFilm")
                } else {
                    QuietButton(title: isBusy ? "It is cut in" : "Put it into the film", symbol: "film") { put() }.disabled(isBusy).accessibilityIdentifier("putIntoFilm")
                }
            }
            if !wrap.isShown { KeepKey(host: host) }
            if wrap.isShown { QuietButton(title: "Stay on the set", symbol: "figure.walk") { host.stay() }.accessibilityIdentifier("stay") }
            if wrap.task == .inside {
                let scene = game.progress.nextInside(after: host.scene.id)
                QuietButton(title: say("On to “\(Story.of(scene.id).title.said)”"), symbol: "arrow.forward") { game.path = [.sets, .inside(scene.id)] }.accessibilityIdentifier("nextScene")
            } else {
                QuietButton(title: say("Next: \(next.task.title)"), symbol: "arrow.forward") { game.path = [.sets, .floor(next.scene.id)] }.accessibilityIdentifier("nextJob")
            }
        }
    }

    private func put() {
        guard let footage = host.footage else { return }
        isBusy = true
        Task {
            film = await game.putIntoFilm(footage, of: host)
            isBusy = false
            // The scene was measured on the stage, so the set has to come back.
            host.enter()
            if film != nil { Haptics.success() }
        }
    }
}

/// The card on a band round the neck that opens every door of a set.
struct CrewPass: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var name: String
    var job: String
    var department: Department
    var face: CGImage?
    var stars: Int
    var film: String
    var scale: CGFloat = 1
    /// On a phone that lies down: a smaller photograph on a shorter band.
    var isLow = false
    @State private var swing = 13.0

    private let width: CGFloat = 212

    private func big(_ size: CGFloat) -> CGFloat { px(size * scale) }

    var body: some View {
        VStack(spacing: 0) {
            Capsule().fill(Theme.black).frame(width: big(36), height: big(8)).padding(.top, big(10)).padding(.bottom, big(9))
            Text(film).font(.label(12 * scale)).opacity(0.7).lineLimit(1)
            Text(job.said).font(.title(22 * scale)).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, big(12)).padding(.bottom, big(9))
            ZStack {
                Color.black.opacity(0.75)
                // Nearer than the picture on a casting board: a pass is about the face.
                if let face { Image(decorative: face, scale: 1).resizable().scaledToFill().scaleEffect(1.75, anchor: UnitPoint(x: 0.5, y: 0.34)).transition(.opacity) }
            }
            .frame(width: big(isLow ? 108 : width - 36), height: big(isLow ? 103 : 168)).clipped().animation(.easeOut(duration: 0.3), value: face != nil)
            Text(name).font(.title(24 * scale)).lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, big(14)).padding(.top, big(10))
            HStack(spacing: big(5)) { ForEach(0 ..< 3, id: \.self) { i in Image(systemName: i < stars ? "star.fill" : "star").font(.symbol(17 * scale)) } }.padding(.top, big(3)).padding(.bottom, big(12))
            Text(say("All areas")).font(.gear(15 * scale)).foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, big(6)).background(Theme.ink)
        }
        .foregroundStyle(Theme.ink).frame(width: big(width)).background(Theme.paper(department)).clipShape(.rect(cornerRadius: big(11)))
        .shadow(color: .black.opacity(0.6), radius: 18, y: 10)
        .background(alignment: .top) { band }
        .rotationEffect(.degrees(swing), anchor: UnitPoint(x: 0.5, y: -0.6))
        .onAppear { if reduceMotion { swing = -2 } else { withAnimation(.interpolatingSpring(stiffness: 34, damping: 3.4)) { swing = -2 } } }
        .padding(.top, big(isLow ? 24 : 70)).padding(.horizontal, px(8))
        .accessibilityElement(children: .ignore).accessibilityLabel("\(name), \(job.said), \(numeral(stars)) / \(numeral(3))").accessibilityIdentifier("crewPass")
    }

    /// Both halves of the band run together at the hole in the card.
    private var band: some View {
        Canvas { context, size in
            for way in [CGFloat(-1), 1] {
                var strap = Path()
                strap.move(to: CGPoint(x: size.width / 2, y: size.height))
                strap.addLine(to: CGPoint(x: size.width / 2 + way * size.width * 0.42, y: 0))
                context.stroke(strap, with: .color(way < 0 ? Theme.record : Color(red: 0.7, green: 0.14, blue: 0.11)), style: StrokeStyle(lineWidth: big(13), lineCap: .butt))
            }
        }
        .frame(width: big(120), height: big(300)).offset(y: -big(286)).allowsHitTesting(false)
    }
}
