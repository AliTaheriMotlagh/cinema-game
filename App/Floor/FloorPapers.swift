import GameController
import StageModel
import StudioCore
import SwiftUI
import Wording

/// What everybody finds in their letterbox the evening before: the scene, the people, and what to do there.
struct CallSheet: View {
    @Environment(Game.self) private var game
    @Environment(\.room) private var room
    var host: FloorHost
    var walkIn: () -> Void

    /// Room for the paper and the jobs side by side.
    private var isWide: Bool { !room.isTall && room.width > px(680) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Until the studio stands there is nothing to see, and after that it waits behind the paper.
            Theme.black.opacity(host.isReady ? 0.42 : 1).ignoresSafeArea().animation(.easeOut(duration: 1.2), value: host.isReady)
            if isWide { sideBySide } else { oneBelowTheOther }
            BackButton(symbol: "xmark").inCorner()
        }
    }

    /// The paper on one side, the jobs and the door on the other. What is too long scrolls by itself, so nothing lies on anything.
    private var sideBySide: some View {
        HStack(alignment: .center, spacing: px(22)) {
            Scrolled { Paper(colour: Theme.paper(.direction)) { page } }.frame(maxWidth: px(540)).readByRemote()
            VStack(alignment: .leading, spacing: px(10)) {
                if host.isSent { Scrolled { way } } else {
                    question
                    Scrolled { jobs }
                }
                start.frame(maxWidth: .infinity)
            }
            .frame(maxWidth: px(420)).remoteRegion(fills: false)
        }
        .padding(.vertical, px(room.isShallow ? 14 : 30)).padding(.trailing, px(18)).padding(.leading, px(room.isShallow ? 46 : 18)).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var oneBelowTheOther: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(spacing: px(18)) {
                    Paper(colour: Theme.paper(.direction)) { page }.readByRemote()
                    if host.isSent { way } else {
                        VStack(alignment: .leading, spacing: px(8)) {
                            question
                            jobs
                        }
                        .remoteRegion(fills: false)
                    }
                }
                .frame(maxWidth: px(540)).padding(.top, px(64)).padding(.bottom, px(96)).padding(.horizontal, px(18)).frame(maxWidth: .infinity, minHeight: room.height)
            }
            .scrollIndicators(.never)
            // Always in sight, however long the paper is.
            start.padding(.top, px(30)).padding(.bottom, px(16)).frame(maxWidth: .infinity)
                .background { LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false) }.remoteRegion()
        }
    }

    @ViewBuilder private var start: some View {
        if let problem = host.problem {
            Text(problem).font(.label(15)).foregroundStyle(Theme.record).multilineTextAlignment(.center)
        } else if host.isReady {
            ActionButton(title: "Walk in", symbol: "door.left.hand.open", action: walkIn).accessibilityIdentifier("walkIn")
        } else { Working(text: "The studio is being lit") }
    }

    private var page: some View {
        let shown = host.scene
        return VStack(alignment: .leading, spacing: px(12)) {
            HStack(alignment: .firstTextBaseline) {
                Text(say("Call sheet")).font(.title(26)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: px(12))
                Text(host.story.title.said).font(.label(15)).opacity(0.7).lineLimit(1)
            }
            Rectangle().fill(Theme.ink.opacity(0.35)).frame(height: 1)
            Text(shown.heading.said).font(.script(17, bold: true))
            Text(shown.action.said).font(.script(15)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: px(190)), spacing: px(18), alignment: .leading)], alignment: .leading, spacing: px(5)) {
                ForEach(shown.marks.keys.sorted(), id: \.self) { part in
                    let name = host.story.character(part).said
                    row(name, Self.rest(host.story.parts[part]?.said ?? "", after: name))
                }
            }
            if isWide, !room.isShallow {
                Rectangle().fill(Theme.ink.opacity(0.2)).frame(height: 1)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: px(190)), spacing: px(18), alignment: .leading)], alignment: .leading, spacing: px(5)) {
                    ForEach(CrewMember.all) { member in row(member.name.said, member.job.said) }
                }
            }
            if !host.isSent { Text(say("Your call: now. Nora meets you at the door.")).font(.script(14, bold: true)).padding(.top, px(2)) }
        }
    }

    /// What a list of characters says behind the name, because the name stands there already.
    private static func rest(_ note: String, after name: String) -> String { note.hasPrefix(name) ? String(note.dropFirst(name.count).drop { !$0.isLetter && !$0.isNumber }) : note }

    private func row(_ name: String, _ job: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: px(6)) {
            Text(name).font(.label(14))
            Text(job).font(.script(12)).opacity(0.7).lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: What to do there

    /// Whoever was sent into a scene needs no list of jobs. They want to know how it goes, and it goes in three steps.
    private var way: some View {
        VStack(alignment: .leading, spacing: px(14)) {
            Text(say("You are inside the film")).font(.title(22)).shadow(color: .black, radius: 4).accessibilityAddTraits(.isHeader)
            step("bubble.left.fill", "Frank says what people should feel.")
            step("slider.horizontal.3", "You change the light, the camera or the colours, and see at once what that does.")
            step("eye.fill", "You show it to Frank. That is all.")
        }
        .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .contain).accessibilityIdentifier("way")
    }

    private func step(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: px(13)) {
            Image(systemName: symbol).font(.symbol(17, .semibold)).foregroundStyle(Theme.ink).frame(width: px(40), height: px(40)).background(Theme.lamp, in: .circle).accessibilityHidden(true)
            Text(text.said).font(.label(16)).shadow(color: .black, radius: 3).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var question: some View { Text(say("What do you do today?")).font(.title(22)).shadow(color: .black, radius: 4).accessibilityAddTraits(.isHeader) }

    private var jobs: some View {
        VStack(alignment: .leading, spacing: px(8)) {
            // Whoever comes for a real film wants to be in it first, and to look round afterwards.
            let all = FloorTask.offered(in: host.story), isReal = host.story.source != nil
            if isReal { row(all[0]) }
            JobRow(symbol: "figure.walk", title: "Look round", note: "Talk to whoever you like. Everybody has work for you.", colour: .white, stars: nil, isOn: host.job == nil) { host.job = nil }.accessibilityIdentifier("job.look")
            ForEach(isReal ? Array(all.dropFirst()) : all) { row($0) }
        }
    }

    private func row(_ task: FloorTask) -> some View {
        let isOut = task.needsBothHands && !Self.hasBothHands
        return JobRow(symbol: task.symbol, title: task.title, note: isOut ? "This one needs a game controller." : task.note, colour: Theme.paper(Role.named(task.role).department), stars: game.progress.stars("\(task.id).\(host.scene.id)"), isOn: host.job == task) { host.job = task }
            .disabled(isOut).accessibilityIdentifier("job.\(task.id)")
    }

    /// A thumb for the feet and one for the eyes. The remote of a television has one for both.
    static var hasBothHands: Bool { Device.canPoint || GCController.controllers().contains { $0.extendedGamepad != nil } }
}

/// One job that somebody has to give.
struct JobRow: View {
    var symbol: String
    var title: String
    var note: String
    var colour: Color
    var stars: Int?
    var isOn: Bool
    var action: () -> Void

    var body: some View {
        Button { action(); Haptics.click() } label: {
            HStack(spacing: px(12)) {
                Image(systemName: symbol).font(.symbol(17, .semibold)).foregroundStyle(Theme.ink).frame(width: px(40), height: px(40)).background(colour, in: .rect(cornerRadius: px(5)))
                VStack(alignment: .leading, spacing: 0) {
                    Text(title.said).font(.label(17)).lineLimit(1).minimumScaleFactor(0.8)
                    Text(note.said).font(.label(12.5)).opacity(0.7).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: px(6))
                if let stars { Stars(count: stars) }
            }
            .foregroundStyle(isOn ? Theme.black : .white).padding(.horizontal, px(9)).padding(.vertical, px(7)).frame(maxWidth: .infinity, minHeight: px(56)).background(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(Theme.key), in: .rect(cornerRadius: px(7)))
            .overlay(RoundedRectangle(cornerRadius: px(7)).stroke(isOn ? .clear : Theme.line)).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityElement(children: .combine).accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}

/// Things to do with the hands and the whole body while nobody needs anything.
struct GesturePalette: View {
    var host: FloorHost

    struct Gesture: Identifiable {
        var id: String
        var name: String
        var symbol: String
    }

    static let all = [
        Gesture(id: "wave_01", name: "Wave", symbol: "hand.wave.fill"), Gesture(id: "claphands_01", name: "Applaud", symbol: "hands.clap.fill"), Gesture(id: "cheer_01", name: "Cheer", symbol: "party.popper.fill"),
        Gesture(id: "gestic_laugh_loud_01", name: "Laugh", symbol: "face.smiling.inverse"), Gesture(id: "idle_stretch_arms_01", name: "Stretch", symbol: "figure.flexibility"), Gesture(id: "dancing_cool_01", name: "Dance", symbol: "music.note"),
        Gesture(id: "gestic_thoughtful_01", name: "Think", symbol: "brain.head.profile"), Gesture(id: "idle_yawn_01", name: "Yawn", symbol: "zzz"),
    ]

    var body: some View {
        VStack(spacing: px(10)) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: px(92)), spacing: px(8))], spacing: px(8)) {
                ForEach(Self.all) { gesture in
                    Button { host.wave(gesture.id); Haptics.click() } label: {
                        VStack(spacing: px(6)) {
                            Image(systemName: gesture.symbol).font(.symbol(22)).frame(height: px(26))
                            Text(gesture.name.said).font(.label(13)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: px(72)).background(.white.opacity(0.1), in: .rect(cornerRadius: px(8))).contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityIdentifier("gesture.\(gesture.id)")
                }
            }
        }
        .monitorPanel(14).frame(maxWidth: px(430))
    }
}

/// The mirror of the make-up room: whose body the player has today.
struct FloorMirror: View {
    @Environment(Game.self) private var game
    @Environment(\.room) private var room
    var host: FloorHost
    @State private var faces: [String: CGImage] = [:]

    var body: some View {
        ZStack(alignment: .topLeading) {
            Theme.black.opacity(0.82).ignoresSafeArea()
            ScrollView {
                VStack(spacing: px(18)) {
                    Text(say("Who are you today?")).font(.title(28)).accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: px(140), maximum: px(190)), spacing: px(14))], spacing: px(14)) {
                        ForEach(CastMember.all) { member in
                            let isOn = host.cast == member.id
                            Button { Task { await host.become(member.id) }; Haptics.thump() } label: {
                                VStack(spacing: px(7)) {
                                    ZStack {
                                        Color.white.opacity(0.06)
                                        if let face = faces[member.id] { Image(decorative: face, scale: 1).resizable().scaledToFill() }
                                    }
                                    .aspectRatio(1.15, contentMode: .fit).clipShape(.rect(cornerRadius: px(6)))
                                    .overlay(RoundedRectangle(cornerRadius: px(6)).stroke(isOn ? Theme.lamp : Theme.line, lineWidth: isOn ? px(3) : 1))
                                    Text(member.firstName.said).font(.label(16)).foregroundStyle(isOn ? Theme.lamp : .white)
                                }
                                .contentShape(.rect)
                            }
                            .buttonStyle(Press()).accessibilityAddTraits(isOn ? .isSelected : []).accessibilityIdentifier("body.\(member.id)")
                        }
                    }
                    .frame(maxWidth: px(760))
                }
                .reads().padding(.vertical, px(28)).padding(.horizontal, px(22)).frame(maxWidth: .infinity, minHeight: room.height)
            }
            .scrollIndicators(.never)
            MonitorButton(symbol: "xmark", label: "Back to the set") { host.closeRequest() }.accessibilityIdentifier("closeMirror").inCorner()
        }
        .task { for member in CastMember.all where faces[member.id] == nil { faces[member.id] = game.headshot(member); await Task.yield() } }
    }
}

/// What came of a take, as whoever gave the job writes it down.
struct TakePaper: View {
    var verdict: FloorVerdict
    var name: String
    /// Larger where nothing else is on the glass.
    var scale: CGFloat = 1
    static var width: CGFloat { px(290) }

    private func big(_ size: CGFloat) -> CGFloat { px(size * scale) }

    var body: some View {
        VStack(alignment: .leading, spacing: big(7)) {
            HStack(alignment: .firstTextBaseline) {
                Text(numeral(verdict.score)).font(.gear(34 * scale))
                Spacer(minLength: big(10))
                HStack(spacing: big(3)) { ForEach(0 ..< 3, id: \.self) { i in Image(systemName: i < Scoring.stars(verdict.score) ? "star.fill" : "star").font(.symbol(14 * scale)) } }
            }
            ForEach(verdict.parts) { part in
                VStack(alignment: .leading, spacing: big(2)) {
                    let name = Text(part.name.said).font(.label(13.5 * scale)), note = Text(part.note.said).font(.script(11.5 * scale))
                    // A long remark gets a line of its own.
                    ViewThatFits(in: .horizontal) {
                        HStack { name; Spacer(minLength: big(8)); note.opacity(0.8) }.lineLimit(1)
                        VStack(alignment: .leading, spacing: 0) { name; note.opacity(0.8) }.fixedSize(horizontal: false, vertical: true)
                    }
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.ink.opacity(0.13))
                            Capsule().fill(part.share >= 0.75 ? Color(red: 0.2, green: 0.5, blue: 0.27) : part.share >= 0.45 ? Color(red: 0.72, green: 0.47, blue: 0.08) : Color(red: 0.7, green: 0.16, blue: 0.13)).frame(width: max(px(4), g.size.width * part.share))
                        }
                    }
                    .frame(height: big(4))
                }
            }
            Text(quoted(verdict.remark.said)).font(.script(13.5 * scale)).fixedSize(horizontal: false, vertical: true).padding(.top, big(2))
            Text(name).font(.label(11.5 * scale)).opacity(0.7)
        }
        .foregroundStyle(Theme.ink).padding(big(14)).frame(width: Self.width * scale, alignment: .leading)
        .background(Theme.paper(.cast), in: .rect(cornerRadius: px(3))).shadow(color: .black.opacity(0.55), radius: 14, y: 6)
        .reads().accessibilityElement(children: .combine).accessibilityIdentifier("sheet")
    }
}
