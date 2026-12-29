import StageModel
import StudioCore
import SwiftUI
import Wording

/// Look closely, then choose. Every answer, right or wrong, says why.
struct SpotStation: View {
    @Environment(\.room) private var size
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var floor
    @Environment(\.timeIsUp) private var timeIsUp
    var lesson: Lesson
    var spot: SpotLesson
    var finish: (Take) -> Void

    @State private var round = 0
    @State private var tries: [Int] = []
    @State private var chosen: Set<Int> = []
    @State private var last: Int?
    @State private var pictures: [Int: [CGImage]] = [:]
    @State private var flipped = false

    private var now: SpotLesson.Round { spot.rounds[round] }
    private var isAnswered: Bool { chosen.contains { now.options[$0].isRight } }
    private var isWide: Bool { size.width > size.height * 1.15 }
    /// One picture to study, or two takes laid over each other. With more, every answer has its own.
    private var hasEvidence: Bool { (1 ... 2).contains(now.pictures.count) }
    private var isPair: Bool { now.pictures.count == 2 }

    var body: some View {
        VStack(spacing: px(10)) {
            HStack(spacing: px(10)) {
                BackButton(symbol: "xmark").id([round, pictures[round]?.count ?? 0])
                Text(now.question.said).font(.prose(size.isShallow ? 18 : 24)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityIdentifier("question")
                Spacer(minLength: px(6))
                Text(say("\(round + 1) of \(spot.rounds.count)")).font(.gear(20)).foregroundStyle(Theme.dim)
            }
            Group {
                if now.pictures.isEmpty {
                    answers.frame(maxWidth: px(760)).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if hasEvidence, isWide {
                    HStack(alignment: .top, spacing: px(14)) { evidence.remoteRegion(); answers.frame(width: size.width * 0.34).remoteRegion(fills: false) }
                } else {
                    VStack(spacing: px(12)) { evidence; answers.remoteRegion() }
                }
            }
            .remoteRegion()
        }
        .padding(.horizontal, px(14)).padding(.vertical, px(8)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.slate.ignoresSafeArea())
        .animation(.easeOut(duration: 0.2), value: chosen)
        .animation(.easeOut(duration: 0.25), value: round)
        .task(id: round) { await develop() }
        .onChange(of: timeIsUp) { if timeIsUp { stopHere() } }
    }

    // MARK: Pictures

    @ViewBuilder private var evidence: some View {
        let shown = pictures[round] ?? []
        if hasEvidence, shown.count < now.pictures.count {
            Working(text: "Developing the pictures").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if hasEvidence, !isPair {
            Image(decorative: shown[0], scale: 1).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement().accessibilityLabel(say("The picture")).accessibilityAddTraits(.isImage)
        } else if isPair {
            VStack(spacing: px(8)) {
                Image(decorative: shown[flipped ? 1 : 0], scale: 1).resizable().scaledToFit().overlay(alignment: .topLeading) {
                    Text(flipped ? say("Take 2") : say("Take 1")).font(.gear(20)).padding(.horizontal, px(9)).padding(.vertical, px(4)).background(.black.opacity(0.6)).padding(px(8))
                }
                .contentShape(.rect).onTapGesture { flip() }
                .accessibilityElement().accessibilityLabel(flipped ? say("Second take") : say("First take")).accessibilityAddTraits(.isImage)
                QuietButton(title: flipped ? say("Back to take 1") : say("Flip to take 2"), symbol: "rectangle.on.rectangle", action: flip).accessibilityIdentifier("flip")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func flip() { flipped.toggle(); Haptics.click() }

    private func develop() async {
        let round = round
        for still in now.stills.dropFirst(pictures[round]?.count ?? 0) {
            // One at a time, so the screen can breathe between them.
            try? await Task.sleep(for: .milliseconds(30))
            await game.whenPresent()
            if Task.isCancelled { return }
            if let image = floor.photograph(still.setup, frame: still.frame, emotion: still.emotion, width: hasEvidence ? 1120 : 720) { pictures[round, default: []].append(image) }
        }
    }

    // MARK: Answers

    private var answers: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: px(8)) {
                if now.pictures.count > 2 {
                    HStack(alignment: .top, spacing: px(10)) {
                        if now.first != nil { opening }
                        ForEach(now.options.indices, id: \.self) { portrait($0) }
                    }
                } else {
                    ForEach(now.options.indices, id: \.self) { row($0) }
                }
                if let last {
                    let option = now.options[last]
                    HStack(alignment: .firstTextBaseline, spacing: px(9)) {
                        Image(systemName: option.isRight ? "checkmark" : "xmark").font(.symbol(14, .bold)).foregroundStyle(option.isRight ? Theme.good : Theme.record)
                        Text(option.why.said).font(.script(15)).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("why")
                    }
                    .padding(.vertical, px(6)).transition(.opacity)
                }
                if isAnswered { ActionButton(title: round + 1 < spot.rounds.count ? say("Next question") : say("Hand in the notes"), symbol: "arrow.forward", action: advance).accessibilityIdentifier("advance") }
            }
            .frame(maxWidth: .infinity, minHeight: hasEvidence ? nil : size.height - px(90), alignment: .leading)
        }
        // The remote makes an answer grow a little, and its edge has to stay in sight.
        .scrollIndicators(.never).scrollBounceBehavior(.basedOnSize).scrollClipDisabled(!Device.canPoint)
    }

    private func row(_ i: Int) -> some View {
        let option = now.options[i], isOut = chosen.contains(i)
        return Button { choose(i) } label: {
            HStack(spacing: px(12)) {
                VStack(alignment: .leading, spacing: px(2)) {
                    Text(option.title.said).font(.label(17)).fixedSize(horizontal: false, vertical: true)
                    if !option.detail.isEmpty { Text(option.detail.said).font(.label(14)).foregroundStyle(Theme.dim) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if isOut { Image(systemName: option.isRight ? "checkmark" : "xmark").font(.symbol(15, .bold)).foregroundStyle(option.isRight ? Theme.good : Theme.record) }
            }
            .padding(.horizontal, px(14)).padding(.vertical, px(9)).frame(maxWidth: .infinity, minHeight: px(50), alignment: .leading)
            .background(.white.opacity(isOut ? (option.isRight ? 0.2 : 0.04) : 0.1), in: .rect(cornerRadius: px(6)))
            .overlay(RoundedRectangle(cornerRadius: px(6)).stroke(isOut && option.isRight ? Theme.good : Theme.line)).contentShape(.rect)
        }
        .buttonStyle(Press()).disabled(isOut || isAnswered).accessibilityIdentifier("option.\(i)")
    }

    /// The picture everything else is measured against, and the cut that follows it.
    private var opening: some View {
        VStack(alignment: .leading, spacing: px(6)) {
            developed(pictures[round]?.first)
            HStack(spacing: px(6)) {
                Text(now.caption.said).font(.script(14)).foregroundStyle(Theme.lamp).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "arrow.forward").font(.symbol(14, .bold)).foregroundStyle(Theme.lamp)
            }
        }
        .padding(px(8)).overlay(RoundedRectangle(cornerRadius: px(6)).stroke(Theme.lamp.opacity(0.6)))
        .accessibilityElement().accessibilityLabel(now.caption.said).accessibilityAddTraits(.isImage)
    }

    @ViewBuilder private func developed(_ image: CGImage?) -> some View {
        if let image { Image(decorative: image, scale: 1).resizable().scaledToFit() } else { Rectangle().fill(.black).aspectRatio(1.37, contentMode: .fit).overlay(ProgressView().tint(.white)) }
    }

    private func portrait(_ i: Int) -> some View {
        let option = now.options[i], isOut = chosen.contains(i), shown = Array((pictures[round] ?? []).dropFirst(now.first == nil ? 0 : 1))
        return Button { choose(i) } label: {
            VStack(alignment: .leading, spacing: px(6)) {
                developed(shown.indices.contains(i) ? shown[i] : nil)
                Text(option.title.said).font(.label(17)).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                if !option.detail.isEmpty { Text(option.detail.said).font(.script(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading) }
            }
            .padding(px(8)).background(.white.opacity(isOut && option.isRight ? 0.18 : 0.07), in: .rect(cornerRadius: px(6)))
            .overlay(RoundedRectangle(cornerRadius: px(6)).stroke(isOut ? (option.isRight ? Theme.good : Theme.record) : Theme.line)).contentShape(.rect)
        }
        .buttonStyle(Press()).disabled(isOut || isAnswered || !shown.indices.contains(i)).accessibilityLabel(option.detail.isEmpty ? option.title.said : say("\(option.title). \(option.detail)")).accessibilityIdentifier("option.\(i)")
    }

    private func choose(_ i: Int) {
        chosen.insert(i)
        last = i
        if now.options[i].isRight { Haptics.success() } else { Haptics.failure() }
    }

    /// Whatever has no answer yet counts as if every answer had been tried.
    private func stopHere() {
        while tries.count < spot.rounds.count { tries.append(tries.count == round && isAnswered ? chosen.count : spot.rounds[tries.count].options.count) }
        finish(Take(score: Scoring.spot(tries: tries), notes: Review.spot(spot, tries: tries), picture: nil))
    }

    private func advance() {
        tries.append(chosen.count)
        if round + 1 < spot.rounds.count {
            round += 1
            chosen = []
            last = nil
            flipped = false
        } else {
            finish(Take(score: Scoring.spot(tries: tries), notes: Review.spot(spot, tries: tries), picture: nil))
        }
    }
}
