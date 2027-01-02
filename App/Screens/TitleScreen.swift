import StudioCore
import SwiftUI
import Wording

/// Opens on a film that runs already: the one that waits behind "Walk into a film", as it was cut, without its sound.
struct TitleScreen: View {
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.room) private var room
    @State private var name = ""
    @FocusState private var isTyping: Bool
    /// Runs the film behind the menu.
    @State private var projector: FilmPlayer?
    /// The lamp of the projector. It stays dark until the film is in it.
    @State private var isLit = false
    /// Where the whole picture is on the screen, and where the words begin in it.
    @State private var glass = CGRect.zero
    @State private var words = CGRect.zero

    /// The words stand on the side where reading begins, and the picture makes room for them there.
    private var isMirrored: Bool { game.language.isRightToLeft }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.black.ignoresSafeArea()
            StageView().onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { glass = $0; frame() }.opacity(isLit ? 1 : 0).ignoresSafeArea().accessibilityHidden(true)
            LinearGradient(stops: [.init(color: .black.opacity(0.9), location: 0), .init(color: .black.opacity(0.62), location: 0.4), .init(color: .clear, location: 0.78)], startPoint: isMirrored ? .bottomTrailing : .bottomLeading, endPoint: isMirrored ? .topLeading : .topTrailing).keepsItsSides().ignoresSafeArea().allowsHitTesting(false)
            VStack(alignment: .leading, spacing: px(room.isShallow ? 12 : 18)) {
                let isLow = room.isShallow && game.progress.hasSeenWelcome
                VStack(alignment: .leading, spacing: px(isLow ? 0 : 4)) {
                    Text(say("Roll Credits")).font(.title(isLow ? 42 : 52)).kerning(Typeface.tracking(1)).accessibilityAddTraits(.isHeader)
                    Text(say("Learn every job on a film. Earn your name at the end of it.")).font(.label(isLow ? 15 : 18)).foregroundStyle(.white.opacity(0.85)).shadow(color: .black, radius: 5)
                        // Two lines beside the picture, and not one that runs into it.
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: px(isLow ? 440 : room.isShallow ? 360 : 460), alignment: .leading)
                }
                if game.progress.hasSeenWelcome { menu } else { welcome }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { words = $0; frame() }
            .padding(.horizontal, px(28)).padding(.bottom, px(room.isShallow ? 16 : 24))
            HStack(spacing: px(8)) {
                if game.progress.hasSeenWelcome {
                    MonitorButton(symbol: "info", label: "About the game") { game.path = [.notices] }.accessibilityIdentifier("notices").comesLast()
                    MonitorButton(symbol: game.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", label: game.isMuted ? "Turn on the music and the sound behind it" : "Turn off the music and the sound behind it") { game.isMuted.toggle(); game.sound.theme(isOn: !game.isMuted) }.accessibilityIdentifier("music").comesLast()
                }
                LanguagePicker()
            }
            .padding(px(14)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
        .onAppear { listen() }
        .task(id: game.path.isEmpty) { await run() }
        // The film changes sides with the words.
        .onChange(of: isMirrored) { frame() }
        .onChange(of: game.path.isEmpty) {
            guard !game.path.isEmpty else { return }
            game.sound.theme(isOn: false)
            // What the next screen puts on the stage is its own.
            projector?.pause()
        }
    }

    /// Five things to do, and below them the rest of the studio by name. Everything is one touch away, and nothing is behind anything.
    private var menu: some View {
        VStack(alignment: .leading, spacing: px(9)) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(maximum: px(430)), spacing: px(8)), count: room.isShallow && room.width > px(620) ? 2 : 1), alignment: .leading, spacing: px(8)) { ways }.remoteRegion()
            Flow(spacing: px(7)) { places }.frame(maxWidth: px(room.isShallow ? 868 : 430), alignment: .leading).remoteRegion()
        }
    }

    @ViewBuilder private var ways: some View {
        // Straight back to the film on the desk, if there is one.
        let film = game.films.first { $0.premiere == nil && !$0.isUntouched }
        Way(symbol: "film", title: say("Make a film"), detail: film.map { say("Go on with “\($0.title)”") } ?? say("Pick a script or write your own"), isFirst: true) { game.path = film.map { [.films, .film($0.id)] } ?? [.films] }.accessibilityIdentifier("films").comesFirst()
        if CallSheet.hasBothHands {
            let scene = game.progress.nextInside(), film = Homage.of(.scene(scene.id))?.film
            Way(symbol: FloorTask.inside.symbol, title: say("Walk into a film"), detail: film.map { "\($0.title.said) · \(numeral($0.year))" } ?? scene.heading.said) { game.path = [.sets, .inside(scene.id)] }.accessibilityIdentifier("intoFilm")
        }
        if let next = game.progress.next {
            Way(symbol: "graduationcap.fill", title: say("Learn"), detail: say("Next: \(next.title)")) { game.path = [.career, .lesson(next.id)] }.accessibilityIdentifier("continue")
        } else {
            Way(symbol: "graduationcap.fill", title: say("Learn"), detail: say("Every job and every lesson")) { game.path = [.career] }.accessibilityIdentifier("continue")
        }
        let work = game.progress.nextOnSet
        Way(symbol: "figure.walk", title: say("Go on set"), detail: game.progress.knowsTheSet ? work.task.title.said : say("Walk in and look round")) { game.path = [.sets, .floor(work.scene.id)] }.accessibilityIdentifier("onSet")
        Way(symbol: "star.fill", title: say("Famous films"), detail: say("Film of the day: \(Classic.ofTheDay().title)")) { game.path = [.classics] }.accessibilityIdentifier("classics")
    }

    @ViewBuilder private var places: some View {
        let day = game.progress.nextShift
        Door(symbol: "person.3.fill", title: "The whole crew") { game.path = [.career] }.accessibilityIdentifier("career")
        Door(symbol: "sun.horizon.fill", title: "A day on the job") { game.path = [.career, .role(day.role), .shift(day.role)] }.accessibilityIdentifier("shift")
        Door(symbol: "mic.fill", title: "The dubbing room") { game.path = [.voices] }.accessibilityIdentifier("voices")
        Door(symbol: "camera.fill", title: "The rental house") { game.path = [.house] }.accessibilityIdentifier("house")
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: px(10)) {
            Text(say("Whose name goes in the credits?")).font(.label(16))
            HStack(spacing: px(12)) {
                TextField(say("Your name"), text: $name).font(.title(20)).namesOnly().fieldInABox().focused($isTyping).inkWhenLit(isTyping).submitLabel(.done)
                    .padding(.horizontal, px(Device.canPoint ? 14 : 0)).frame(width: px(260), height: px(46)).background(.black.opacity(0.5), in: .rect(cornerRadius: px(5)))
                    // A television draws its own field.
                    .overlay(RoundedRectangle(cornerRadius: px(5)).stroke(.white.opacity(Device.canPoint ? 0.4 : 0))).onSubmit(begin).accessibilityIdentifier("name")
                ActionButton(title: "Begin", action: begin).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityIdentifier("begin")
            }
        }
    }

    private func begin() {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        isTyping = false
        game.setName(name)
        if let first = Curriculum.path.first { game.path = [.career, .lesson(first.id)] }
    }

    /// Puts the next film into the projector and runs it, over and over. The sets, the people and the light are the ones that somebody walks into
    /// one touch later, so that what they have seen here is there already.
    private func run() async {
        guard game.path.isEmpty, projector == nil else { return }
        let scene = game.progress.nextInside()
        guard let made = try? await game.rehearsal(of: scene.id), !Task.isCancelled, game.path.isEmpty else { return }
        let projector = FilmPlayer(game: game, film: made.film, only: made.index)
        self.projector = projector
        // An iPad has more height than a film. The set goes on there as bright as it is, and nobody sees where the frame ends.
        stage.monitor.outsideDim = 1
        // Whoever wants nothing to move gets one picture of it.
        if reduceMotion { projector.glance(at: projector.duration * 0.4) } else { projector.play(isSilent: true) }
        frame()
        projector.onEnd = { Task { await rewind() } }
        LaunchPlan.log("the title shows \(scene.id)\(reduceMotion ? ", and nothing moves" : "")")
        withAnimation(.easeOut(duration: 1.2)) { isLit = true }
    }

    private func rewind() async {
        withAnimation(.easeIn(duration: 0.8)) { isLit = false }
        try? await Task.sleep(for: .seconds(1.2))
        guard let projector, game.path.isEmpty else { return }
        projector.play(from: 0, isSilent: true)
        withAnimation(.easeOut(duration: 1.2)) { isLit = true }
    }

    /// Puts the film where the words leave room for it: above them on a phone that stands, and beside them everywhere else.
    private func frame() {
        guard projector != nil, glass.width > 0, words.width > 0 else { return }
        // On a phone that lies the menu takes the whole width.
        let width = room.isShallow && room.width > px(620) && game.progress.hasSeenWelcome ? glass.width : px(430 + 28 * 2)
        let place = TitleShot.room(in: glass.size, wordsFrom: words.minY - glass.minY, width: width, isMirrored: isMirrored)
        stage.insets = EdgeInsets(top: place.minY, leading: place.minX, bottom: glass.height - place.maxY, trailing: glass.width - place.maxX)
    }

    private func listen() {
        // Whoever comes in by another door, like a shortcut, has the title only behind them.
        guard game.path.isEmpty else { return }
        game.sound.ambience(set: "office", isNight: true, gain: 0.5)
        if !game.isMuted, game.guide == nil { game.sound.theme(isOn: true) }
    }
}

/// One of the ways into the studio: what one does there, and under it what comes next.
private struct Way: View {
    var symbol: String
    var title: String
    var detail: String
    var isFirst = false
    var action: () -> Void

    var body: some View {
        Button { action(); Haptics.click() } label: {
            HStack(spacing: px(13)) {
                Image(systemName: symbol).font(.symbol(19, .semibold)).frame(width: px(30))
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.label(18)).lineLimit(1).minimumScaleFactor(0.75)
                    Text(detail).font(.label(13)).opacity(0.75).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.symbol(13, .semibold)).opacity(0.5)
            }
            .foregroundStyle(isFirst ? Theme.black : .white).padding(.horizontal, px(15)).frame(height: px(58)).frame(maxWidth: px(430))
            .background(isFirst ? AnyShapeStyle(.white) : AnyShapeStyle(Theme.key), in: .rect(cornerRadius: px(8)))
            .overlay(RoundedRectangle(cornerRadius: px(8)).stroke(isFirst ? .clear : Theme.line)).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityElement(children: .combine)
    }
}

/// A room of the studio, by its name alone.
private struct Door: View {
    var symbol: String
    var title: String
    var action: () -> Void

    var body: some View {
        Button { action(); Haptics.click() } label: {
            HStack(spacing: px(6)) {
                Image(systemName: symbol).font(.symbol(13, .semibold)).foregroundStyle(Theme.lamp)
                Text(title.said).font(.label(14)).lineLimit(1).fixedSize()
            }
            .foregroundStyle(.white).padding(.horizontal, px(10)).frame(height: px(40)).background(Theme.key, in: .rect(cornerRadius: px(7))).overlay(RoundedRectangle(cornerRadius: px(7)).stroke(Theme.line)).frame(minHeight: px(44)).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityElement(children: .combine)
    }
}

/// Both languages by their own names, so whoever cannot read this screen finds the way out of it.
struct LanguagePicker: View {
    @Environment(Game.self) private var game

    var body: some View {
        HStack(spacing: px(3)) {
            ForEach(Language.allCases, id: \.self) { language in
                let isOn = game.language == language
                Button { withAnimation(.easeInOut(duration: 0.25)) { game.speak(language) }; Haptics.click() } label: {
                    Text(language.name).font(.label(15)).lineLimit(1).fixedSize().foregroundStyle(isOn ? Theme.black : .white).padding(.horizontal, px(13)).frame(height: px(34))
                        .background(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.clear), in: .rect(cornerRadius: px(4))).frame(minHeight: px(44)).contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityAddTraits(isOn ? .isSelected : []).accessibilityIdentifier("language.\(language.rawValue)")
            }
        }
        .keepsItsSides()
        .padding(.horizontal, px(5)).background(Theme.key, in: .rect(cornerRadius: px(7))).comesLast()
        .accessibilityElement(children: .contain).accessibilityLabel(say("Language"))
    }
}
