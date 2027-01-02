import StageModel
import StudioCore
import SwiftUI
import Wording

/// The set to walk about on: the player has a body of their own, talks to the crew, does their work, and plays a scene.
struct FloorScreen: View {
    @Environment(Game.self) private var game
    @Environment(\.room) private var room
    @Environment(\.wings) private var wings
    @State fileprivate var host: FloorHost
    @State private var isIn = false

    init(scene: ScriptScene, game: Game, job: FloorTask? = nil) { _host = State(initialValue: FloorHost(scene, game: game, job: job)) }

    var body: some View {
        ZStack {
            StageView().onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { host.glass = $0 }.ignoresSafeArea().accessibilityHidden(true).environment(\.isCovered, !isIn || isCovered)
            if isIn { FloorMarks(host: host).ignoresSafeArea().opacity(host.request == .screening ? 0 : 1) }
            // Only the set goes dark while everybody walks back to where they began. The desk stays in the player's hands.
            Color.black.opacity(host.isBlinking ? 1 : 0).ignoresSafeArea().allowsHitTesting(false)
            if isIn {
                if host.request == .screening { FloorDailies(host: host) } else { floor }
            } else {
                CallSheet(host: host, walkIn: walkIn).reads().transition(.opacity)
            }
        }
        .keepsItsSides()
        .cinema()
        .onChange(of: wings, initial: true) { host.margin = wings > 0 ? wings + px(22) : 0 }
        .task {
            await host.open()
            if let guide = game.guide { if host.job == .inside, LaunchPlan.current.bot ?? FloorTask.inside.id == FloorTask.inside.id { await demonstrateInside(guide) } else { await demonstrate(guide) } } else if game.skipsBriefs, host.isReady { walkIn(with: LaunchPlan.current.bot.flatMap(FloorTask.named)) }
        }
        .onDisappear { host.close() }
        .onLeave { if isIn { host.leave() } else { goHome() } }
    }

    fileprivate func walkIn() {
        host.walkIn()
        withAnimation(.easeInOut(duration: 0.6)) { isIn = true }
    }

    /// For tests: a machine does the job from its first word.
    private func walkIn(with task: FloorTask?) {
        if let task { (host.job, host.bot) = (task, FloorBot(task: task.id)) }
        walkIn()
    }

    private func goHome() { if !game.path.isEmpty { game.path.removeLast() } }

    @ViewBuilder private var floor: some View {
        FloorGlass(host: host).ignoresSafeArea()
        FloorPeople(host: host).ignoresSafeArea().accessibilityHidden(isCovered)
        // A card over the set has its own buttons, and nothing behind it asks for a hand. The edges leave the screen for as
        // long, because a button that is only hidden stays in the way of VoiceOver afterwards.
        ZStack { if !isCovered { ZStack { edges }.transition(.opacity) } }.animation(.easeOut(duration: 0.25), value: isCovered)
        if let step = host.lesson { FloorCoach(host: host, step: step, isOnGlass: true).transition(.opacity).id(step) }
        if host.request == .gestures { GesturePalette(host: host).transition(.scale(scale: 0.9).combined(with: .opacity)) }
        if host.request == .mirror { FloorMirror(host: host).transition(.opacity) }
        if host.request == .beside { FloorBeside(host: host).transition(.opacity) }
        if host.request == .pause { FloorPause(host: host, goHome: goHome).transition(.opacity) }
        if host.request == .wrap, let wrap = host.wrap { FloorWrap(host: host, wrap: wrap).transition(.opacity) }
    }

    private var isCovered: Bool { host.request.map { [.mirror, .pause, .wrap, .beside].contains($0) } ?? false }

    /// Everything along the edges of the picture. In a scene a small glass has a layout of its own, because there is more on that desk than on any other.
    @ViewBuilder private var edges: some View { if host.task == .inside, InsidePhone.isWanted(in: room) { InsidePhone(host: host) } else { usual } }

    @ViewBuilder private var usual: some View {
        if host.isRolling { Rectangle().stroke(Theme.record.opacity(0.85), lineWidth: px(3)).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true) }
        VStack(spacing: px(8)) {
            top
            if room.isTall {
                HStack(alignment: .top, spacing: px(8)) { sheet; Spacer(minLength: 0); FloorInstruments(host: host, stands: true) }.padding(.horizontal, px(14))
            }
            Spacer(minLength: 0)
            if room.isTall {
                HStack(alignment: .bottom) { heights; Spacer(minLength: 0); action }.padding(.horizontal, px(14))
                FloorDesk(host: host).padding(.horizontal, px(10))
            } else {
                HStack(alignment: .bottom, spacing: px(12)) {
                    Color.clear.frame(width: host.sheet == nil ? px(side) : TakePaper.width, height: 1)
                    Spacer(minLength: 0)
                    FloorDesk(host: host)
                    Spacer(minLength: 0)
                    ZStack(alignment: .bottomTrailing) { Color.clear.frame(height: 1); action }.frame(width: px(side), alignment: .bottomTrailing)
                }
                .padding(.horizontal, px(14))
            }
        }
        .padding(.vertical, px(12))
        if !room.isTall {
            sheet.padding(px(14)).padding(.top, px(48)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            FloorInstruments(host: host, stands: false, showsNeedles: !hasNeedlesApart).padding(.horizontal, px(14)).padding(.top, px(64)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            if hasNeedlesApart { FloorInstruments(host: host, stands: false, showsPicture: false).padding(.horizontal, px(14)).padding(.top, px(64)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).allowsHitTesting(false) }
            heights.padding(.horizontal, px(14)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            ways
        }
    }

    private var side: CGFloat { room.isSnug ? 110 : 190 }

    /// A phone on its side has no height for the needles between the little picture and the button under the thumb. They go to
    /// the other edge, unless the finder's buttons or a sheet of paper stand there.
    private var hasNeedlesApart: Bool { room.isShallow && !host.hasLens && host.sheet == nil }

    /// The words at the top keep clear of what hangs on both sides of them.
    private var middle: CGFloat {
        guard !room.isTall, host.isFeedWanted || !host.needles.isEmpty else { return px(460) }
        return min(px(460), max(px(250), room.width - 2 * (FloorInstruments.width(in: room, isLarge: host.board != nil) + px(26))))
    }

    // MARK: Along the edges

    private var top: some View {
        HStack(alignment: .top, spacing: px(8)) {
            MonitorButton(symbol: "pause.fill", label: "Pause") { host.leave() }.accessibilityIdentifier("back").comesLast()
            // As much on this side as on the other one, or the words move over whatever hangs under this one.
            if host.canLook, !room.isTall { MonitorButton(symbol: "pause.fill", label: "Pause") {}.hidden() }
            Spacer(minLength: 0)
            VStack(spacing: px(6)) {
                if host.isRolling { RecordLamp().transition(.opacity) }
                // On a small glass the words of somebody take the place of the title, or the two of them would lie on the picture.
                if !host.title.isEmpty, !(host.isAtAFace && room.isShallow && host.caption != nil) { TaskTitle(host: host).transition(.move(edge: .top).combined(with: .opacity)) }
                if host.isAtAFace, room.isShallow, let caption = host.caption {
                    Subtitle(caption: caption, isMine: false).id(caption).transition(.opacity)
                } else if !host.hint.isEmpty {
                    Text(host.hint).font(.label(13.5)).multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.92)).fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, px(12)).padding(.vertical, px(5)).background(.black.opacity(0.45), in: .rect(cornerRadius: px(8))).transition(.opacity).accessibilityIdentifier("floorHint")
                }
            }
            .frame(maxWidth: middle).reads()
            Spacer(minLength: 0)
            if host.canLook { MonitorButton(symbol: host.isPhotograph ? "photo.fill" : "viewfinder", label: host.isPhotograph ? "The photograph of the last take" : "What the film camera sees", isOn: host.isInFinder) { host.take(.finder) }.transition(.opacity).accessibilityIdentifier("finder") }
            MonitorButton(symbol: "figure.wave", label: "Do something with your hands", isOn: host.request == .gestures) { host.take(.gestures) }.accessibilityIdentifier("gestures")
        }
        .padding(.horizontal, px(14)).animation(.snappy(duration: 0.3), value: host.title).animation(.easeOut(duration: 0.25), value: host.hint)
    }

    /// Every way to do what is open on the desk, at the edge and clear of the desk itself and of the words above it.
    @ViewBuilder private var ways: some View {
        if let board = host.board, let station = board.open, board.card == nil, host.choices.isEmpty, InsideDesk.isAside(in: room) {
            Scrolled { WaysPanel(host: host, board: board, station: station, isAside: true) }.reads().frame(width: WaysPanel.width)
                .padding(.leading, px(14)).padding(.top, px(64)).padding(.bottom, px(214)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).transition(.move(edge: .leading).combined(with: .opacity))
        }
    }

    @ViewBuilder private var heights: some View { if host.hasLens { FinderHeights(host: host).transition(.opacity) } }

    /// What a press would do here. With a finder before the eye there is a second one, for whoever has enough pictures.
    @ViewBuilder private var action: some View {
        if host.hasLanded {
            HStack(alignment: .bottom, spacing: px(14)) {
                if host.hasLens, let i = host.choices.firstIndex(where: { $0.id == "done" }) {
                    RoundAction(symbol: "checkmark", text: host.choices[i].title.said, isMain: false) { host.choose(i) }.accessibilityIdentifier("answer.done")
                }
                if let prompt = host.prompt, host.choices.isEmpty || host.hasLens || host.hasTools {
                    RoundAction(symbol: Self.symbol(for: prompt), text: "\(prompt.verb.said) \(prompt.name.said)", isMain: true, key: host.hands.isOnPad ? "A" : host.hands.hasNames ? "E" : nil) { host.act(.use); Haptics.click() }.transition(.scale.combined(with: .opacity)).accessibilityIdentifier("use")
                }
            }
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    static func symbol(for prompt: FloorPrompt) -> String {
        switch prompt.id.split(separator: ".").first.map(String.init) ?? "" {
        case "talk", "direct": "bubble.left.fill"
        case "say", "call": "megaphone.fill"
        case "sit", "take": "chair.fill"
        case "stand": "figure.stand"
        case "finder": "viewfinder"
        case "breaker": "lightbulb.max.fill"
        case "bell": "bell.fill"
        case "mirror": "person.crop.square.fill"
        case "door": "door.left.hand.open"
        case "here": "mappin.and.ellipse"
        case "cut": "scissors"
        case "camera": "video.fill"
        case "show": "questionmark.bubble.fill"
        case "up": "arrow.up.square.fill"
        case "clap": "hands.clap.fill"
        case "pole", "wire": "mic.fill"
        case "place": prompt.id == "place.leave" ? "arrow.uturn.backward" : "viewfinder"
        case "mind": "brain.head.profile"
        case "desk": "lightbulb.fill"
        case "lamp": prompt.id == "lamp.done" ? "checkmark" : prompt.id == "lamp.put" ? "arrow.down.to.line" : "hand.raised.fill"
        case "photo": "photo.on.rectangle.angled"
        case "tape": "ruler.fill"
        case "match": prompt.id == "match.down" ? "arrow.down.to.line" : "hand.raised.fill"
        case "fix": prompt.id == "fix.down" ? "arrow.down.to.line" : "hand.raised.fill"
        case "run": prompt.id.hasPrefix("run.give") ? "hand.point.right.fill" : prompt.id == "run.back" ? "arrow.down.to.line" : prompt.id.hasPrefix("run.serve") ? "cup.and.saucer.fill" : "hand.raised.fill"
        default: "hand.raised.fill"
        }
    }

    @ViewBuilder private var sheet: some View {
        if let sheet = host.sheet { TakePaper(verdict: sheet, name: host.name(of: sheet.by)).transition(.move(edge: .leading).combined(with: .opacity)) }
    }

    // MARK: For tours

    fileprivate func until(_ isTrue: () -> Bool) async { for _ in 0 ..< 240 where !isTrue() && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(250)) } }

    /// One job from the call sheet to the card at the end, with a picture of everything that is new on the way.
    private func demonstrate(_ guide: (String) async -> Void) async {
        await guide("call")
        let task = FloorTask.named(LaunchPlan.current.bot ?? "set.act") ?? FloorTask.all[0], name = task.id.replacingOccurrences(of: "set.", with: "")
        host.job = task
        try? await Task.sleep(for: .milliseconds(400))
        await guide("\(name)-chosen")
        host.bot = FloorBot(task: task.id, part: "a", takes: 1, watches: task.id == "set.act")
        walkIn()
        var seen: Set<String> = [], count = 0
        func once(_ key: String, if isTrue: Bool, _ label: String? = nil) async {
            guard isTrue, seen.insert(key).inserted else { return }
            count += 1
            await guide("\(name)-\(String(format: "%02d", count))-\(label ?? key)")
        }
        for _ in 0 ..< 2400 {
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            await once("hall", if: true)
            await once("landed", if: host.hasLanded)
            await once("title.\(host.title)", if: host.hasLanded && !host.title.isEmpty && host.request == nil, "title")
            await once("talk", if: host.isTalking && !host.choices.isEmpty)
            await once("line", if: host.line != nil && host.silence != nil)
            await once("rolling", if: host.isRolling && host.title.isEmpty && host.caption != nil)
            await once("choices", if: !host.choices.isEmpty && host.task != nil && !host.hasLens && host.line == nil)
            await once("tool.\(host.title).\(host.choices.first { $0.isOn }?.id ?? "")", if: host.hasTools && host.isInFinder, "tool")
            await once("said.\(host.hint)", if: host.hasTools && host.isRolling && !host.hint.isEmpty, "said")
            await once("sheet", if: host.sheet != nil && host.request == nil)
            // The monitor takes its own picture, and then everybody goes back.
            if host.request == .screening, seen.insert("dailies").inserted {
                await until { host.hasScreened || host.request != .screening }
                host.closeRequest()
            }
            guard host.request == .wrap else { continue }
            try? await Task.sleep(for: .seconds(2))
            await guide("\(name)-wrap")
            host.stay()
            try? await Task.sleep(for: .seconds(1))
            await guide("after")
            return
        }
        await guide("after")
    }
}

private extension FloorScreen {
    /// A scene from inside: a few steps in it, every station of the desk once, the film beside it, and then a machine that does what
    /// the director asks for, up to the card at the end.
    func demonstrateInside(_ guide: (String) async -> Void) async {
        func rest(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        await guide("01-call")
        guard host.isReady else { await guide("after"); return }
        walkIn()
        await rest(0.8)
        await guide("02-hall")
        await until { host.board != nil }
        await rest(1.6)
        await guide("03-landed")
        // Half a step to the side, as somebody does who wants to see better.
        host.hands.stick = SIMD2(0.7, 0.5)
        await rest(0.5)
        host.hands.stick = .zero
        await rest(0.8)
        await guide("04-walked")
        for (i, station) in (host.board?.stations ?? []).enumerated() {
            host.pick("station.\(station.rawValue)")
            await rest(0.6)
            guard !Task.isCancelled, let ways = host.board?.ways, ways.count > 1 else { continue }
            // The second one of each, and by night whatever looks best then.
            let way = ways.first { ["low", "below", "wide", "vertigo", "night", "dusk", "bigger", "listener"].contains($0.way) } ?? ways[ways.count - 1]
            host.pick("way.\(way.id)")
            await rest(1.4)
            await guide("05-\(i + 1)-\(station.rawValue)-\(way.way)")
            if i == 0 {
                host.pick("compare")
                await rest(0.8)
                await guide("06-compared")
                host.pick("compare")
                if ways.contains(where: { $0.way == "hand" }) {
                    host.pick("way.light.hand")
                    host.hands.stick = SIMD2(0.35, 0.9)
                    await rest(1.3)
                    host.hands.stick = .zero
                    await rest(0.9)
                    await guide("06-in-hand")
                }
            }
            if station != .hour { host.pick("way.\(station.rawValue).film") }
        }
        host.pick("close")
        // One way of one's own, seen as large as the glass, and taken home.
        host.pick("way.camera.low")
        host.pick("close")
        await rest(0.5)
        host.layBeside()
        await rest(2.5)
        await guide("06-beside")
        host.closeRequest()
        host.take(.finder)
        await rest(0.8)
        await guide("07-finder")
        host.keep()
        await until { if case .done = host.keeping { true } else { false } }
        await rest(0.5)
        await guide("08-kept")
        host.take(.finder)
        host.request = .pause
        await rest(0.6)
        await guide("08-pause")
        host.closeRequest()
        host.pick("reset")
        guard host.scene.id == ScriptScene.onSet.first?.id || LaunchPlan.current.floor != nil else { await guide("after"); return }
        host.bot = FloorBot(task: FloorTask.inside.id)
        var seen: Set<String> = []
        for _ in 0 ..< 1600 {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            if host.request == .wrap { break }
            guard let board = host.board else { continue }
            let key = board.isVisiting ? "10-visit-\(board.found)" : !host.title.isEmpty && board.wish != nil && host.caption != nil ? "09-wish-\(board.wish ?? 0)" : ""
            if !key.isEmpty, seen.insert(key).inserted {
                await rest(1.2 / Double(host.haste))
                await guide(key)
            }
        }
        await rest(1.5)
        await guide("11-wrap")
        await guide("after")
    }
}

/// What there is to do now. While the place for it is somewhere else, the words are a button that leads there.
private struct TaskTitle: View {
    var host: FloorHost

    var body: some View {
        Group {
            if host.canFollow { Button { host.follow(); Haptics.click() } label: { words }.buttonStyle(Press()).accessibilityHint(say("Walk there")) } else { words }
        }
        .accessibilityIdentifier("floorTitle")
    }

    private var words: some View {
        HStack(spacing: px(8)) {
            Text(host.title).font(.label(16)).lineLimit(2).multilineTextAlignment(.center)
            if host.canFollow { Image(systemName: "figure.walk").font(.symbol(14, .semibold)).foregroundStyle(Theme.lamp).accessibilityHidden(true) }
        }
        .padding(.horizontal, px(16)).padding(.vertical, px(9)).background(.black.opacity(0.55), in: .capsule).overlay(Capsule().stroke(host.canFollow ? Theme.lamp.opacity(0.75) : Theme.line)).contentShape(.capsule)
    }
}

/// A round button under the right thumb, with what it does written below it.
private struct RoundAction: View {
    var symbol: String
    var text: String
    var isMain: Bool
    /// The key that does the same, where there are keys.
    var key: String?
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: px(5)) {
                Image(systemName: symbol).font(.symbol(isMain ? 24 : 19, .semibold)).foregroundStyle(isMain ? Theme.black : .white).frame(width: px(isMain ? 66 : 54), height: px(isMain ? 66 : 54))
                    .background(isMain ? AnyShapeStyle(.white) : AnyShapeStyle(Theme.key), in: .circle).overlay(Circle().stroke(.white.opacity(isMain ? 0 : 0.35), lineWidth: 1))
                    .overlay(alignment: .topTrailing) {
                        if let key { Text(verbatim: key).font(.gear(13)).foregroundStyle(.white).frame(width: px(21), height: px(21)).background(Theme.black, in: .rect(cornerRadius: px(5))).overlay(RoundedRectangle(cornerRadius: px(5)).stroke(.white.opacity(0.7), lineWidth: 1)).offset(x: px(3), y: -px(3)).accessibilityHidden(true) }
                    }
                Text(text).font(.label(14)).multilineTextAlignment(.center).lineLimit(3).shadow(color: .black, radius: 3).frame(width: px(112)).fixedSize(horizontal: false, vertical: true).reads()
            }
            .contentShape(.rect)
        }
        .buttonStyle(Press(shape: .circle))
    }
}
