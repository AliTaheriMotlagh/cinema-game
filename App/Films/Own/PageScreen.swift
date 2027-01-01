import SoundLab
import StageModel
import StudioCore
import SwiftUI
import Wording

/// One scene, written the way it will be played: where it is, who is there, and beat after beat what happens.
struct PageScreen: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    var id: UUID
    var scene: String
    @State private var draft: Story
    @State private var beat: Int?
    @State private var isNew = false
    /// Nil when everything that was written is kept.
    @State private var saving: Task<Void, Never>?
    @State private var tab = Tab.words

    private enum Tab: Hashable { case words, place }

    init(film: FilmProject, scene: String) {
        id = film.id
        self.scene = scene
        _draft = State(initialValue: film.script)
    }

    private var index: Int? { draft.scenes.firstIndex { $0.id == scene } }

    var body: some View {
        ZStack {
            Theme.black.ignoresSafeArea()
            if let index {
                VStack(spacing: px(10)) {
                    bar(index).remoteRegion()
                    if room.isNarrow {
                        Choices(options: [(Tab.words, "What happens"), (.place, "Where and who")], selection: $tab)
                        if tab == .words { words(index) } else { place(index) }
                    } else {
                        HStack(alignment: .top, spacing: px(14)) {
                            place(index).frame(width: px(room.isShallow ? 270 : 330)).remoteRegion(fills: false)
                            words(index).remoteRegion()
                        }
                    }
                }
                .padding(.horizontal, px(14)).padding(.top, px(8)).frame(maxWidth: px(1100)).frame(maxWidth: .infinity)
            }
        }
        .reads()
        .overlay {
            if let beat, let index, draft.scenes[index].beats.indices.contains(beat) {
                BeatCard(page: $draft.scenes[index], beat: beat, names: names(index), faces: draft.faces ?? [:], marks: marks(index), isNew: isNew, move: { move(index, beat, by: $0) }, erase: { erase(index, beat) }, close: { self.beat = nil }).id(beat)
            }
        }
        .animation(.easeOut(duration: 0.2), value: beat)
        .onChange(of: game.sheet, initial: true) { if game.sheet == "beat" { beat = 0 } }
        .onChange(of: draft) { if draft != game.film(id)?.own { keepSoon() } }
        .onChange(of: game.film(id)?.own) { _, now in if saving == nil, let now { draft = now } }
        .onDisappear { if saving != nil { keep() } }
        .keepsWork { if saving != nil { keep() } }
    }

    private func names(_ index: Int) -> [String: String] {
        Dictionary(uniqueKeysWithValues: draft.scenes[index].marks.keys.map { ($0, draft.character(draft.scenes[index].character($0))) })
    }

    private func marks(_ index: Int) -> [Mark] { (try? game.content.manifest(draft.scenes[index].set).marks) ?? [] }

    // MARK: The bar

    private func bar(_ index: Int) -> some View {
        HStack(spacing: px(8)) {
            BackButton()
            Text(say("Scene \(index + 1)")).font(.title(22)).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if draft.scenes.count > 1 {
                MonitorButton(symbol: "arrow.up", label: "Earlier in the film") { shift(index, by: -1) }.disabled(index == 0).accessibilityIdentifier("earlier")
                MonitorButton(symbol: "arrow.down", label: "Later in the film") { shift(index, by: 1) }.disabled(index == draft.scenes.count - 1).accessibilityIdentifier("later")
                MonitorButton(symbol: "trash", label: "Throw the scene away") { throwAway(index) }.accessibilityIdentifier("throwScene")
            }
            ActionButton(title: "See it played", symbol: "play.fill") {
                keep()
                game.sceneInHand = index
                game.path.append(.job(id, .direction))
            }
            .disabled(draft.scenes[index].isBlank).accessibilityIdentifier("seeIt")
        }
    }

    private func shift(_ index: Int, by step: Int) {
        guard draft.scenes.indices.contains(index + step) else { return }
        draft.scenes.swapAt(index, index + step)
        Haptics.click()
    }

    private func throwAway(_ index: Int) {
        draft.scenes.remove(at: index)
        keep()
        Haptics.thump()
        if !game.path.isEmpty { game.path.removeLast() }
    }

    // MARK: Where and who

    private func place(_ index: Int) -> some View {
        let page = $draft.scenes[index]
        return ScrollView {
            VStack(alignment: .leading, spacing: px(13)) {
                PaperField(title: "Where is it in your film?", prompt: "Grandmother's kitchen", text: Binding(get: { page.wrappedValue.place ?? "" }, set: { page.wrappedValue.place = $0 }), name: "place")
                row("Which set plays it?", (draft.locations ?? []).map { ($0.id, $0.name.isEmpty ? say("Your location") : $0.name) } + ScriptScene.sets.map { ($0, ScriptScene.setName($0)) }, Binding(get: { page.wrappedValue.set }, set: { set in if let manifest = try? game.content.manifest(set) { page.wrappedValue.move(to: manifest) } }))
                row("What time is it?", Hour.allCases.map { ($0, $0.name) }, Binding(get: { Hour(page.wrappedValue.hour) }, set: { page.wrappedValue.hour = $0.hour; page.wrappedValue.mood = $0.mood }))
                row("What does the light feel like?", [(AutoCrew.Mood.day, "Bright"), (.warm, "Warm"), (.night, "Dark"), (.tense, "Threatening")], page.mood)
                row("The weather", Weather.allCases.map { ($0, $0.name) }, Binding(get: { page.wrappedValue.weather ?? .dry }, set: { page.wrappedValue.weather = $0 }))
                people(index)
                PaperField(title: "What do we see?", prompt: "Two cups on the table. Only one of them is full.", text: page.action, name: "action")
                PaperField(title: "What does somebody touch?", prompt: "Two cups, a key, a letter that is torn up", text: Binding(get: { page.wrappedValue.objects ?? "" }, set: { page.wrappedValue.objects = $0 }), name: "objects")
                PaperField(title: "What has changed when it is over?", prompt: "She knows that he knows", text: Binding(get: { page.wrappedValue.aim ?? "" }, set: { page.wrappedValue.aim = $0 }), name: "aim")
            }
            .padding(.bottom, px(30))
        }
        .scrollIndicators(.never).leavesKeyboard()
    }

    private func row<Value: Hashable>(_ title: String, _ options: [(Value, String)], _ selection: Binding<Value>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title.said).font(.label(14)).foregroundStyle(Theme.dim)
            Choices(options: options, selection: selection)
        }
    }

    private func people(_ index: Int) -> some View {
        let page = draft.scenes[index], letters = draft.parts.keys.sorted(), free = marks(index).map(\.id)
        return VStack(alignment: .leading, spacing: px(13)) {
            row("Who is here?", letters.map { ($0, draft.character($0)) }, Binding(get: { page.character("a") }, set: { draft.scenes[index].cast("a", as: $0, on: free) }))
            standing(index, "a")
            clothes(index, "a")
            if letters.count > 1 {
                row("And with them?", letters.filter { $0 != page.character("a") }.map { (String?.some($0), draft.character($0)) } + [(nil, "Nobody")], Binding(get: { page.marks["b"] == nil ? nil : page.character("b") }, set: { draft.scenes[index].cast("b", as: $0, on: free) }))
                if page.marks["b"] != nil {
                    standing(index, "b")
                    clothes(index, "b")
                    row("Whose scene is it?", page.marks.keys.sorted().map { ($0, draft.character(page.character($0))) }, $draft.scenes[index].eyes)
                }
            }
        }
    }

    private func clothes(_ index: Int, _ part: String) -> some View {
        let letter = draft.scenes[index].character(part)
        return PaperField(title: say("What does \(draft.character(letter)) wear?"), prompt: "Yesterday's coat, with a button missing", text: Binding(
            get: { draft.scenes.indices.contains(index) ? draft.scenes[index].clothes?[letter] ?? "" : "" }, set: { draft.scenes[index].clothes = (draft.scenes[index].clothes ?? [:]).merging([letter: $0]) { $1 } }
        ), name: "clothes.\(part)")
    }

    /// Where somebody stands when the scene begins. Two people cannot stand on one mark.
    private func standing(_ index: Int, _ part: String) -> some View {
        let page = draft.scenes[index]
        return row(say("Where does \(draft.character(page.character(part))) begin?"), marks(index).map { ($0.id, $0.label) }, Binding(get: { page.marks[part] ?? "" }, set: { mark in
            if let other = page.marks.first(where: { $0.value == mark && $0.key != part })?.key { draft.scenes[index].marks[other] = page.marks[part] }
            draft.scenes[index].marks[part] = mark
        }))
    }

    // MARK: What happens

    private func words(_ index: Int) -> some View {
        let page = draft.scenes[index], names = names(index)
        return VStack(spacing: px(8)) {
            ScrollViewReader { paper in
                ScrollView {
                    VStack(alignment: .leading, spacing: px(4)) {
                        Text(page.slugline).font(.script(14, bold: true)).padding(.bottom, px(2))
                        if !page.action.allSatisfy(\.isWhitespace) { Text(page.action).font(.script(13)).opacity(0.8).fixedSize(horizontal: false, vertical: true).padding(.bottom, px(4)) }
                        ForEach(Array(page.beats.enumerated()), id: \.offset) { i, item in BeatRow(page: page, item: item, name: names[item.part] ?? "", marks: marks(index)) { beat = i; isNew = false }.id(i).accessibilityIdentifier("beat.\(i)") }
                    }
                    .foregroundStyle(Theme.ink).padding(px(14)).frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(Theme.paper(.story), in: .rect(cornerRadius: px(3)))
                .onChange(of: page.beats.count) { withAnimation { paper.scrollTo(page.beats.count - 1) } }
            }
            if page.beats.count < Story.mostBeats { adding(index, names: names) }
        }
        .padding(.bottom, px(8))
    }

    /// What can happen next.
    private func adding(_ index: Int, names: [String: String]) -> some View {
        RowScroll {
            HStack(spacing: px(8)) {
                ForEach(names.keys.sorted(), id: \.self) { part in
                    QuietButton(title: say("\(names[part] ?? "") says"), symbol: "text.bubble") { add(index, .init(part: part, kind: .line(""), emotion: last(index, part))) }.accessibilityIdentifier("say.\(part)")
                }
                let next = draft.scenes[index].beats.last?.part ?? "a"
                QuietButton(title: "A pause", symbol: "pause") { add(index, .init(part: next, kind: .pause(1), emotion: last(index, next))) }.accessibilityIdentifier("addPause")
                QuietButton(title: "Somebody walks", symbol: "figure.walk") { add(index, .init(part: next, kind: .walk(marks(index).last?.id ?? ""), emotion: last(index, next))) }.accessibilityIdentifier("addWalk")
                QuietButton(title: "Somebody looks away", symbol: "eye.slash") { add(index, .init(part: next, kind: .lookAway, emotion: last(index, next))) }.accessibilityIdentifier("addLook")
            }
        }
    }

    /// People stay in the mood they are in until somebody changes it.
    private func last(_ index: Int, _ part: String) -> Emotion { draft.scenes[index].beats.last { $0.part == part }?.emotion ?? .neutral }

    private func add(_ index: Int, _ new: ScriptScene.Beat) {
        // The empty line that every scene begins with is there to be used.
        if draft.scenes[index].beats.count == 1, case let .line(text) = draft.scenes[index].beats[0].kind, text.isEmpty { draft.scenes[index].beats = [new] } else { draft.scenes[index].beats.append(new) }
        isNew = true
        beat = draft.scenes[index].beats.count - 1
        Haptics.click()
    }

    private func move(_ index: Int, _ from: Int, by step: Int) {
        guard draft.scenes[index].beats.indices.contains(from + step) else { return }
        draft.scenes[index].beats.swapAt(from, from + step)
        beat = from + step
    }

    private func erase(_ index: Int, _ i: Int) {
        beat = nil
        draft.scenes[index].beats.remove(at: i)
        if draft.scenes[index].beats.isEmpty { draft.scenes[index].beats = [.init(part: "a", kind: .line(""), emotion: .neutral)] }
        Haptics.thump()
    }

    // MARK: Keeping it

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

    /// Times of day that look different.
    private enum Hour: CaseIterable, Hashable {
        case morning, noon, afternoon, dusk, night

        init(_ hour: Double) { self = hour < 6 || hour >= 19 ? .night : hour < 11 ? .morning : hour < 14 ? .noon : hour < 17.3 ? .afternoon : .dusk }

        var hour: Double {
            switch self {
            case .morning: 9
            case .noon: 12.5
            case .afternoon: 15.5
            case .dusk: 18.1
            case .night: 23
            }
        }

        var mood: AutoCrew.Mood { self == .night ? .night : self == .dusk ? .warm : .day }

        var name: String {
            switch self {
            case .morning: "Morning"
            case .noon: "Noon"
            case .afternoon: "Afternoon"
            case .dusk: "Dusk"
            case .night: "Night"
            }
        }
    }
}

/// One beat on the page.
private struct BeatRow: View {
    @Environment(Game.self) private var game
    var page: ScriptScene
    var item: ScriptScene.Beat
    var name: String
    var marks: [Mark]
    var open: () -> Void

    var body: some View {
        Button { open(); Haptics.click() } label: {
            HStack(alignment: .center, spacing: px(8)) {
                switch item.kind {
                case let .line(text):
                    VStack(alignment: .leading, spacing: px(1)) {
                        Text(name).font(.script(11, bold: true)).opacity(0.7)
                        Text(text.allSatisfy(\.isWhitespace) ? say("Tap and write the line") : text).font(.script(15)).opacity(text.allSatisfy(\.isWhitespace) ? 0.45 : 1).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if game.company.tape.has(VoiceTape.key(text, by: page.character(item.part), in: page.id)) { Image(systemName: "mic.fill").font(.symbol(12)).opacity(0.6).accessibilityLabel(say("Spoken by you")) }
                    Text(item.emotion.verb.said).font(.label(13)).lineLimit(1).fixedSize().padding(.horizontal, px(8)).frame(minHeight: px(26)).background(Theme.ink.opacity(0.1), in: .rect(cornerRadius: px(4)))
                case let .pause(seconds): direction(seconds > 1.4 ? say("(a long pause)") : say("(a pause)"))
                case let .walk(mark): direction(say("(\(name) walks: \((marks.first { $0.id == mark }?.label ?? "").said))"))
                case .lookAway: direction(say("(\(name) looks away)"))
                }
            }
            .padding(.vertical, px(5)).frame(minHeight: px(44)).contentShape(.rect)
        }
        .buttonStyle(Press())
    }

    @ViewBuilder private func direction(_ text: String) -> some View {
        Text(text).font(.script(13)).opacity(0.75)
        Spacer(minLength: 0)
    }
}

/// Where a beat is written: who, what, and what they are doing to each other with it.
private struct BeatCard: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    @Binding var page: ScriptScene
    var beat: Int
    var names: [String: String]
    /// Who plays each character, by letter.
    var faces: [String: String]
    var marks: [Mark]
    var isNew: Bool
    var move: (Int) -> Void
    var erase: () -> Void
    var close: () -> Void
    @FocusState private var isWriting: Bool

    private var item: Binding<ScriptScene.Beat> { $page.beats[beat] }

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture(perform: finish).accessibilityHidden(true)
            ScrollView {
                Paper(colour: Theme.paper(.direction)) {
                    VStack(alignment: .leading, spacing: px(12)) {
                        HStack(spacing: px(6)) {
                            if names.count > 1 { Choices(options: names.keys.sorted().map { ($0, names[$0] ?? "") }, selection: item.part) }
                            Spacer(minLength: 0)
                            MonitorButton(symbol: "arrow.up", label: "Earlier") { move(-1) }.disabled(beat == 0)
                            MonitorButton(symbol: "arrow.down", label: "Later") { move(1) }.disabled(beat == page.beats.count - 1)
                            MonitorButton(symbol: "trash", label: "Take it out", action: erase).accessibilityIdentifier("eraseBeat")
                            // Up here it stays in sight on a phone, with the keyboard open too.
                            Button(action: finish) { Text(say("Done")).font(.label(17)).lineLimit(1).fixedSize().foregroundStyle(.white).padding(.horizontal, px(16)).frame(minHeight: px(44)).background(Theme.ink, in: .rect(cornerRadius: px(4))) }.buttonStyle(Press()).accessibilityIdentifier("beatDone")
                        }
                        switch item.wrappedValue.kind {
                        case let .line(text): line(text)
                        case let .pause(seconds): Choices(options: [0.5, 1.0, 1.6, 2.4, 3.5].map { ($0, say("\($0, digits: 1) s")) }, selection: Binding(get: { [0.5, 1.0, 1.6, 2.4, 3.5].min { abs($0 - seconds) < abs($1 - seconds) } ?? 1 }, set: { item.wrappedValue.kind = .pause($0) }))
                        case let .walk(mark): Choices(options: marks.map { ($0.id, $0.label) }, selection: Binding(get: { mark }, set: { item.wrappedValue.kind = .walk($0) }))
                        case .lookAway: Text(say("(\(names[item.wrappedValue.part] ?? "") looks away)")).font(.script(16))
                        }
                    }
                }
                .frame(maxWidth: px(620)).padding(px(14)).frame(maxWidth: .infinity, minHeight: room.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .onLeave(perform: finish)
        .onAppear { if isNew, case .line = item.wrappedValue.kind { isWriting = true } }
        .transition(.opacity)
    }

    private func finish() {
        if case .rolling = game.company.tape.state { game.company.tape.cut(sound: game.sound) }
        close()
    }

    @ViewBuilder private func line(_ text: String) -> some View {
        TextField("", text: Binding(get: { text }, set: { item.wrappedValue.kind = .line($0) }), prompt: Text(say("What do they say?")).foregroundStyle(Theme.ink.opacity(0.4)), axis: .vertical)
            .textFieldStyle(.plain).font(.script(18, bold: true)).lineLimit(1 ... 6).focused($isWriting).asTallAsItsWords().foregroundStyle(Theme.ink).tint(Theme.record)
            .padding(.vertical, px(8)).frame(maxWidth: .infinity, minHeight: px(46), alignment: .leading).contentShape(.rect).onTapGesture { isWriting = true }
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.ink.opacity(0.35)).frame(height: 1) }.accessibilityIdentifier("lineText")
        Text(say("What are they doing to the other person with it?")).font(.label(14)).opacity(0.65)
        VerbGrid(chosen: item.wrappedValue.emotion) { item.wrappedValue.emotion = $0 }
        VoiceRow(text: text, key: VoiceTape.key(text, by: page.character(item.wrappedValue.part), in: page.id), face: faces[page.character(item.wrappedValue.part)] ?? "", emotion: item.wrappedValue.emotion)
    }
}

/// The line as the actor would say it, and in somebody's real voice.
private struct VoiceRow: View {
    @Environment(Game.self) private var game
    var text: String
    var key: String
    var face: String
    var emotion: Emotion

    private var tape: VoiceTape { game.company.tape }
    private var isRolling: Bool { tape.state == .rolling(key) }

    var body: some View {
        VStack(alignment: .leading, spacing: px(6)) {
            HStack(spacing: px(10)) {
                Button(action: perform) {
                    let isSpeaking = game.voices.saying == key
                    HStack(spacing: px(8)) {
                        Image(systemName: isSpeaking ? "stop.fill" : "person.wave.2.fill")
                        Text(isSpeaking ? say("Stop") : say("Hear \(CastMember.named(face).name)")).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .font(.label(15)).padding(.horizontal, px(14)).frame(minHeight: px(44)).background(Theme.ink.opacity(0.1), in: .rect(cornerRadius: px(4))).contentShape(.rect)
                }
                .buttonStyle(Press()).disabled(text.allSatisfy(\.isWhitespace) || isRolling).accessibilityIdentifier("perform")
                if VoiceTape.isPossible {
                    Button { if isRolling { tape.cut(sound: game.sound) } else { roll() } } label: {
                        HStack(spacing: px(8)) {
                            Image(systemName: isRolling ? "stop.fill" : "mic.fill").foregroundStyle(isRolling ? .white : Theme.record).scaleEffect(isRolling ? 1 + tape.level * 0.5 : 1)
                            Text(isRolling ? say("Stop") : tape.has(key) ? say("Say it again") : say("Say it yourself")).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .font(.label(15)).padding(.horizontal, px(14)).frame(minHeight: px(44)).foregroundStyle(isRolling ? .white : Theme.ink).background(isRolling ? Theme.record : Theme.ink.opacity(0.1), in: .rect(cornerRadius: px(4))).contentShape(.rect)
                    }
                    .buttonStyle(Press()).disabled(text.allSatisfy(\.isWhitespace)).accessibilityIdentifier("record")
                }
                if tape.has(key), !isRolling {
                    MonitorButton(symbol: "play.fill", label: "Listen", action: listen).accessibilityIdentifier("listen")
                    MonitorButton(symbol: "trash", label: "Erase the recording") { tape.erase(key) }.accessibilityIdentifier("eraseVoice")
                }
            }
            Text(note).font(.script(12)).opacity(0.7).fixedSize(horizontal: false, vertical: true)
        }
        // Whoever writes on, or leaves the page, has stopped speaking.
        .onChange(of: key) { tape.cut(sound: game.sound); game.voices.hush() }
        .onDisappear { tape.cut(sound: game.sound); game.voices.hush() }
    }

    private var note: String {
        if tape.state == .refused { return say("The microphone is off for this game. You can turn it on in the settings of the device.") }
        if tape.has(key) { return say("They speak with this voice now. If you change the words, say them again.") }
        return VoiceTape.isPossible ? say("\(CastMember.named(face).name) speaks it, the way you ask for it above. Or say it yourself, and they speak with your voice.") : say("\(CastMember.named(face).name) speaks it, the way you ask for it above.")
    }

    /// The writer hears at once whether anybody can say this.
    private func perform() {
        if game.voices.saying == key { game.voices.hush() } else { game.voices.say([.init(text, face, emotion.rawValue)], as: key, isWished: true) }
        Haptics.click()
    }

    private func roll() {
        game.voices.hush()
        let key = key
        Task { await tape.roll(key, sound: game.sound) }
        Haptics.thump()
    }

    private func listen() {
        guard let parts = tape.take(key) else { return }
        game.sound.play(parts.audio)
    }
}
