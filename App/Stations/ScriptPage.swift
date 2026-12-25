import StageModel
import StudioCore
import SwiftUI
import Wording

/// First names of the people in a scene, by part.
extension SceneWork {
    var names: [String: String] { Dictionary(uniqueKeysWithValues: state.actors.map { ($0.id, CastMember.named($0.cast).firstName) }) }
}

/// The page as a director reads it: the words, the verb that goes with them, and down the margin a line that leans towards
/// whoever has the upper hand.
struct ScriptPage: View {
    var script: ScriptScene
    var reading: Reading
    var names: [String: String]
    /// The beat a note is being written for. Nil closes the note.
    @Binding var beat: Int?
    var isEditable = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: px(3)) {
                    Text(script.heading.said).font(.script(12, bold: true))
                    Text(script.action.said).font(.script(11))
                }
                .fixedSize(horizontal: false, vertical: true).padding(.bottom, px(8))
                if names.count > 1 {
                    HStack(spacing: px(8)) {
                        HStack {
                            Text(String((names["b"] ?? "B").prefix(1))).foregroundStyle(Self.blue)
                            Spacer(minLength: 0)
                            Text(String((names["a"] ?? "A").prefix(1))).foregroundStyle(Self.red)
                        }
                        .keepsItsSides().frame(width: px(48))
                        Text(say("Who has the upper hand")).opacity(0.6)
                    }
                    .font(.label(11)).padding(.bottom, px(3)).accessibilityHidden(true)
                }
                ForEach(script.beats.indices, id: \.self) { i in row(i) }
            }
            .foregroundStyle(Theme.ink).padding(px(11))
        }
        .scrollIndicators(.never).reads()
        .background(Theme.paper(.direction), in: .rect(cornerRadius: px(3)))
    }

    static let red = Color(red: 0.70, green: 0.20, blue: 0.12), blue = Color(red: 0.12, green: 0.32, blue: 0.58)

    @ViewBuilder private func row(_ i: Int) -> some View {
        let note = reading[i], item = script.beats[i]
        Button { beat = i; Haptics.click() } label: {
            HStack(alignment: .center, spacing: px(8)) {
                if names.count > 1 { Balance(values: leads, index: i, part: item.part, isSpoken: isSpoken(i)).frame(width: px(48)) }
                switch item.kind {
                case let .line(text):
                    VStack(alignment: .leading, spacing: px(1)) {
                        Text((names[item.part] ?? item.part).uppercased()).font(.script(10, bold: true)).opacity(0.7)
                        Text(text.said).font(.script(13)).strikethrough(note.isCut).opacity(note.isCut ? 0.4 : 1).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        if note.hold > 0, !note.isCut { Text(say("(silence)")).font(.script(11)).opacity(0.7) }
                    }
                    Spacer(minLength: 0)
                    Text(note.isCut ? say("A look") : script.verb(i, in: reading).verb.said).font(.label(13)).lineLimit(1).fixedSize().padding(.horizontal, px(8)).frame(minHeight: px(26))
                        .foregroundStyle(note.isEmpty ? Theme.ink.opacity(0.75) : .white).background(note.isEmpty ? Theme.ink.opacity(0.1) : Theme.ink, in: .rect(cornerRadius: px(4)))
                case .pause:
                    Text(note.isCut ? say("(no pause)") : note.hold > 0 ? say("(a long pause)") : say("(a pause)")).font(.script(12)).opacity(note.isCut ? 0.45 : 0.75)
                    Spacer(minLength: 0)
                case .walk, .lookAway:
                    Text(item.kind == .lookAway ? say("(looks away)") : say("(\(names[item.part] ?? "") walks)")).font(.script(12)).opacity(0.75)
                    Spacer(minLength: 0)
                }
            }
            .padding(.vertical, px(5)).frame(minHeight: px(isDirectable(i) ? 44 : 26)).contentShape(.rect)
        }
        .buttonStyle(Press()).disabled(!isEditable || !isDirectable(i))
        .accessibilityElement(children: .ignore).accessibilityLabel(spoken(i)).accessibilityAddTraits(.isButton).accessibilityIdentifier("beat.\(i)")
    }

    private func isSpoken(_ i: Int) -> Bool { if case .line = script.beats[i].kind { !reading[i].isCut } else { false } }

    private func isDirectable(_ i: Int) -> Bool {
        switch script.beats[i].kind {
        case .line, .pause: true
        case .walk, .lookAway: false
        }
    }

    private func spoken(_ i: Int) -> String {
        let item = script.beats[i], name = names[item.part] ?? item.part, note = reading[i]
        switch item.kind {
        case let .line(text): return note.isCut ? say("\(name), a look in place of: \(text)") : note.hold > 0 ? say("\(name): \(text) Played: \(script.verb(i, in: reading).direction) Then a silence.") : say("\(name): \(text) Played: \(script.verb(i, in: reading).direction)")
        case .pause: return note.isCut ? say("No pause") : note.hold > 0 ? say("A long pause") : say("A pause")
        case .walk: return say("\(name) walks")
        case .lookAway: return say("\(name) looks away")
        }
    }

    /// Who leads at every beat: 1 is all A, −1 is all B. Beats without words take the middle of what lies around them.
    private var leads: [Double] {
        let known = script.beats.indices.map { i -> Double? in isSpoken(i) ? script.verb(i, in: reading).push * (script.beats[i].part == "a" ? 1 : -1) : nil }
        return known.indices.map { i in
            if let value = known[i] { return value }
            let before = known[..<i].last { $0 != nil } ?? nil, after = known[(i + 1)...].first { $0 != nil } ?? nil
            return ((before ?? after ?? 0) + (after ?? before ?? 0)) / 2
        }
    }

    /// One row's piece of the line in the margin.
    private struct Balance: View {
        var values: [Double]
        var index: Int
        var part: String
        var isSpoken: Bool

        var body: some View {
            Canvas { context, size in
                func x(_ v: Double) -> CGFloat { size.width * (0.5 + 0.42 * v) }
                let here = values[index], above = index > 0 ? (values[index - 1] + here) / 2 : here, below = index + 1 < values.count ? (values[index + 1] + here) / 2 : here
                context.stroke(Path { $0.move(to: CGPoint(x: size.width / 2, y: 0)); $0.addLine(to: CGPoint(x: size.width / 2, y: size.height)) }, with: .color(Theme.ink.opacity(0.22)), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
                let line = Path { p in
                    p.move(to: CGPoint(x: x(above), y: 0))
                    p.addQuadCurve(to: CGPoint(x: x(below), y: size.height), control: CGPoint(x: x(here) * 2 - (x(above) + x(below)) / 2, y: size.height / 2))
                }
                context.stroke(line, with: .color(Theme.ink.opacity(0.7)), style: StrokeStyle(lineWidth: px(1.6), lineCap: .round))
                if isSpoken {
                    let r = px(4)
                    context.fill(Path(ellipseIn: CGRect(x: x(here) - r, y: size.height / 2 - r, width: r * 2, height: r * 2)), with: .color(part == "a" ? ScriptPage.red : ScriptPage.blue))
                }
            }
            .keepsItsSides()
            .accessibilityHidden(true)
        }
    }
}

/// Where a note is written: ten things one person can do to another, from the hardest push to giving way.
struct NoteCard: View {
    @Environment(\.room) private var room
    var script: ScriptScene
    var beat: Int
    var name: String
    var current: Reading.Note
    /// The verb it has now.
    var verb: Emotion
    var price: String?
    var give: (Reading.Note) -> Void
    var close: () -> Void
    @State private var draft = Reading.Note()

    private var isLine: Bool { if case .line = script.beats[beat].kind { true } else { false } }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea().onTapGesture(perform: close).accessibilityHidden(true)
            ScrollView {
                Paper(colour: Theme.paper(.direction)) {
                    VStack(alignment: .leading, spacing: px(12)) {
                        if case let .line(text) = script.beats[beat].kind {
                            VStack(alignment: .leading, spacing: px(2)) {
                                Text(name.said).font(.label(14)).opacity(0.65)
                                Text(text.said).font(.script(18, bold: true)).strikethrough(draft.isCut).opacity(draft.isCut ? 0.45 : 1).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                            }
                            verbs
                        } else {
                            Text(say("A pause")).font(.script(18, bold: true)).accessibilityAddTraits(.isHeader)
                        }
                        Flow(spacing: px(8)) {
                            Tick(title: isLine ? say("Then keep silent") : say("Hold it longer"), isOn: Binding(get: { draft.hold > 0 }, set: { draft.hold = $0 ? Reading.silence : 0; if $0 { draft.isCut = false } }))
                            Tick(title: isLine ? say("No words, only the look") : say("No pause at all"), isOn: Binding(get: { draft.isCut }, set: { draft.isCut = $0; if $0 { draft.hold = 0 } }))
                        }
                        HStack(spacing: px(14)) {
                            Button { give(draft) } label: {
                                Text(price.map { say("Give the note, \($0)") } ?? say("Give the note")).font(.label(17)).foregroundStyle(.white).padding(.horizontal, px(20)).frame(minHeight: px(46)).background(Theme.ink, in: .rect(cornerRadius: px(4)))
                            }
                            .buttonStyle(Press()).disabled(draft == current).accessibilityIdentifier("giveNote")
                            Button(say("Leave it"), action: close).font(.label(16)).buttonStyle(Press()).frame(minHeight: px(46)).accessibilityIdentifier("leaveNote")
                        }
                    }
                }
                .frame(maxWidth: px(600)).padding(px(16)).frame(maxWidth: .infinity, minHeight: room.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .onAppear { draft = current }
        .transition(.opacity)
    }

    private var verbs: some View {
        VStack(alignment: .leading, spacing: px(5)) {
            VerbGrid(chosen: draft.isCut ? nil : draft.verb ?? verb) { draft.verb = $0; draft.isCut = false }
            Text(draft.isCut ? say("They say nothing. The face does it.") : quoted((draft.verb ?? verb).direction.said)).font(.script(14)).opacity(0.8)
        }
    }

    private struct Tick: View {
        var title: String
        @Binding var isOn: Bool
        var body: some View {
            Button { isOn.toggle(); Haptics.click() } label: {
                HStack(spacing: px(7)) {
                    Image(systemName: isOn ? "checkmark.square.fill" : "square").font(.symbol(17))
                    Text(title.said).font(.label(15))
                }
                .frame(minHeight: px(44)).contentShape(.rect)
            }
            .buttonStyle(Press()).accessibilityAddTraits(isOn ? [.isToggle, .isSelected] : .isToggle).accessibilityIdentifier("tick.\(title)")
        }
    }
}

/// Ten things that one person can do to another with a line.
struct VerbGrid: View {
    @Environment(\.room) private var room
    var chosen: Emotion?
    var choose: (Emotion) -> Void

    private static let verbs = Emotion.allCases.sorted { $0.push > $1.push }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: px(6)), count: room.isNarrow ? 2 : 5), spacing: px(6)) {
            ForEach(Self.verbs, id: \.self) { option in
                let isChosen = chosen == option
                Button { choose(option); Haptics.click() } label: {
                    VStack(spacing: px(2)) {
                        Text(option.verb.said).font(.label(16)).lineLimit(1).minimumScaleFactor(0.7)
                        Capsule().fill(isChosen ? .white : Theme.ink.opacity(0.5)).frame(width: px(6 + 34 * (option.push + 1) / 2), height: px(3))
                    }
                    .frame(maxWidth: .infinity, minHeight: px(44)).foregroundStyle(isChosen ? .white : Theme.ink).background(isChosen ? Theme.ink : Theme.ink.opacity(0.08), in: .rect(cornerRadius: px(4))).contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityLabel(option.direction.said).accessibilityAddTraits(isChosen ? .isSelected : []).accessibilityIdentifier("verb.\(option.rawValue)")
            }
        }
    }
}

/// The line being spoken and the verb behind it, under the picture while a scene runs.
struct LinePrompt: View {
    var script: ScriptScene
    var reading: Reading
    var names: [String: String]
    var performance: Performance?
    var time: Double

    var body: some View {
        let now = performance?.lines.last { $0.line.time - 0.3 <= time && time <= $0.line.time + $0.line.duration + 0.5 }
        HStack(alignment: .firstTextBaseline, spacing: px(10)) {
            if let now {
                Text(script.verb(now.line.index, in: reading).verb.said).font(.gear(17)).foregroundStyle(Theme.lamp).fixedSize()
                Text(now.line.text.said).font(.script(14)).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.8)
            } else {
                Text("…").font(.script(14)).foregroundStyle(Theme.dim)
            }
            Spacer(minLength: 0)
        }
        .reads().frame(maxWidth: .infinity, minHeight: px(40)).padding(.horizontal, px(12)).background(.black.opacity(0.6), in: .rect(cornerRadius: px(6)))
        .accessibilityElement(children: .combine)
    }
}
