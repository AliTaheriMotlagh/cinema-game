import StudioCore
import SwiftUI
import Wording

/// The film and one's own version beside each other, at the same moment of the scene, with the reason for everything that is not the same.
struct FloorBeside: View {
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room
    var host: FloorHost
    @State private var pair: Beside?
    @State private var share = 0.0
    @State private var film: CGImage?
    @State private var mine: CGImage?
    @State private var shifts: [Beside.Shift] = []

    var body: some View {
        ZStack(alignment: .topLeading) {
            Theme.black.opacity(0.95).ignoresSafeArea()
            PanelScroll {
                VStack(spacing: px(14)) {
                    Text(say("The same moment, twice")).font(.title(24)).accessibilityAddTraits(.isHeader).frame(minHeight: px(44))
                    pictures
                    Fader(title: "The moment", value: $share).frame(maxWidth: px(560))
                    reasons
                }
                .reads().padding(.horizontal, px(room.isNarrow ? 16 : 30)).padding(.bottom, px(30)).frame(maxWidth: .infinity)
            }
            .padding(.top, px(12))
            MonitorButton(symbol: "xmark", label: "Back into the scene") { host.closeRequest() }.accessibilityIdentifier("closeBeside").inCorner()
        }
        .task(id: share) { await develop() }
    }

    /// Beside each other or one above the other, whichever makes them larger. Under them there has to be room for the moment.
    private var pictures: some View {
        let shape = film.map { CGFloat($0.width) / CGFloat($0.height) } ?? 4 / 3, width = min(room.width - px(room.isNarrow ? 32 : 60), px(1180)), height = room.height * (room.isShallow ? 0.56 : 0.6)
        let beside = min((width - px(8)) / 2, height * shape), above = min(width, (height - px(8)) / 2 * shape), each = max(beside, above)
        let layout = beside >= above ? AnyLayout(HStackLayout(spacing: px(8))) : AnyLayout(VStackLayout(spacing: px(8)))
        return layout {
            picture(film, say("The film"), isMine: false).frame(width: each, height: each / shape)
            picture(mine, say("Your version"), isMine: true).frame(width: each, height: each / shape)
        }
    }

    private func picture(_ image: CGImage?, _ name: String, isMine: Bool) -> some View {
        ZStack {
            Color.white.opacity(0.05)
            if let image { Image(decorative: image, scale: 1).resizable().scaledToFit() }
        }
        .overlay { Rectangle().stroke(isMine ? Theme.lamp : .white.opacity(0.55), lineWidth: px(1.5)) }
        .overlay(alignment: .topLeading) { Text(name).font(.label(13)).foregroundStyle(isMine ? Theme.black : .white).padding(.horizontal, px(8)).padding(.vertical, px(3)).background(isMine ? AnyShapeStyle(Theme.lamp) : AnyShapeStyle(.black.opacity(0.6)), in: .rect(cornerRadius: px(4))).padding(px(6)) }
        .accessibilityElement().accessibilityLabel(name).accessibilityAddTraits(.isImage).accessibilityIdentifier(isMine ? "besideMine" : "besideFilm")
    }

    /// What has been changed and why one does that, and what it does to whoever looks at it.
    private var reasons: some View {
        let layout = room.width > px(820) ? AnyLayout(HStackLayout(alignment: .top, spacing: px(26))) : AnyLayout(VStackLayout(alignment: .leading, spacing: px(18)))
        return layout {
            VStack(alignment: .leading, spacing: px(11)) {
                head(say("What you have changed"))
                ForEach(pair?.changes ?? []) { change in
                    VStack(alignment: .leading, spacing: px(3)) {
                        HStack(spacing: px(7)) {
                            Image(systemName: change.station.symbol).font(.symbol(14, .medium)).foregroundStyle(Theme.lamp).frame(width: px(22))
                            Text("\(change.station.name.said): \(change.name.said)").font(.label(15)).foregroundStyle(.white)
                        }
                        Text(change.why.said).font(.script(14)).foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true).padding(.leading, px(29))
                    }
                    .accessibilityElement(children: .combine).accessibilityIdentifier("besideChange.\(change.station.rawValue)")
                }
                if let about = pair?.about { Text(say("Your picture stays with \(about), whatever the cuts do.")).font(.script(14)).foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: px(9)) {
                head(say("What it does to the audience"))
                if shifts.isEmpty { Text(say("At this moment hardly anything. Look at another one.")).font(.script(14)).foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true) }
                ForEach(shifts) { shift in
                    VStack(alignment: .leading, spacing: px(2)) {
                        Text(shift.name).font(.label(13)).foregroundStyle(Theme.dim)
                        HStack(spacing: px(8)) {
                            Text(shift.film).foregroundStyle(.white.opacity(0.75))
                            Image(systemName: "arrow.forward").font(.symbol(12, .bold)).foregroundStyle(Theme.dim).accessibilityLabel(say("and now"))
                            Text(shift.mine).foregroundStyle(Theme.lamp)
                        }
                        .font(.label(16))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: px(1180)).accessibilityElement(children: .contain).accessibilityIdentifier("besideReasons")
    }

    private func head(_ text: String) -> some View { Text(text).font(.label(13)).foregroundStyle(Theme.lamp).accessibilityAddTraits(.isHeader) }

    /// Both pictures are taken new when a finger on the strip comes to rest, and the first time at the moment that was on the set.
    private func develop() async {
        if pair == nil {
            guard let now = host.day?.beside else { return }
            pair = now.pair
            // A new share takes this way once more.
            if now.share != share { share = now.share; return }
        } else { try? await Task.sleep(for: .milliseconds(60)) }
        guard !Task.isCancelled, let pair, let one = pair.side(isMine: false, at: share), let other = pair.side(isMine: true, at: share) else { return }
        withAnimation(.easeOut(duration: 0.15)) { shifts = Beside.shifts(one, other) }
        film = stage.photograph(one.setup, performance: one.play, time: one.time, width: 800)
        await Task.yield()
        guard !Task.isCancelled else { return }
        mine = stage.photograph(other.setup, performance: other.play, time: other.time, width: 800)
    }
}

/// Lays the film and one's own version beside each other.
struct BesideKey: View {
    var host: FloorHost

    var body: some View {
        Button { host.layBeside() } label: {
            Image(systemName: "rectangle.split.2x1").font(.symbol(16, .semibold)).foregroundStyle(.white).frame(width: px(44), height: px(42)).background(Theme.key, in: .rect(cornerRadius: px(8))).overlay(RoundedRectangle(cornerRadius: px(8)).stroke(Theme.line)).contentShape(.rect)
        }
        .buttonStyle(Press()).help(say("Side by side")).accessibilityLabel(say("Side by side")).accessibilityHint(say("The film and your version at the same moment.")).accessibilityIdentifier("beside")
    }
}
