import StudioCore
import SwiftUI
import Wording

/// What a station reports when the player calls "cut".
struct Take {
    var score: Int
    /// What went well or badly, line by line.
    var notes: [ReviewNote]
    var picture: CGImage?
}

/// The place where one kind of work is done.
struct StationView: View {
    var lesson: Lesson
    var isLive: Bool
    var finish: (Take) -> Void

    var body: some View {
        switch lesson.activity {
        case let .stage(l): StageStation(lesson: lesson, stage: l, isLive: isLive, finish: finish)
        case let .cue(l): CueStation(lesson: lesson, cue: l, isLive: isLive, finish: finish)
        case let .follow(l): FollowStation(lesson: lesson, follow: l, isLive: isLive, finish: finish)
        case let .board(l): BoardStation(lesson: lesson, board: l, finish: finish)
        case let .mix(l): MixStation(lesson: lesson, mix: l, isLive: isLive, finish: finish)
        case let .spot(l): SpotStation(lesson: lesson, spot: l, finish: finish)
        case let .floor(l): FloorStation(lesson: lesson, plan: l, isLive: isLive, finish: finish)
        }
    }
}

/// Brief, work, check the gate.
struct LessonScreen: View {
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room
    var lesson: Lesson
    @State private var isBriefed: Bool
    @State private var take: Take?
    @State private var hasEarnedCredit = false
    @State private var round = 0

    init(lesson: Lesson, isBriefed: Bool = false) {
        self.lesson = lesson
        _isBriefed = State(initialValue: isBriefed)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Theme.black.ignoresSafeArea()
            let isCovered = !isBriefed || take != nil
            // A remote does not care what lies on top. It has to be told that the station is out of reach.
            StationView(lesson: lesson, isLive: isBriefed && take == nil, finish: finish).id(round).allowsHitTesting(!isCovered).disabled(isCovered && !Device.canPoint).accessibilityHidden(isCovered).environment(\.isCovered, isCovered)
            if !isBriefed { brief.transition(.opacity) }
            if let take { gate(take).transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.3), value: isBriefed)
        .animation(.easeOut(duration: 0.3), value: take == nil)
        .onAppear { if !isBriefed { game.sound.play(.page(lesson.title.count), gain: 0.4) } }
        .onDisappear { game.sound.silence() }
    }

    private func finish(_ take: Take) {
        hasEarnedCredit = game.finish(lesson, score: take.score)
        self.take = take
        if take.score >= Scoring.pass { Haptics.success(); game.sound.play(.stamp, gain: 0.6) } else { Haptics.failure() }
    }

    private var role: Role { .named(lesson.role) }

    /// A set may show through the review. Rows of words may not.
    private var isOnSet: Bool {
        switch lesson.activity {
        case .stage, .cue, .follow, .floor: true
        case .board, .mix, .spot: false
        }
    }

    private var brief: some View {
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.62).ignoresSafeArea()
            ScrollView {
                Paper(colour: Theme.paper(role.department)) {
                    VStack(alignment: .leading, spacing: px(14)) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: px(14)) {
                                Text(role.title.said).font(.label(15)).opacity(0.65)
                                Text(lesson.title.said).font(.title(30)).accessibilityAddTraits(.isHeader)
                            }
                            Spacer(minLength: px(8))
                            ReadAloud(name: lesson.id, lines: [lesson.title, lesson.principle] + (Homage.of(.lesson(lesson.id)).map { [$0.film.title, $0.how] } ?? []) + lesson.steps, isOnPaper: true)
                        }
                        Text(lesson.principle.said).font(.script(16)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                        if let homage = Homage.of(.lesson(lesson.id)) { HomageNote(homage: homage) }
                        VStack(alignment: .leading, spacing: px(9)) {
                            ForEach(Array(lesson.steps.enumerated()), id: \.offset) { i, step in
                                HStack(alignment: .firstTextBaseline, spacing: px(12)) {
                                    Text(numeral(i + 1)).font(.gear(20)).frame(width: px(18), alignment: .leading)
                                    Text(step.said).font(.label(17)).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        // A remote walks down the paper to its end, so there the button stands on the paper.
                        if !Device.canPoint { start }
                    }
                }
                .frame(maxWidth: px(620)).padding(.top, px(24)).padding(.bottom, px(Device.canPoint ? 86 : 24)).padding(.horizontal, px(74)).frame(maxWidth: .infinity, minHeight: room.height)
            }
            // Always in sight, however long the paper is.
            if Device.canPoint {
                start.padding(.top, px(26)).padding(.bottom, px(14)).frame(maxWidth: .infinity).background { LinearGradient(colors: [.clear, .black.opacity(0.88)], startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false) }
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            BackButton(symbol: "xmark").inCorner()
        }
    }

    private var start: some View {
        ActionButton(title: "Walk on set", symbol: "play.fill") { isBriefed = true; Haptics.click() }.accessibilityIdentifier("start")
    }

    /// What to learn next: the job the player came from decides, and after its last lesson the whole crew list does.
    private var next: Lesson? {
        for case let .role(id) in game.path { if let next = lesson.next(for: id) { return next } }
        return Curriculum.path.firstIndex { $0.id == lesson.id }.flatMap { i in Curriculum.path.indices.contains(i + 1) ? Curriculum.path[i + 1] : nil }
    }

    /// After every take the camera assistant looks for hairs in the gate. Here it is the marks.
    private func gate(_ take: Take) -> some View {
        let stars = Scoring.stars(take.score), isPassed = take.score >= Scoring.pass
        let next = next
        return ZStack {
            Color.black.opacity(isOnSet ? 0.8 : 0.95).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: px(16)) {
                    HStack(alignment: .center, spacing: px(20)) {
                        VStack(alignment: .leading, spacing: px(4)) {
                            Text(isPassed ? (stars == 3 ? say("Print it.") : say("Good. Moving on.")) : say("Going again.")).font(.title(32)).accessibilityAddTraits(.isHeader).accessibilityIdentifier("verdict")
                            Stars(count: stars, size: 22)
                        }
                        Spacer()
                        Text(numeral(take.score)).font(.gear(64)).foregroundStyle(isPassed ? .white : Theme.record).accessibilityLabel(say("Score \(take.score) of 100")).accessibilityIdentifier("score")
                    }
                    if let picture = take.picture { Image(decorative: picture, scale: 1).resizable().scaledToFit().frame(maxHeight: px(170)).frame(maxWidth: .infinity) }
                    Notes(notes: take.notes)
                    if hasEarnedCredit {
                        VStack(alignment: .leading, spacing: px(4)) {
                            Text(say("New credit")).font(.label(14)).foregroundStyle(Theme.dim)
                            HStack(spacing: px(14)) { Text(role.credit.said).foregroundStyle(.white.opacity(0.65)); Text(game.playerName) }.font(.title(24))
                        }
                        .padding(.vertical, 6)
                    }
                    if let homage = Homage.of(.lesson(lesson.id)) { HomageCard(homage: homage, tells: false) }
                    HStack(spacing: px(12)) {
                        if isPassed, let next {
                            ActionButton(title: say("Next: \(next.title)"), symbol: "play.fill") { game.path[game.path.count - 1] = .lesson(next.id) }.accessibilityIdentifier("nextLesson")
                            QuietButton(title: "Go again", symbol: "arrow.counterclockwise", action: again)
                        } else {
                            ActionButton(title: "Go again", symbol: "arrow.counterclockwise", action: again).accessibilityIdentifier("again")
                        }
                        QuietButton(title: "Leave set") { game.path.removeLast() }.accessibilityIdentifier("leave")
                    }
                }
                .frame(maxWidth: px(640)).padding(px(28)).frame(maxWidth: .infinity, minHeight: room.height)
            }
        }
    }

    private func again() {
        take = nil
        hasEarnedCredit = false
        round += 1
    }
}
