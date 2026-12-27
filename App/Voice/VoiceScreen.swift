import QuartzCore
import SoundLab
import StageModel
import StudioCore
import SwiftUI
import Wording

/// One round after the other: listen and choose, or speak and be heard. The one on the screen plays the line, and what the
/// player records comes out of their mouth.
struct VoiceScreen: View {
    private enum Moment { case listening, ready, counting, rolling, judging, judged }

    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room
    @Environment(\.wings) private var wings
    @Environment(\.scenePhase) private var scenePhase
    var quiz: VoiceGame

    @State private var rounds: [VoiceGame.Round] = []
    @State private var place = 0
    @State private var scores: [Int] = []
    @State private var moment = Moment.listening
    /// The line as the one on the screen says it.
    @State private var model: VoiceBooth.Recording?
    @State private var modelTrace: VoiceTrace?
    /// What the player made of it.
    @State private var take: VoiceBooth.Recording?
    @State private var takeTrace: VoiceTrace?
    @State private var verdict: VoiceVerdict?
    @State private var plain: Manner?
    @State private var choice: Int?
    @State private var listenings = 0
    @State private var hint: String?
    @State private var count = 0
    @State private var score: Int?
    /// Which band has the red line on it, and since when.
    @State private var playing: (isTake: Bool, start: Double)?
    @State private var job: Task<Void, Never>?

    private static let key = "dubbing-room"
    private var tape: VoiceTape { game.company.tape }
    private var round: VoiceGame.Round? { rounds.indices.contains(place) ? rounds[place] : nil }
    /// Before anything is played, a voice has to be known as it is.
    private var needsPlain: Bool { quiz == .play && plain == nil }
    private var isWide: Bool { room.width > room.height * 1.15 }
    private var isDone: Bool { quiz.speaks ? moment == .judged && !needsPlain : choice != nil }

    var body: some View {
        ZStack(alignment: .topLeading) {
            StageView().ignoresSafeArea().accessibilityHidden(true)
            // In the first game nobody sees the face before the ear has decided.
            Theme.black.opacity(quiz == .ear && !isDone ? 0.93 : 0).ignoresSafeArea().animation(.easeOut(duration: 0.8), value: isDone).allowsHitTesting(false)
            shade
            if let score { result(score) } else if let round { desk(round) }
            BackButton(symbol: "xmark").inCorner()
        }
        .background(Theme.black)
        .animation(.easeOut(duration: 0.25), value: place)
        .onAppear(perform: start)
        .onChange(of: room) { VoiceSet.frame(stage, isMirrored: game.language.isRightToLeft, room: room) }
        .onChange(of: scenePhase) { if scenePhase != .active, moment == .rolling || moment == .counting { breakOff() } }
        .onChange(of: tape.state) { if tape.state == .idle, moment == .rolling { judge() } else if tape.state == .refused { breakOff() } }
        .onDisappear { job?.cancel(); tape.cut(sound: game.sound); tape.erase(Self.key); game.sound.hush() }
        .task { if let guide = game.guide { await demonstrate(guide) } }
    }

    private var shade: some View {
        Group {
            if isWide {
                LinearGradient(stops: [.init(color: .black.opacity(0.94), location: 0), .init(color: .black.opacity(0.8), location: 0.42), .init(color: .clear, location: 0.72)], startPoint: .leading, endPoint: .trailing)
            } else {
                LinearGradient(stops: [.init(color: .black.opacity(0.1), location: 0), .init(color: .black.opacity(0.35), location: 0.32), .init(color: .black.opacity(0.95), location: 0.5)], startPoint: .top, endPoint: .bottom)
            }
        }
        .ignoresSafeArea().allowsHitTesting(false)
    }

    // MARK: The desk

    private func desk(_ round: VoiceGame.Round) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            PanelScroll {
                VStack(alignment: .leading, spacing: px(isPinned ? 10 : 12)) {
                    header
                    if quiz.speaks { speaker(round) } else { listener(round) }
                    if !isPinned { steps }
                }
                .padding(.horizontal, px(26)).padding(.top, isWide ? px(top) : max(px(70), room.height * 0.36)).padding(.bottom, px(isPinned ? 8 : 28))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: column)
            if isPinned { steps.padding(.horizontal, px(26)).padding(.vertical, px(8)) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).id(place).transition(.opacity)
    }

    private var column: CGFloat { isWide ? max(px(400), room.width * 0.5) : .infinity }

    /// On a phone the next step keeps its place at the lower edge, however much there is to read above it.
    private var isPinned: Bool { room.isShallow && (isDone || moment == .judged) }

    /// What can be done now.
    @ViewBuilder private var steps: some View {
        if quiz.speaks {
            controls
        } else if isDone {
            Flow(spacing: px(10)) {
                onward
                // On a phone the band plays itself.
                if !isPinned { again }
            }
        }
    }

    private var onward: some View { ActionButton(title: place + 1 < rounds.count ? say("Next one") : say("How did I do?"), symbol: "arrow.forward", action: goOn).accessibilityIdentifier("goOn") }

    private var again: some View {
        QuietButton(title: listenings == 0 ? "Hear it" : "Hear it again", symbol: "speaker.wave.2.fill") { listen() }.disabled(playing != nil).opacity(playing == nil ? 1 : 0.5).accessibilityIdentifier("hear")
    }

    /// The way out stands above the words, unless the corner of the glass has room for it beside them.
    private var top: CGFloat { !room.isShallow ? 62 : wings > 0 ? 18 : 48 }

    private var header: some View {
        VStack(alignment: .leading, spacing: px(8)) {
            Text(quiz.title.said).font(.title(24)).accessibilityAddTraits(.isHeader)
            HStack(spacing: px(6)) {
                ForEach(rounds.indices, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1.5).fill(scores.indices.contains(i) ? (scores[i] >= Scoring.pass ? Theme.good : Theme.record) : .white.opacity(i == place ? 0.75 : 0.18)).frame(width: px(24), height: px(5))
                }
            }
            .accessibilityElement().accessibilityLabel(say("Question \(place + 1) of \(rounds.count)"))
        }
    }

    // MARK: Two games for the ears

    @ViewBuilder private func listener(_ round: VoiceGame.Round) -> some View {
        // The band has the words on it, so a phone needs them only once.
        if !isPinned || modelTrace == nil { Text(quoted(round.text)).font(.script(21)).fixedSize(horizontal: false, vertical: true) }
        if let modelTrace, isDone { VoiceBand(trace: modelTrace, strong: round.word, clock: clock(isTake: false), isLow: isPinned, hear: isPinned ? hear("Hear it again", "hear", isTake: false) : nil) }
        if !isDone { again }
        let shown = round.options.indices.filter { !isDone || $0 == round.answer || $0 == choice }, list = VStack(spacing: px(room.isShallow ? 7 : 9)) { ForEach(shown, id: \.self) { answer($0, round) } }
        // Four short answers stand two by two on a phone, where four rows would run out under the edge.
        if room.isShallow, shown.count == 4 {
            ViewThatFits(in: .horizontal) {
                Grid(horizontalSpacing: px(9), verticalSpacing: px(9)) { ForEach([0, 2], id: \.self) { i in GridRow { answer(i, round); answer(i + 1, round) } } }
                list
            }
        } else {
            list
        }
        // What gave it away.
        if isDone, let intent = round.intent, quiz == .ear { Flow(spacing: px(8)) { ForEach(intent.cues, id: \.self) { cue in Text(cue.name.said).font(.label(14)).padding(.horizontal, px(11)).padding(.vertical, px(6)).background(Theme.key, in: .capsule) } } }
    }

    private func answer(_ i: Int, _ round: VoiceGame.Round) -> some View {
        Button { choose(i) } label: {
            HStack {
                Text(round.options[i].said).font(.label(17)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if isDone, i == round.answer { Image(systemName: "checkmark.circle.fill").font(.symbol(19)).foregroundStyle(Theme.good) } else if i == choice { Image(systemName: "xmark.circle.fill").font(.symbol(19)).foregroundStyle(Theme.record) }
            }
            .foregroundStyle(.white).padding(.horizontal, px(15)).padding(.vertical, px(room.isShallow ? 5 : 8)).frame(maxWidth: .infinity, minHeight: px(room.isShallow ? 44 : 48), maxHeight: .infinity).background(Theme.key, in: .rect(cornerRadius: px(7)))
            .overlay(RoundedRectangle(cornerRadius: px(7)).stroke(!isDone ? Theme.line : i == round.answer ? Theme.good : i == choice ? Theme.record : Theme.line, lineWidth: px(isDone && (i == round.answer || i == choice) ? 2.5 : 1)))
            .contentShape(.rect)
        }
        .buttonStyle(Press()).allowsHitTesting(!isDone && listenings > 0).accessibilityIdentifier("option.\(i)")
    }

    private func choose(_ i: Int) {
        guard let round, choice == nil, listenings > 0 else { return }
        choice = i
        let isRight = i == round.answer
        scores.append(VoiceGame.heard(isRight: isRight, listenings: listenings))
        Haptics.verdict(isRight)
        game.sound.play(isRight ? .stamp : .page2, gain: 0.4)
        // Now with the face, and with the words in their time.
        listen(after: 0.7)
    }

    // MARK: Three games for the voice

    @ViewBuilder private func speaker(_ round: VoiceGame.Round) -> some View {
        if needsPlain {
            Text(say("Say it plainly first")).font(.label(18)).foregroundStyle(Theme.lamp)
            Text(say("Say it as you would read out an address. This is the take that the others are measured against.")).font(.label(15.5)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
        } else if quiz == .play, let intent = round.intent {
            Text(intent.name.said).font(.title(isPinned ? 22 : 28)).foregroundStyle(Theme.lamp)
            if !isPinned { Text(intent.note.said).font(.label(17)).fixedSize(horizontal: false, vertical: true) }
        } else if quiz == .lean {
            if !isPinned { Text(say("Say it so that it means:")).font(.label(14)).foregroundStyle(Theme.dim) }
            Text(round.right.said).font(.title(isPinned ? 18 : 22)).foregroundStyle(Theme.lamp).fixedSize(horizontal: false, vertical: true)
        }
        // On a phone the bands may run out under the edge, but never what somebody thinks of the take.
        if isPinned { opinion }
        if quiz != .dub, !isPinned || needsPlain { Text(quoted(round.text)).font(.script(21)).fixedSize(horizontal: false, vertical: true) }
        if let modelTrace, quiz == .dub || (moment == .judged && !needsPlain) {
            VoiceBand(
                trace: modelTrace, strong: moment == .judged ? round.word : nil, length: length, clock: clock(isTake: false), isLow: isPinned,
                hear: isPinned ? hear(quiz == .dub ? "Hear it again" : "How the actor does it", quiz == .dub ? "hear" : "hearActor", isTake: false) : nil
            )
        }
        if let takeTrace, moment == .judged {
            VoiceBand(
                trace: takeTrace, colour: Theme.record, strong: verdict?.word, length: length, clock: clock(isTake: true), isLow: isPinned, showsWords: !isPinned || needsPlain,
                hear: isPinned && take != nil ? hear("Your take", "hearTake", isTake: true) : nil
            )
        }
        if !isPinned { opinion }
        if let hint { Text(hint).font(.label(15)).foregroundStyle(Theme.lamp).fixedSize(horizontal: false, vertical: true) }
    }

    /// How good the take was, and why.
    @ViewBuilder private var opinion: some View {
        if let verdict, moment == .judged, !needsPlain {
            HStack(spacing: px(14)) {
                Text(numeral(verdict.score)).font(.gear(isPinned ? 36 : 44)).foregroundStyle(verdict.score >= Scoring.pass ? .white : Theme.record).accessibilityLabel(say("Score \(verdict.score) of 100")).accessibilityIdentifier("voiceScore")
                VStack(alignment: .leading, spacing: px(isPinned ? 2 : 4)) {
                    ForEach(verdict.notes, id: \.self) { note in
                        Label { Text(note.text).font(.label(isPinned ? 14 : 15)).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: note.isGood ? "checkmark.circle.fill" : "circle").foregroundStyle(note.isGood ? Theme.good : Theme.dim) }
                    }
                }
            }
        }
    }

    /// The button at the head of a band.
    private func hear(_ label: String, _ id: String, isTake: Bool) -> VoiceBand.Hear {
        .init(label: label, id: id, isPlaying: playing?.isTake == isTake) { if isTake { hearTake() } else { listen() } }
    }

    /// Both bands under each other show at once who was faster.
    private var length: Double? { quiz == .dub ? max(modelTrace?.duration ?? 0, moment == .judged ? takeTrace?.duration ?? 0 : 0) : nil }

    private var controls: some View {
        Flow(spacing: px(10)) {
            switch moment {
            case .counting:
                Text(numeral(count)).font(.gear(48)).foregroundStyle(Theme.record).frame(minWidth: px(60), minHeight: px(54)).accessibilityLabel(numeral(count))
            case .rolling:
                Button { tape.cut(sound: game.sound) } label: {
                    HStack(spacing: px(10)) {
                        Circle().fill(.white).frame(width: px(14), height: px(14)).scaleEffect(0.7 + tape.level)
                        Text(say("Stop")).font(.label(18))
                    }
                    .foregroundStyle(.white).padding(.horizontal, px(22)).frame(minHeight: px(54)).background(Theme.record, in: .rect(cornerRadius: px(7))).contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityIdentifier("stopTake")
            case .judging, .listening:
                ProgressView().tint(.white).frame(minHeight: px(54))
            case .ready, .judged:
                if isDone { onward }
                ActionButton(title: moment == .judged ? say("Try again") : say("Record"), symbol: "mic.fill", tint: Theme.record, action: roll).accessibilityIdentifier("record")
                if quiz == .dub, !isPinned { QuietButton(title: "Hear it again", symbol: "speaker.wave.2.fill") { listen() }.accessibilityIdentifier("hear") }
                if moment == .judged, !isPinned, take != nil { QuietButton(title: "Your take", symbol: "play.fill", action: hearTake).accessibilityIdentifier("hearTake") }
                if moment == .judged, !isPinned, !needsPlain, quiz != .dub { QuietButton(title: "How the actor does it", symbol: "person.wave.2.fill") { listen() }.accessibilityIdentifier("hearActor") }
            }
        }
    }

    /// Where the voice of one of the two bands is now.
    private func clock(isTake: Bool) -> (() -> Double?)? {
        guard let playing, playing.isTake == isTake else { return nil }
        return { CACurrentMediaTime() - playing.start }
    }

    // MARK: Playing

    /// The one on the screen says something, with their own voice or with the player's.
    private func play(_ recording: VoiceBooth.Recording, isTake: Bool, isSilent: Bool = false) async {
        guard let round, let actor = stage.setup.state.actors.first else { return }
        let mood = Emotion(rawValue: round.feeling) ?? ["whisper": .suspicious, "cold": .determined, "calling": .angry, "excited": .amused][round.feeling] ?? .neutral
        let lips = recording.mouth.isEmpty ? nil : LipSync.keys(for: recording.mouth), handle = PerformanceBuilder.handle
        stage.performance = PerformanceBuilder(actors: [actor], isFemale: [actor.cast: CastMember.named(actor.cast).isFemale], recordings: [0: .init(duration: recording.audio.duration, visemes: lips)]).build([SceneCue("a", .speak(round.text), mood)])
        let start = CACurrentMediaTime() + 0.25
        stage.clock = { min(CACurrentMediaTime() - start + handle, handle * 2 + recording.audio.duration) }
        try? await Task.sleep(for: .seconds(0.25))
        guard !Task.isCancelled else { return }
        if !isSilent { game.sound.speak(recording.audio, isWished: true) }
        playing = (isTake, start)
        try? await Task.sleep(for: .seconds(recording.audio.duration + 0.15))
        if !Task.isCancelled { playing = nil }
    }

    private func perform(_ work: @escaping @MainActor () async -> Void) {
        job?.cancel()
        game.sound.hush()
        playing = nil
        job = Task { await work() }
    }

    private func listen(after wait: Double = 0) {
        perform {
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled, let model else { return }
            if choice == nil { listenings += 1 }
            await play(model, isTake: false)
            if !Task.isCancelled, moment == .listening { moment = .ready }
        }
    }

    private func hearTake() { perform { if let take { await play(take, isTake: true) } } }

    // MARK: Recording

    private func roll() {
        guard moment == .ready || moment == .judged else { return }
        hint = nil
        moment = .counting
        count = 3
        perform {
            await tape.roll(Self.key, sound: game.sound)
            guard !Task.isCancelled, tape.state == .rolling(Self.key) else { return }
            // Three breaths to come in on. Whoever dubs needs them, and nobody else has to wait.
            for i in stride(from: quiz == .dub ? 3 : 0, to: 0, by: -1) {
                count = i
                Haptics.click()
                try? await Task.sleep(for: .seconds(0.7))
                guard !Task.isCancelled else { return }
            }
            moment = .rolling
            Haptics.thump()
            guard quiz == .dub, let model else { return }
            // The picture runs, and nobody is heard but the player.
            await play(model, isTake: false, isSilent: true)
            try? await Task.sleep(for: .seconds(0.7))
            if !Task.isCancelled { tape.cut(sound: game.sound) }
        }
    }

    /// A call, a locked phone, or no microphone.
    private func breakOff() {
        job?.cancel()
        playing = nil
        moment = verdict == nil || takeTrace == nil ? .ready : .judged
        tape.cut(sound: game.sound)
        if tape.state == .refused { hint = say("The microphone is off for this game. You can turn it on in the settings of the device.") }
    }

    private func judge() {
        moment = .judging
        let raw = tape.hand(over: Self.key)
        perform {
            guard let raw, !raw.samples.isEmpty else { return missed() }
            await judge(raw.samples, rate: raw.rate)
        }
    }

    private func missed() {
        hint = say("Nobody was heard. Come closer to the microphone and say it again.")
        moment = verdict == nil ? .ready : .judged
    }

    private func judge(_ samples: [Float], rate: Double) async {
        guard let round, let model, let heard = await game.voices.booth.follow(samples, rate: rate, saying: round.text), !Task.isCancelled else { return missed() }
        let manner = heard.listening.manner
        if needsPlain {
            plain = manner
            moment = .ready
            Haptics.success()
            return
        }
        let new: VoiceVerdict = switch quiz {
        case .play: .play(manner, against: plain ?? manner, as: round.intent ?? Intent.all[0], nearness: heard.nearness)
        case .dub: .dub(heard, into: model.words.map { ($0.start, $0.end) })
        default: .lean(heard, on: round)
        }
        verdict = new
        takeTrace = VoiceTrace(heard)
        take = await Task.detached(priority: .userInitiated) { VoiceBooth.cleaned(samples, rate: rate) }.value
        if let made = take { take = await game.voices.booth.lips(for: made, saying: round.text) }
        // The best take counts. That is what takes are for.
        if scores.indices.contains(place) { scores[place] = max(scores[place], new.score) } else { scores.append(new.score) }
        moment = .judged
        Haptics.verdict(new.score >= Scoring.pass)
        if let take, game.guide == nil { await play(take, isTake: true) }
    }

    // MARK: The round

    private func start() {
        rounds = quiz.rounds(seed: game.progress.attempts(quiz.id) + 1)
        place = 0
        scores = []
        score = nil
        plain = nil
        game.sound.ambience(set: nil)
        lay()
    }

    private func lay() {
        guard let round else { return }
        (model, modelTrace, take, takeTrace, verdict, choice, hint) = (nil, nil, nil, nil, nil, nil, nil)
        listenings = 0
        moment = .listening
        VoiceSet.open(stage, game.content, cast: round.voice, isMirrored: game.language.isRightToLeft, room: room)
        perform {
            let made = await game.voices.booth.record(VoiceRequest(round.text, as: .named(round.voice), round.delivery))
            guard let made, !Task.isCancelled else { return }
            let trace = await Task.detached(priority: .userInitiated) { VoiceTrace(Ear.listen(to: made.audio), round.text, made.words) }.value
            guard !Task.isCancelled else { return }
            (model, modelTrace) = (made, trace)
            // Whoever is about to speak finds out alone. Everybody else hears the line first.
            guard quiz == .dub || !quiz.speaks else { moment = .ready; return }
            try? await Task.sleep(for: .seconds(0.8))
            guard !Task.isCancelled else { return }
            listenings += 1
            await play(made, isTake: false)
            if !Task.isCancelled, moment == .listening { moment = .ready }
        }
    }

    private func goOn() {
        guard isDone else { return }
        if place + 1 < rounds.count {
            place += 1
            lay()
        } else {
            job?.cancel()
            game.sound.hush()
            let points = VoiceGame.score(scores)
            game.record(quiz.id, score: points)
            score = points
            Haptics.verdict(points >= Scoring.pass)
        }
    }

    private func result(_ score: Int) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: px(18)) {
                Text(score >= Scoring.pass ? (quiz.speaks ? say("Nobody will know that it was not said on the set.") : say("You have an ear for it.")) : quiz.speaks ? say("The room is dark, and the lips keep moving without a voice.") : say("The mixer would like to hear that again."))
                    .font(.title(28)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityIdentifier("verdict")
                HStack(spacing: px(18)) {
                    Text(numeral(score)).font(.gear(64)).foregroundStyle(score >= Scoring.pass ? .white : Theme.record).accessibilityLabel(say("Score \(score) of 100"))
                    Stars(count: Scoring.stars(score), size: 22)
                }
                Flow(spacing: px(10)) {
                    ActionButton(title: "Another round", symbol: "arrow.counterclockwise", action: start).accessibilityIdentifier("again")
                    QuietButton(title: "Back to the room") { game.path.removeLast() }.accessibilityIdentifier("leave")
                }
            }
            .padding(.horizontal, px(26)).padding(.top, isWide ? px(110) : room.height * 0.46).padding(.bottom, px(28)).frame(maxWidth: isWide ? max(px(400), room.width * 0.5) : .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: The tour

    /// Nobody speaks in a tour, so another voice of the game does it.
    private func demonstrate(_ guide: (String) async -> Void) async {
        func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        for i in 0 ..< quiz.count {
            for _ in 0 ..< 200 where moment != .ready { await wait(0.1) }
            guard let round, !Task.isCancelled else { return }
            if quiz.speaks {
                if i == 0 { await guide("ready") }
                let voice = round.voice == "mara" ? "theo" : "mara"
                func speak(_ way: Delivery) async { if let made = await game.voices.booth.record(VoiceRequest(round.text, as: .named(voice), way)) { await judge(made.audio.left, rate: Audio.rate) } }
                if needsPlain { await speak(Delivery()); await guide("plain") }
                await speak(round.delivery)
                if i < 2 { hearTake(); await wait(1); await guide("take\(i)") }
            } else {
                if i == 0 { await guide("question") }
                choose(i == 1 ? (round.answer + 1) % round.options.count : round.answer)
                if i < 2 { await wait(1.7); await guide("answer\(i)") }
            }
            goOn()
        }
        await wait(0.5)
        await guide("verdict")
    }
}
