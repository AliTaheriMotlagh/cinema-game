import FilmScience
import StageModel
import StudioCore
import SwiftUI
import Wording

/// The front page of a film that the player brought along: what it is, who is in it, and its scenes in order.
struct ScriptScreen: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    var id: UUID
    @State private var draft: Story
    /// Nil when everything that was written is kept.
    @State private var saving: Task<Void, Never>?
    @State private var casting: Letter?

    /// A character, by letter, whose face is being chosen.
    private struct Letter: Identifiable { var id: String }

    init(film: FilmProject) {
        id = film.id
        _draft = State(initialValue: film.script)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView {
                VStack(alignment: .leading, spacing: px(16)) {
                    HStack(alignment: .firstTextBaseline, spacing: px(12)) {
                        Text(say("Your script")).font(.title(28)).accessibilityAddTraits(.isHeader)
                        Text(say("about \(clock(draft.length))")).font(.gear(20)).foregroundStyle(Theme.lamp)
                    }
                    let layout = room.isNarrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: px(20))) : AnyLayout(HStackLayout(alignment: .top, spacing: px(24)))
                    layout {
                        idea.frame(maxWidth: room.isNarrow ? .infinity : px(330)).remoteRegion()
                        pages.frame(maxWidth: .infinity).remoteRegion()
                    }
                }
                .frame(maxWidth: px(980), alignment: .leading).padding(.leading, px(74)).padding(.trailing, px(20)).padding(.top, px(16)).padding(.bottom, px(40)).frame(maxWidth: .infinity)
            }
            .leavesKeyboard()
            BackButton().inCorner()
        }
        .background(Theme.black).reads()
        .overlay { if let casting { FacePicker(taken: draft.faces ?? [:], letter: casting.id, pick: { choose($0, for: casting.id) }, close: { self.casting = nil }) } }
        .animation(.easeOut(duration: 0.2), value: casting?.id)
        .onChange(of: draft) { if draft != game.film(id)?.own { keepSoon() } }
        .onChange(of: game.film(id)?.own) { _, now in if saving == nil, let now { draft = now } }
        .onDisappear { if saving != nil { keep() } }
        .onAppear { game.sound.ambience(set: nil) }
        .onChange(of: game.sheet, initial: true) { casting = game.sheet == "faces" ? Letter(id: "a") : nil }
    }

    // MARK: The idea

    private var idea: some View {
        VStack(alignment: .leading, spacing: px(12)) {
            if draft.isEmpty {
                QuietButton(title: "Show me an example", symbol: "lightbulb") { draft = .example(); keep(); Haptics.click() }.accessibilityIdentifier("example")
            }
            PaperField(title: "What is it called?", prompt: "A working title is enough", text: $draft.title, isLarge: true, name: "title")
            PaperField(title: "In one sentence", prompt: "A cellist has to sell her instrument to the man who broke it", text: $draft.logline, name: "logline")
            PaperField(title: "What is different at the end?", prompt: "She plays, and he listens for the first time", text: Binding(get: { draft.change ?? "" }, set: { draft.change = $0 }), name: "change")
            VStack(alignment: .leading, spacing: px(2)) {
                Text(say("What kind of film is it?")).font(.label(14)).foregroundStyle(Theme.dim)
                Choices(options: Tone.allCases.map { ($0, $0.name) }, selection: Binding(get: { draft.tone ?? .drama }, set: { draft.set($0) }))
            }
            VStack(alignment: .leading, spacing: px(8)) {
                Text(say("Who is in it?")).font(.label(14)).foregroundStyle(Theme.dim)
                ForEach(draft.parts.keys.sorted(), id: \.self) { person($0) }
                if draft.parts.count < Story.letters.count { QuietButton(title: "Somebody else", symbol: "plus") { draft.addPerson() }.accessibilityIdentifier("addPerson") }
            }
        }
    }

    private func person(_ letter: String) -> some View {
        HStack(spacing: px(8)) {
            Button { casting = Letter(id: letter) } label: { Face(member: .named(draft.faces?[letter] ?? "")).frame(width: px(52), height: px(52)) }
                .buttonStyle(Press()).accessibilityLabel(say("Choose a face")).accessibilityIdentifier("face.\(letter)")
            PaperField(title: nil, prompt: "Name, and who they are", text: Binding(get: { draft.parts[letter] ?? "" }, set: { draft.parts[letter] = $0 }), name: "person.\(letter)")
            if draft.parts.count > 1 {
                MonitorButton(symbol: "minus", label: "Write this person out") { draft.removePerson(letter); Haptics.click() }.accessibilityIdentifier("remove.\(letter)")
            }
        }
    }

    private func choose(_ member: String, for letter: String) {
        // Nobody can play two people, so the two swap.
        if let other = draft.faces?.first(where: { $0.value == member && $0.key != letter })?.key { draft.faces?[other] = draft.faces?[letter] }
        draft.faces?[letter] = member
        casting = nil
        Haptics.click()
    }

    // MARK: The places

    /// Real rooms and streets, to their real measures.
    private var places: some View {
        VStack(alignment: .leading, spacing: px(6)) {
            Text(say("Real places you want to film in")).font(.label(14)).foregroundStyle(Theme.dim)
            Flow(spacing: px(8)) {
                ForEach(draft.locations ?? []) { place in
                    QuietButton(title: place.name.isEmpty ? say("Your location") : place.name, symbol: "square.split.bottomrightquarter") { visit(place) }.accessibilityIdentifier("location.\(place.name)")
                }
                QuietButton(title: "Measure a place", symbol: "ruler") {
                    let place = Location.room(named: "")
                    draft.keep(place)
                    visit(place)
                }
                .accessibilityIdentifier("addLocation")
            }
        }
    }

    private func visit(_ place: Location) {
        keep()
        game.path.append(.location(id, place.key))
    }

    // MARK: The pages

    private var pages: some View {
        VStack(alignment: .leading, spacing: px(10)) {
            places
            ForEach(Array(draft.scenes.enumerated()), id: \.element.id) { i, page in
                Button { open(page.id) } label: { PageCard(number: i + 1, page: page, names: page.people.map(draft.name)) }.buttonStyle(Press()).accessibilityIdentifier("scene.\(i + 1)")
            }
            Flow(spacing: px(10)) {
                if draft.scenes.count < Story.mostScenes {
                    QuietButton(title: "Another scene", symbol: "plus") {
                        let page = draft.nextScene()
                        draft.scenes.append(page)
                        open(page.id)
                    }
                    .accessibilityIdentifier("addScene")
                }
                ActionButton(title: "Now make it", symbol: "film") { keep(); game.path = [.films, .film(id)] }.accessibilityIdentifier("makeIt")
            }
            Text(say("Every scene can be played, lit, filmed and cut as soon as it has one line. Come back and change the words whenever you like.")).font(.script(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func open(_ page: String) {
        keep()
        game.path.append(.page(id, page))
    }

    // MARK: Keeping it

    /// Not at every letter, but before anybody could lose a sentence.
    private func keepSoon() {
        saving?.cancel()
        saving = Task {
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled { keep() }
        }
    }

    private func keep() {
        saving?.cancel()
        saving = nil
        game.rewrite(id, as: draft)
    }
}

extension Story {
    /// What somebody is called: the name on the page, or their letter until they have one.
    func name(_ letter: String) -> String {
        let name = character(letter).trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? letter.uppercased() : name
    }
}

extension Game {
    func rewrite(_ id: UUID, as draft: Story) {
        guard var film = film(id), film.isOwn, film.own != draft else { return }
        for place in draft.locations ?? [] { content.add(place) }
        film.rewrite(draft) { try? self.content.manifest($0) }
        for (letter, member) in draft.faces ?? [:] where film.cast[letter] != member { film.recast(letter, as: member) }
        store(film)
    }
}

/// A line of the form, set on script paper.
struct PaperField: View {
    var title: String?
    var prompt: String
    @Binding var text: String
    var isLarge = false
    var name: String
    @FocusState private var isWriting: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: px(3)) {
            if let title { Text(title.said).font(.label(14)).foregroundStyle(Theme.dim) }
            field.focused($isWriting).lineLimit(1 ... 5).autocorrectionDisabled()
                .foregroundStyle(Theme.ink).tint(Theme.record)
                .padding(.horizontal, px(Device.canPoint ? 11 : 0)).padding(.vertical, px(Device.canPoint ? 10 : 0)).frame(maxWidth: .infinity, minHeight: px(44), alignment: .leading)
                .background(Device.canPoint ? Theme.paper(.story) : .clear, in: .rect(cornerRadius: px(3)))
                .contentShape(.rect).onTapGesture { isWriting = true }
                .accessibilityLabel((title ?? prompt).said).accessibilityIdentifier("field.\(name)")
        }
    }

    private var field: some View {
        TextField("", text: $text, prompt: Text(prompt.said).foregroundStyle(Theme.ink.opacity(0.42)), axis: .vertical).textFieldStyle(.plain).font(isLarge ? .title(21) : .script(15))
    }
}

/// One scene as it lies on the desk.
private struct PageCard: View {
    var number: Int
    var page: ScriptScene
    var names: [String]

    private var firstLine: String? {
        page.beats.lazy.compactMap { if case let .line(text) = $0.kind, !text.allSatisfy(\.isWhitespace) { text } else { nil } }.first
    }

    var body: some View {
        HStack(alignment: .top, spacing: px(14)) {
            Text(numeral(number)).font(.gear(34)).opacity(0.55).frame(width: px(30))
            VStack(alignment: .leading, spacing: px(3)) {
                Text(page.slugline).font(.script(15, bold: true)).lineLimit(2)
                Text(firstLine.map(quoted) ?? say("Nobody has said anything yet.")).font(.script(13)).opacity(firstLine == nil ? 0.5 : 0.85).lineLimit(2)
                Text(say("\(names.joined(separator: say(" and "))), about \(Int(page.length.rounded())) seconds")).font(.label(12)).opacity(0.65)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").font(.symbol(13, .semibold)).opacity(0.5).frame(maxHeight: .infinity)
        }
        .multilineTextAlignment(.leading).foregroundStyle(Theme.ink).padding(px(14)).frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.paper(.story), in: .rect(cornerRadius: px(3))).contentShape(.rect).accessibilityElement(children: .combine)
    }
}

extension ScriptScene {
    /// The first line of a page, in the language of the game: inside or outside, where, and when.
    var slugline: String {
        let name = place.flatMap { $0.allSatisfy(\.isWhitespace) ? nil : $0 } ?? Self.setName(set).said
        let isOutside = ["alley", "desert"].contains(set.setFamily)
        return switch (isOutside, hour) {
        case (true, 6 ..< 17.3): say("EXT. \(name) — DAY")
        case (true, 17.3 ..< 19): say("EXT. \(name) — DUSK")
        case (true, _): say("EXT. \(name) — NIGHT")
        case (false, 6 ..< 17.3): say("INT. \(name) — DAY")
        case (false, 17.3 ..< 19): say("INT. \(name) — DUSK")
        case (false, _): say("INT. \(name) — NIGHT")
        }
    }

    /// What a set is good for, for somebody who is looking for a place and not for a set.
    static func setName(_ set: String) -> String {
        guard !set.isMeasuredSet else { return "Your location" }
        return switch set {
        case "office": "An office"
        case "alley": "A back street"
        case "living": "A living room"
        case "desert": "Open country"
        default: "An empty stage"
        }
    }

    static let sets = ["living", "office", "alley", "desert", "stage"]
}

/// Somebody's face, small.
struct Face: View {
    @Environment(Game.self) private var game
    var member: CastMember
    @State private var picture: CGImage?

    var body: some View {
        ZStack {
            Theme.slate
            if let picture { Image(decorative: picture, scale: 1).resizable().scaledToFill() }
        }
        .clipShape(.circle).overlay(Circle().stroke(.white.opacity(0.35), lineWidth: px(1))).contentShape(.circle)
        .task(id: member.id) {
            try? await Task.sleep(for: .milliseconds(40))
            picture = game.headshot(member)
        }
    }
}

/// All the faces of the company, to choose one from.
private struct FacePicker: View {
    @Environment(\.room) private var room
    var taken: [String: String]
    var letter: String
    var pick: (String) -> Void
    var close: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea().onTapGesture(perform: close).accessibilityHidden(true)
            ScrollView {
                VStack(alignment: .leading, spacing: px(12)) {
                    HStack {
                        Text(say("Whose face do you see?")).font(.title(22)).accessibilityAddTraits(.isHeader)
                        Spacer()
                        MonitorButton(symbol: "xmark", label: "Leave it", action: close).accessibilityIdentifier("closeFaces")
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: px(96)), spacing: px(10), alignment: .top)], spacing: px(12)) {
                        ForEach(CastMember.all) { member in
                            Button { pick(member.id) } label: {
                                VStack(spacing: px(4)) {
                                    Face(member: member).frame(width: px(76), height: px(76)).overlay(Circle().stroke(taken[letter] == member.id ? Theme.lamp : .clear, lineWidth: px(3)))
                                    Text(member.firstName.said).font(.label(14))
                                    Text(say("\(member.playingAge.lowerBound) to \(member.playingAge.upperBound)")).font(.label(12)).foregroundStyle(Theme.dim)
                                }
                                .foregroundStyle(.white).frame(maxWidth: .infinity).contentShape(.rect)
                            }
                            .buttonStyle(Press()).accessibilityIdentifier("pick.\(member.id)")
                        }
                    }
                }
                .monitorPanel(18).frame(maxWidth: px(560)).padding(px(14)).frame(maxWidth: .infinity, minHeight: room.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .onLeave(perform: close)
        .transition(.opacity)
    }
}

extension View {
    /// Dragging the page puts the keyboard away, where there is one on the glass.
    func leavesKeyboard() -> some View {
        #if os(iOS)
        scrollDismissesKeyboard(.interactively)
        #else
        self
        #endif
    }
}
