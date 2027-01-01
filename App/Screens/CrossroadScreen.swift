import StageModel
import StudioCore
import SwiftUI
import Wording

/// Somebody had to decide something while a famous film was made. The player stands in their place, takes a way, and then reads what they did, what
/// came of it, and what one can learn from it. There are no points: nobody knew at that time whether it was right.
struct CrossroadScreen: View {
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var film: Classic

    @State private var place = 0
    @State private var choices: [Int] = []
    @State private var isAnswered = false
    @State private var hasSet = false

    private var all: [Crossroad] { Crossroad.of(film.id) }
    private var isOver: Bool { place >= all.count }
    private var isWide: Bool { room.width > room.height * 1.15 }
    /// How often the player went the same way as they did.
    private var same: Int { choices.count { $0 == 0 } }

    var body: some View {
        ZStack {
            Theme.black.ignoresSafeArea()
            StageView().ignoresSafeArea().opacity(hasSet ? 1 : 0).accessibilityHidden(true)
            LinearGradient(colors: [.black.opacity(0.62), .black.opacity(0.86)], startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false)
            VStack(spacing: px(10)) {
                head
                ScrollView {
                    let layout = isWide ? AnyLayout(HStackLayout(alignment: .center, spacing: px(26))) : AnyLayout(VStackLayout(alignment: .leading, spacing: px(22)))
                    layout {
                        Group { if isOver { ending } else if isAnswered { outcome(all[place]) } else { question(all[place]) } }.frame(maxWidth: .infinity, alignment: .leading)
                        Group { if isOver { summary } else if isAnswered { learnt(all[place]) } else { ways(all[place]) } }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxWidth: px(isWide ? 1080 : 640)).padding(.vertical, px(6)).frame(maxWidth: .infinity, minHeight: max(0, room.height - px(76)))
                }
                .id([place, isAnswered ? 1 : 0]).scrollIndicators(.never).scrollBounceBehavior(.basedOnSize).scrollClipDisabled(!Device.canPoint).remoteRegion().transition(.opacity)
            }
            .padding(.horizontal, px(14)).padding(.vertical, px(8)).reads()
        }
        .animation(.easeOut(duration: 0.3), value: isAnswered).animation(.easeOut(duration: 0.3), value: place)
        .task { await dressSet() }
        .task { if let guide = game.guide { await demonstrate(guide) } }
        .onDisappear { game.clear { $0.onTick = nil; $0.viewer = nil } }
    }

    private var head: some View {
        HStack(alignment: .center, spacing: px(12)) {
            BackButton(symbol: "xmark")
            VStack(alignment: .leading, spacing: px(1)) {
                Text(film.title.said).font(.label(16)).lineLimit(1).minimumScaleFactor(0.7)
                Text(film.credit).font(.label(12.5)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            HStack(spacing: px(6)) { ForEach(all.indices, id: \.self) { i in Capsule().fill(i < choices.count ? Theme.lamp : .white.opacity(i == place ? 0.75 : 0.22)).frame(width: px(i == place ? 22 : 12), height: px(5)) } }
                .accessibilityElement().accessibilityLabel(say("Question \(min(place + 1, all.count)) of \(all.count)"))
        }
        .remoteRegion()
    }

    // MARK: One of them

    private func question(_ one: Crossroad) -> some View {
        VStack(alignment: .leading, spacing: px(10)) {
            Label(one.you.said, systemImage: "person.fill.questionmark").font(.label(16)).foregroundStyle(Theme.lamp)
            Text(one.text.said).font(.prose(isWide ? 21 : 20)).lineSpacing(px(4)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityIdentifier("crossroad")
        }
    }

    private func ways(_ one: Crossroad) -> some View {
        VStack(alignment: .leading, spacing: px(9)) {
            Text(say("What would you have done?")).font(.label(14)).foregroundStyle(Theme.dim)
            ForEach(one.order, id: \.self) { i in
                Button { decide(i) } label: {
                    Text(one.ways[i].title.said).font(.label(17)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: px(50), alignment: .leading).padding(.horizontal, px(15)).padding(.vertical, px(5))
                        .background(Theme.key, in: .rect(cornerRadius: px(7))).overlay(RoundedRectangle(cornerRadius: px(7)).stroke(Theme.line)).contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityIdentifier("way.\(i)")
            }
        }
    }

    /// What they did, and what became of the way that the player took.
    private func outcome(_ one: Crossroad) -> some View {
        let mine = choices.last ?? 0
        return VStack(alignment: .leading, spacing: px(12)) {
            VStack(alignment: .leading, spacing: px(4)) {
                Text(mine == 0 ? say("They did the same.") : say("They did something else:")).font(.label(15)).foregroundStyle(Theme.lamp)
                Text(one.theirs.title.said).font(.title(isWide ? 23 : 21)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            }
            Text(one.theirs.then.said).font(.prose(isWide ? 18 : 17)).lineSpacing(px(3)).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("whatTheyDid").readByRemote()
            if mine != 0 {
                let way = one.ways[mine]
                VStack(alignment: .leading, spacing: px(4)) {
                    Text(way.kind == .tried ? say("Your way was tried as well:") : say("And your way? Nobody knows. This is a guess:")).font(.label(14)).foregroundStyle(Theme.dim)
                    Text(way.title.said).font(.label(16)).fixedSize(horizontal: false, vertical: true)
                    Text(way.then.said).font(.label(15.5)).lineSpacing(px(2)).opacity(0.9).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(px(13)).background(Theme.key, in: .rect(cornerRadius: px(7))).readByRemote()
            }
        }
    }

    private func learnt(_ one: Crossroad) -> some View {
        VStack(alignment: .leading, spacing: px(14)) {
            VStack(alignment: .leading, spacing: px(5)) {
                Text(say("What you take home from it")).font(.label(13)).foregroundStyle(Theme.lamp)
                Text(one.lesson.said).font(.label(17)).lineSpacing(px(3)).fixedSize(horizontal: false, vertical: true)
            }
            ActionButton(title: "Go on", symbol: "arrow.forward", action: goOn).accessibilityIdentifier("goOn").comesFirst()
            origin(one.source)
        }
    }

    /// Where it was read. A television has nothing to open it with.
    @ViewBuilder private func origin(_ address: String) -> some View {
        let name = URL(string: address)?.host()?.replacingOccurrences(of: "www.", with: "") ?? address, words = Text(say("Read at \(name)")).font(.label(12.5)).foregroundStyle(Theme.dim)
        #if os(tvOS)
        words
        #else
        if let url = URL(string: address) { Link(destination: url) { words.underline().frame(minHeight: px(32)).contentShape(.rect) }.accessibilityIdentifier("origin") }
        #endif
    }

    // MARK: The end

    private var ending: some View {
        VStack(alignment: .leading, spacing: px(13)) {
            Text(same == all.count ? say("You went the same way as they did.") : same == 0 ? say("You would have made another film.") : say("You went the same way \(same) out of \(all.count) times.")).font(.title(27))
                .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityIdentifier("crossroadsOver")
            Text(say("None of them knew at that time whether it was right. They decided, and then they made it right.")).font(.label(16)).foregroundStyle(.white.opacity(0.85)).lineSpacing(px(2)).fixedSize(horizontal: false, vertical: true)
            Flow(spacing: px(9)) {
                let next = game.progress.nextCrossroads
                if next != film { ActionButton(title: say("On to “\(next.title.said)”"), symbol: "arrow.forward") { go(on: next) }.accessibilityIdentifier("nextCrossroads").comesFirst() }
                if let scene, CallSheet.hasBothHands { QuietButton(title: FloorTask.inside.title, symbol: FloorTask.inside.symbol) { game.path.append(.inside(scene)) }.accessibilityIdentifier("inside") }
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: px(10)) {
            ForEach(Array(all.enumerated()), id: \.element.id) { i, one in
                HStack(alignment: .firstTextBaseline, spacing: px(10)) {
                    let isSame = choices.indices.contains(i) && choices[i] == 0
                    Image(systemName: isSame ? "equal.circle.fill" : "arrow.triangle.branch").font(.symbol(14, .semibold)).foregroundStyle(isSame ? Theme.good : Theme.lamp).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: px(2)) {
                        Text(one.theirs.title.said).font(.label(16)).fixedSize(horizontal: false, vertical: true)
                        if !isSame, choices.indices.contains(i) { Text(say("You: \(one.ways[choices[i]].title)")).font(.label(13.5)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true) }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(px(14)).background(Theme.key, in: .rect(cornerRadius: px(7)))
    }

    // MARK: Hands

    private func decide(_ way: Int) {
        guard !isAnswered, !isOver else { return }
        choices.append(way)
        game.change { $0.decide(all[place], way: way) }
        isAnswered = true
        Haptics.click()
    }

    private func goOn() {
        isAnswered = false
        place += 1
        if isOver { game.sound.play(.stamp, gain: 0.6) } else { Haptics.click() }
    }

    /// The next film takes the place of this one, so that the way back stays short.
    private func go(on next: Classic) {
        Haptics.click()
        game.path[game.path.count - 1] = .crossroads(next.id)
    }

    // MARK: Behind it

    /// The scene of the film that can be played in the game.
    private var scene: String? { Story.films.first { $0.source?.film == film }?.scenes.first?.id }

    /// The set of the film stands lit behind the words, and they rehearse.
    private func dressSet() async {
        guard let id = scene, let (made, index) = try? await game.rehearsal(of: id), !Task.isCancelled, let play = made.scenes[index].performance else { return }
        let work = made.scenes[index]
        stage.open(Setup(state: work.state, grade: made.shown), performance: play)
        stage.allowsCamera = false
        stage.monitor.view = .graded
        let eye = AutoCrew.camera(.master, base: stage.setup.camera, people: stage.people, manifest: stage.manifest), still = reduceMotion
        stage.viewer = eye
        stage.isPlaying = true
        stage.onTick = { [stage] time, _ in
            var c = eye
            c.position += SIMD3(still ? 0 : Float(sin(time / 9)) * 0.22, 0, 0)
            stage.viewer = c
            if time > play.duration + 1 { stage.seek(0); stage.isPlaying = true }
        }
        game.sound.ambience(set: work.state.set, isNight: !(6.5 ... 18.5).contains(work.state.atmosphere.hour), gain: 0.35)
        withAnimation(.easeOut(duration: 0.5)) { hasSet = true }
    }

    /// Decides by itself for the photographer: once like them, and then in another way.
    private func demonstrate(_ guide: (String) async -> Void) async {
        for _ in 0 ..< 60 where !hasSet { try? await Task.sleep(for: .milliseconds(250)) }
        while !isOver, !Task.isCancelled {
            await guide("\(place)")
            decide(place == 0 ? 0 : place)
            await guide("\(place)-after")
            goOn()
            try? await Task.sleep(for: .milliseconds(600))
        }
        await guide("over")
    }
}

/// The door to the decisions of a film, for the pages that show it.
struct CrossroadCard: View {
    @Environment(Game.self) private var game
    var film: Classic
    /// On the shelf it speaks of all the films together.
    var isForAll = false

    var body: some View {
        let count = isForAll ? Crossroad.all.count : Crossroad.of(film.id).count, done = game.progress.decided(in: isForAll ? nil : film)
        Button { game.path.append(.crossroads(film.id)); Haptics.click() } label: {
            HStack(alignment: .center, spacing: px(14)) {
                Image(systemName: "arrow.triangle.branch").font(.symbol(20, .semibold)).foregroundStyle(Theme.lamp).frame(width: px(30))
                VStack(alignment: .leading, spacing: px(3)) {
                    Text(say("What would you have done?")).font(.label(18))
                    Text(isForAll ? say("\(count) times somebody had to decide while one of these films was made, and nobody knew whether it was right.") : say("\(count) times somebody had to decide while this film was made, and nobody knew whether it was right.")).font(.script(14.5))
                        .opacity(0.85).fixedSize(horizontal: false, vertical: true)
                    if done > 0 { Text(say("\(done) of \(count) decided")).font(.label(12.5)).foregroundStyle(Theme.lamp) }
                }
                Spacer(minLength: px(6))
                Image(systemName: "arrow.forward").font(.symbol(15, .semibold)).foregroundStyle(Theme.lamp)
            }
            .multilineTextAlignment(.leading).foregroundStyle(.white).padding(.horizontal, px(15)).padding(.vertical, px(12)).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.slate.opacity(0.92), in: .rect(cornerRadius: px(6))).overlay(RoundedRectangle(cornerRadius: px(6)).stroke(Theme.line)).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityElement(children: .combine).accessibilityIdentifier("crossroads")
    }
}
