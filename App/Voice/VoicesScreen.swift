import FilmScience
import StageEngine
import StageModel
import StudioCore
import SwiftUI
import Wording

/// The dubbing room: a dark room and a face on the screen. First the work itself, a line of a film spoken again, and below it
/// five short exercises for the ear and the voice.
struct VoicesScreen: View {
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room
    @Environment(\.wings) private var wings

    var body: some View {
        ZStack(alignment: .topLeading) {
            StageView().ignoresSafeArea().accessibilityHidden(true)
            LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.2), .black.opacity(0.92)], startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false)
            ScrollView {
                VStack(alignment: .leading, spacing: px(20)) {
                    VStack(alignment: .leading, spacing: px(8)) {
                        Spacer(minLength: 0)
                        Text(say("The dubbing room")).font(.title(40)).accessibilityAddTraits(.isHeader)
                        Text(VoiceTape.isPossible ? say("The picture runs, and you speak. Give a film your own voice.") : say("Hear feelings, and change a meaning with one word.")).font(.label(17)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
                    }
                    .shadow(color: .black.opacity(0.8), radius: 6).frame(maxWidth: px(480), minHeight: room.height * (!room.isShallow ? 0.45 : wings > 0 ? 0.34 : 0.43), alignment: .leading)
                    if VoiceTape.isPossible { films }
                    Text(say("Practise the ear and the voice")).font(.label(18)).padding(.top, px(6)).accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: px(250)), spacing: px(12), alignment: .top)], spacing: px(12)) {
                        ForEach(VoiceGame.allCases.filter { VoiceTape.isPossible || !$0.speaks }) { card($0) }
                    }
                    .remoteRegion()
                    if let homage = Homage.of(.dubbing) { HomageCard(homage: homage).frame(maxWidth: px(620)) }
                    Text(VoiceTape.isPossible ? say("Every line in this room is said by a voice that was made for the game, or by you. What you record in an exercise is forgotten afterwards, and what you record for a film stays on this device.") : say("Every line in this room is said by a voice that was made for the game.")).font(.label(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true).frame(maxWidth: px(620), alignment: .leading)
                }
                .padding(.horizontal, px(26)).padding(.bottom, px(40)).frame(maxWidth: px(1180)).frame(maxWidth: .infinity)
            }
            .scrollClipDisabled()
            BackButton().inCorner()
        }
        .background(Theme.black)
        .onAppear {
            VoiceSet.open(stage, game.content, cast: "ines", isMirrored: game.language.isRightToLeft, room: room)
            game.sound.ambience(set: "office", isNight: true, gain: 0.25)
        }
        .onChange(of: room) { VoiceSet.frame(stage, isMirrored: game.language.isRightToLeft, room: room) }
    }

    /// The films that somebody can lend their voice to. One that speaks is always there.
    private var films: some View {
        let mine = game.films.filter { film in film.script.scenes.contains { $0.beats.contains { if case .line = $0.kind { true } else { false } } } }, ready = Story.named("murder")
        return VStack(alignment: .leading, spacing: px(10)) {
            Text(say("Dub a scene. Which film?")).font(.label(18)).accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: px(12)) {
                    ForEach(mine.prefix(8)) { film in
                        Button { dub(film) } label: { reel(film.title.said, say("Your film")) { Poster(film: film) } }.buttonStyle(Press()).accessibilityIdentifier("dub.\(film.story)")
                    }
                    if !mine.contains(where: { $0.story == ready.id }) {
                        Button { dub(game.newFilm(ready)) } label: {
                            reel(ready.title.said, say("The company shoots it for you")) { ZStack { Theme.key; Image(systemName: "film").font(.symbol(30)).foregroundStyle(Theme.lamp) } }
                        }
                        .buttonStyle(Press()).accessibilityIdentifier("dub.\(ready.id)")
                    }
                }
            }
            .scrollIndicators(.never).scrollClipDisabled()
        }
        .remoteRegion()
    }

    private func reel(_ title: String, _ note: String, @ViewBuilder picture: () -> some View) -> some View {
        HStack(spacing: px(12)) {
            picture().frame(width: px(58), height: px(84)).clipShape(.rect(cornerRadius: px(4)))
            VStack(alignment: .leading, spacing: px(3)) {
                Text(title).font(.title(18)).lineLimit(2).multilineTextAlignment(.leading)
                Text(note).font(.label(13)).foregroundStyle(Theme.dim).lineLimit(2).multilineTextAlignment(.leading)
                Label(say("Speak"), systemImage: "mic.fill").font(.label(14)).foregroundStyle(Theme.lamp)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white).padding(px(10)).frame(width: px(250), alignment: .leading).background(Theme.slate.opacity(0.94), in: .rect(cornerRadius: px(8))).overlay(RoundedRectangle(cornerRadius: px(8)).stroke(Theme.line)).contentShape(.rect).accessibilityElement(children: .combine)
    }

    private func dub(_ film: FilmProject) {
        Haptics.click()
        game.path.append(.dub(film.id))
    }

    private func card(_ quiz: VoiceGame) -> some View {
        Button { game.path.append(.voice(quiz)); Haptics.click() } label: {
            VStack(alignment: .leading, spacing: px(6)) {
                HStack {
                    Image(systemName: quiz.symbol).font(.symbol(20, .semibold)).foregroundStyle(quiz.speaks ? Theme.record : Theme.lamp)
                    Spacer()
                    if game.progress.attempts(quiz.id) > 0 { Stars(count: game.progress.stars(quiz.id), size: 13) } else if quiz.speaks { Text(say("Needs your voice")).font(.label(12)).foregroundStyle(Theme.dim) }
                }
                Text(quiz.title.said).font(.title(19)).multilineTextAlignment(.leading)
                Text(quiz.line.said).font(.label(14)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(px(16)).frame(maxWidth: .infinity, alignment: .leading).frame(minHeight: px(150)).background(Theme.slate.opacity(0.94), in: .rect(cornerRadius: px(8)))
            .overlay(RoundedRectangle(cornerRadius: px(8)).stroke(Theme.line)).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityElement(children: .combine).accessibilityIdentifier("voice.\(quiz.rawValue)")
    }
}

extension VoiceGame {
    var symbol: String {
        switch self {
        case .ear: "ear"
        case .word: "text.word.spacing"
        case .lean: "mic.fill"
        case .play: "theatermasks.fill"
        case .dub: "film"
        }
    }
}

/// A face in the light of a dark office. It listens, or it speaks with whatever voice it is given.
enum VoiceSet {
    static func open(_ stage: Stage, _ content: StageContent, cast: String, isMirrored: Bool, room: CGSize, isFramed: Bool = false) {
        guard let manifest = try? content.manifest("office"), let mark = manifest.marks.first(where: { $0.id == "desk" }) else { return }
        var state = StageState(set: "office", camera: AutoCrew.stock(for: .named("reel1")), actors: [ActorState(id: "a", cast: cast, position: mark.position, facing: mark.facing)], atmosphere: ScriptScene.named("reel1").atmosphere())
        state.camera.aspect = .wide
        state.camera.focalLength = 65
        stage.open(Setup(state: state, grade: Grade(look: "ember", lookStrength: 0.8)))
        frame(stage, isMirrored: isMirrored, room: room, isFramed: isFramed)
        AutoCrew.light(&stage.setup.state, people: stage.people, manifest: manifest, mood: .tense)
        stage.hidesGear = true
        stage.allowsCamera = false
        stage.monitor = Monitor()
    }

    /// The picture covers the whole screen, and the face stands where the words are not. After a turn that is somewhere else.
    static func frame(_ stage: Stage, isMirrored: Bool, room: CGSize, isFramed: Bool = false) {
        guard let person = stage.people["a"] else { return }
        let isWide = room.width > room.height * 1.15, aspect: Double = stage.setup.state.camera.aspect.rawValue, margin: Double = px(60) * 2
        let wide: Double = max(room.width + margin, (room.height + margin) * aspect), tall: Double = wide / aspect
        let x: Double = isWide ? (isMirrored ? 0.25 : 0.75) : 0.5, y: Double = isWide ? 0.36 : 0.21
        let across: Double = (x - 0.5) * room.width / wide, down: Double = (y - 0.5) * room.height / tall, eyes = SIMD2<Double>(0.5 + across, 0.5 + down)
        Operator.frame(&stage.setup.state.camera, on: person, heads: (isWide ? 3.1 : 6) * tall / room.height, angle: isMirrored ? 14 : -14, eyes: eyes)
        if isFramed { Operator.frame(&stage.setup.state.camera, on: person, heads: 2.7, angle: 16, eyes: SIMD2(0.5, 0.4)) }
        let side = -(wide - room.width) / 2, over = -(tall - room.height) / 2
        guard !isFramed else { return }
        stage.insets = EdgeInsets(top: over, leading: side, bottom: over, trailing: side)
    }
}
