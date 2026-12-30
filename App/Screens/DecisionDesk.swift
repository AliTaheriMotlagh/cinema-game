import SoundLab
import StudioCore
import SwiftUI
import Wording

/// The words on one side and what to do about them on the other, or one above the other where the screen is tall.
struct DecisionDesk<Words: View, Answers: View>: View {
    @Environment(\.room) private var room
    var book: DayBook
    var change: Effect?
    var isWide: Bool
    @ViewBuilder var words: Words
    @ViewBuilder var answers: Answers

    var body: some View {
        VStack(spacing: px(10)) {
            HStack(alignment: .center, spacing: px(10)) {
                BackButton(symbol: "xmark")
                Spacer(minLength: 0)
                Gauges(book: book, change: change)
            }
            .remoteRegion()
            ScrollView {
                let layout = isWide ? AnyLayout(HStackLayout(alignment: .center, spacing: px(26))) : AnyLayout(VStackLayout(alignment: .leading, spacing: px(22)))
                layout {
                    words.frame(maxWidth: .infinity, alignment: .leading)
                    answers.frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: px(isWide ? 1040 : 640)).padding(.vertical, px(6)).frame(maxWidth: .infinity, minHeight: max(0, room.height - px(76)))
            }
            .scrollIndicators(.never).scrollBounceBehavior(.basedOnSize).scrollClipDisabled(!Device.canPoint).remoteRegion()
        }
        .padding(.horizontal, px(14)).padding(.vertical, px(8))
        .reads()
    }
}

/// Time, money, crew, film: what is left of each.
struct Gauges: View {
    var book: DayBook
    var change: Effect?

    var body: some View {
        HStack(spacing: px(12)) {
            ForEach(DayBook.Gauge.allCases, id: \.self) { gauge in
                let level = book.level(gauge), step = change.map { gauge.part(of: $0) } ?? 0
                VStack(alignment: .leading, spacing: px(4)) {
                    HStack(spacing: px(5)) {
                        Image(systemName: gauge.symbol).font(.symbol(12, .semibold)).foregroundStyle(level <= 20 ? Theme.record : .white.opacity(0.85))
                        Text(gauge.name.said).font(.label(12)).foregroundStyle(Theme.dim).lineLimit(1)
                        Spacer(minLength: 0)
                        if step != 0 { Text(numeral(Double(step), digits: 0, isSigned: true)).font(.gear(15)).foregroundStyle(step > 0 ? Theme.good : Theme.record).transition(.opacity) }
                    }
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.16))
                            Capsule().fill(level <= 20 ? Theme.record : level <= 40 ? Theme.lamp : Theme.good).frame(width: max(px(4), g.size.width * CGFloat(level) / 100))
                        }
                    }
                    .frame(height: px(5))
                }
                .frame(width: px(94))
                .accessibilityElement().accessibilityLabel(gauge.name.said).accessibilityValue(step == 0 ? say("\(level) of 100") : say("\(level) of 100, changed by \(Double(step), digits: 0, isSigned: true)"))
            }
        }
        .padding(.horizontal, px(12)).padding(.vertical, px(8)).background(.black.opacity(0.55), in: .rect(cornerRadius: px(8)))
        .animation(.easeOut(duration: 0.7), value: book)
    }
}

/// How long there is left to decide.
struct ClockFace: View {
    var left: Double
    var full: Double

    var body: some View {
        let share = full > 0 ? left / full : 0, isLate = left < 10
        ZStack {
            Circle().stroke(.white.opacity(0.18), lineWidth: px(3))
            Circle().trim(from: 0, to: share).stroke(isLate ? Theme.record : .white, style: StrokeStyle(lineWidth: px(3), lineCap: .round)).rotationEffect(.degrees(-90))
            Text(numeral(Int(left.rounded(.up)))).font(.gear(17)).foregroundStyle(isLate ? Theme.record : .white)
        }
        .frame(width: px(38), height: px(38)).accessibilityElement().accessibilityLabel(say("\(Int(left.rounded(.up))) seconds left"))
    }
}

/// The same clock for work on the set, where every corner of the glass is taken: a line that burns down along the top.
struct ClockLine: View {
    var left: Double
    var full: Double

    var body: some View {
        let share = full > 0 ? left / full : 0, isLate = left < 15
        ZStack(alignment: .top) {
            GeometryReader { g in Rectangle().fill(isLate ? Theme.record : Theme.lamp).frame(width: g.size.width * share, height: px(4)).frame(maxWidth: .infinity) }.frame(height: px(4)).ignoresSafeArea()
            if isLate { Text(numeral(Int(left.rounded(.up)))).font(.gear(64)).foregroundStyle(Theme.record).shadow(color: .black, radius: 8).padding(.top, px(58)) }
        }
        .frame(maxHeight: .infinity, alignment: .top).allowsHitTesting(false)
        .accessibilityElement().accessibilityLabel(say("\(Int(left.rounded(.up))) seconds left"))
    }
}

/// What went well and what did not, line by line.
struct Notes: View {
    var notes: [ReviewNote]

    var body: some View {
        VStack(alignment: .leading, spacing: px(8)) {
            ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                HStack(alignment: .firstTextBaseline, spacing: px(10)) {
                    Image(systemName: note.isGood ? "checkmark" : "xmark").font(.symbol(13, .bold)).foregroundStyle(note.isGood ? Theme.good : Theme.record)
                    Text(note.text).font(.label(16)).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

extension DayBook.Gauge {
    var symbol: String {
        switch self {
        case .time: "clock"
        case .money: "banknote"
        case .crew: "person.3.fill"
        case .film: "film"
        }
    }

    /// What it means when there is nothing left of it.
    var loss: Phrase {
        switch self {
        case .time: "The light has gone, and so has the time."
        case .money: "There is no money left for tomorrow."
        case .crew: "The crew has gone home, and not only for tonight."
        case .film: "There is nothing left that anybody would want to see."
        }
    }

    func part(of effect: Effect) -> Int {
        switch self {
        case .time: effect.time
        case .money: effect.money
        case .crew: effect.crew
        case .film: effect.film
        }
    }
}

// MARK: One call

/// Who wants something, and what.
struct CallWords<Clock: View>: View {
    @Environment(Game.self) private var game
    @Environment(\.accessibilityVoiceOverEnabled) private var isReadAloud
    var dilemma: Dilemma
    var isWide: Bool
    @ViewBuilder var clock: Clock

    var body: some View {
        let isSpeaking = game.voices.saying == dilemma.who
        VStack(alignment: .leading, spacing: px(10)) {
            HStack(spacing: px(10)) {
                Image(systemName: dilemma.channel.symbol).font(.symbol(17, .semibold)).foregroundStyle(Theme.lamp).symbolEffect(.pulse, isActive: isSpeaking)
                Text(dilemma.who.said).font(.label(16)).foregroundStyle(Theme.lamp)
                if !dilemma.speech.isEmpty, !isReadAloud, Device.canPoint {
                    Button { if isSpeaking { game.voices.hush() } else { game.voices.say(dilemma) }; Haptics.click() } label: {
                        Image(systemName: isSpeaking ? "speaker.wave.2.fill" : "arrow.counterclockwise").font(.symbol(13, .semibold)).foregroundStyle(Theme.lamp).frame(width: px(44), height: px(44)).contentShape(.circle)
                    }
                    .buttonStyle(Press(shape: .circle)).accessibilityLabel(say("Hear it again")).accessibilityIdentifier("hearAgain")
                }
                Spacer(minLength: px(8))
                clock
            }
            .onAppear { if !isReadAloud { game.voices.say(dilemma) } }
            .onDisappear { if game.voices.saying == dilemma.who { game.voices.hush() } }
            Text(dilemma.text.said).font(.prose(isWide ? 21 : 20)).lineSpacing(px(4)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityIdentifier("call")
        }
    }
}

/// The three things to say. They change places every time, and stay where they are while somebody reads them.
struct CallChoices: View {
    var dilemma: Dilemma
    var turn: Int
    var decide: (Int) -> Void

    var body: some View {
        let count = dilemma.choices.count
        VStack(spacing: px(9)) {
            ForEach(dilemma.choices.indices.map { ($0 + dilemma.text.count + turn) % count }, id: \.self) { i in
                Button { decide(i) } label: {
                    Text(dilemma.choices[i].title.said).font(.label(17)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: px(50), alignment: .leading).padding(.horizontal, px(15)).padding(.vertical, px(5))
                        .background(Theme.key, in: .rect(cornerRadius: px(7))).overlay(RoundedRectangle(cornerRadius: px(7)).stroke(Theme.line)).contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityIdentifier("choice.\(i)")
            }
        }
    }
}

/// What everybody sees at once.
struct AnswerWords: View {
    var dilemma: Dilemma
    var choice: Int?
    var isWide: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: px(12)) {
            if let choice {
                Text(dilemma.choices[choice].title.said).font(.label(16)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                Text(dilemma.choices[choice].after.said).font(.prose(isWide ? 21 : 20)).lineSpacing(px(4)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            } else {
                Text(say("Nobody decided. So the day decided for you.")).font(.title(21)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            }
        }
    }
}

/// What somebody who has seen it all would have weighed.
struct Wisdom: View {
    var dilemma: Dilemma
    var goOn: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: px(14)) {
            VStack(alignment: .leading, spacing: px(5)) {
                Text(say("From thirty years in the job")).font(.label(13)).foregroundStyle(Theme.lamp)
                Text(dilemma.wisdom.said).font(.label(16)).lineSpacing(px(2)).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(px(14)).background(Theme.key, in: .rect(cornerRadius: px(7)))
            ActionButton(title: "Go on", symbol: "arrow.forward", action: goOn).accessibilityIdentifier("goOn")
        }
    }
}

extension Dilemma.Channel {
    var symbol: String {
        switch self {
        case .telephone: "phone.fill"
        case .paper: "envelope.fill"
        case .person: "person.wave.2.fill"
        }
    }

    var sound: SoundKit.Effect {
        switch self {
        case .telephone: .telephone
        case .paper: .page2
        case .person: .radio
        }
    }
}
