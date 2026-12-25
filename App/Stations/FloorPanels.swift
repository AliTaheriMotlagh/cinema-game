import StudioCore
import SwiftUI
import Wording

/// What is left of the day.
struct DayClock: View {
    var day: ShootingDay

    private var isLate: Bool { day.minutesLeft < 30 }

    var body: some View {
        let left = day.minutesLeft, share = Double(left) / Double(max(day.lesson.minutes, 1))
        HStack(spacing: px(9)) {
            if let hour = day.hour {
                Image(systemName: "sun.horizon.fill").font(.symbol(15)).foregroundStyle(Theme.lamp)
                Text(numerals(String(format: "%d:%02d", Int(hour), Int(hour * 60) % 60))).font(.gear(18)).foregroundStyle(Theme.lamp)
            }
            Text(left < 60 ? say("\(left) min left") : say("\(left / 60) h \(left % 60) min left")).font(.gear(18)).foregroundStyle(isLate ? Theme.record : .white).contentTransition(.numericText()).fixedSize()
            Capsule().fill(.white.opacity(0.2)).frame(width: px(70), height: px(5)).overlay(alignment: .leading) { Capsule().fill(isLate ? Theme.record : Theme.lamp).frame(width: px(70) * share, height: px(5)) }
        }
        .monitorPanel(9).animation(.easeOut(duration: 0.3), value: left)
        .accessibilityElement(children: .ignore).accessibilityLabel(say("\(left) minutes left")).accessibilityIdentifier("clock")
    }
}

/// What the scene has to do, and how the two people who have to do it are holding up.
struct AimList: View {
    var day: ShootingDay
    var names: [String: String]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: px(9)) {
                ForEach(Array(day.lesson.aims.enumerated()), id: \.offset) { _, aim in
                    let share = aim.check(day.reading, in: day.script), isMet = day.isMet(aim)
                    HStack(alignment: .firstTextBaseline, spacing: px(9)) {
                        ZStack {
                            Circle().stroke(.white.opacity(0.3), lineWidth: px(2))
                            Circle().trim(from: 0, to: share).stroke(isMet ? Theme.good : Theme.lamp, style: StrokeStyle(lineWidth: px(2), lineCap: .round)).rotationEffect(.degrees(-90))
                            if isMet { Image(systemName: "checkmark").font(.symbol(7, .black)).foregroundStyle(Theme.good) }
                        }
                        .frame(width: px(14), height: px(14)).alignmentGuide(.firstTextBaseline) { $0[.bottom] - px(2) }
                        Text(aim.text.said).font(.label(14)).foregroundStyle(isMet ? .white.opacity(0.7) : .white).fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .ignore).accessibilityLabel(aim.text.said).accessibilityValue(isMet ? say("There") : say("Not yet"))
                }
                Rectangle().fill(Theme.line).frame(height: 1)
                ForEach(day.players.values.sorted { $0.part < $1.part }, id: \.part) { player in
                    HStack(alignment: .top, spacing: px(9)) {
                        VStack(alignment: .leading, spacing: px(1)) {
                            Text(names[player.part] ?? "").font(.label(14))
                            Text(player.temper.note.said).font(.label(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: px(4)) {
                            Meter(value: player.quality)
                            HStack(spacing: px(3)) {
                                ForEach(0 ..< max(ShootingDay.notesAtOnce, player.carrying), id: \.self) { i in
                                    Image(systemName: i < player.carrying ? "note.text" : "square.dashed").font(.symbol(11)).foregroundStyle(i >= ShootingDay.notesAtOnce ? Theme.record : i < player.carrying ? Theme.lamp : .white.opacity(0.3))
                                }
                            }
                        }
                    }
                    .accessibilityElement(children: .ignore).accessibilityLabel(names[player.part] ?? "").accessibilityValue(say("\(Int(player.quality * 100)) percent. \(player.temper.note) Carrying \(player.carrying) of \(ShootingDay.notesAtOnce) notes"))
                }
            }
            .padding(px(12)).frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.never).scrollBounceBehavior(.basedOnSize).readByRemote().reads()
        .background(.black.opacity(0.68), in: .rect(cornerRadius: px(8))).overlay(RoundedRectangle(cornerRadius: px(8)).stroke(Theme.line))
    }

    private struct Meter: View {
        var value: Double
        var body: some View {
            HStack(spacing: px(2)) {
                ForEach(0 ..< 8, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1).fill(Double(i) / 8 < value ? (value > 0.85 ? Theme.good : value > 0.6 ? Theme.lamp : Theme.record) : .white.opacity(0.18)).frame(width: px(5), height: px(12))
                }
            }
        }
    }
}

/// The angles, what they cost from here, and what is already in the can.
struct ShotList: View {
    var day: ShootingDay
    var pictures: [AutoCrew.Angle: CGImage]
    var choose: (AutoCrew.Angle) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: px(5)) {
                ForEach(AutoCrew.Angle.allCases, id: \.self) { angle in row(angle) }
            }
            .padding(px(8))
        }
        .scrollIndicators(.never).reads()
        .background(.black.opacity(0.68), in: .rect(cornerRadius: px(8))).overlay(RoundedRectangle(cornerRadius: px(8)).stroke(Theme.line))
    }

    private func row(_ angle: AutoCrew.Angle) -> some View {
        let isHere = day.angle == angle, isDark = day.isDark(angle), print = day.prints[angle], isGood = print.map(day.isMatching) ?? false, isWanted = day.lesson.needs.contains(angle)
        let state = isDark ? say("No sky left") : print.map { isGood ? say("Take \($0.number) printed") : say("Played another way") } ?? (isHere ? say("Camera is here") : say("\(day.cost(of: angle)) min"))
        return Button { choose(angle) } label: {
            HStack(spacing: px(9)) {
                Group {
                    if let picture = pictures[angle] { Image(decorative: picture, scale: 1).resizable().scaledToFill() } else { Rectangle().fill(.white.opacity(0.08)) }
                }
                .frame(width: px(82), height: px(36)).clipShape(.rect(cornerRadius: px(3))).saturation(isDark ? 0 : 1).opacity(isDark ? 0.4 : 1)
                .overlay(RoundedRectangle(cornerRadius: px(3)).stroke(isGood ? Theme.good : isHere ? Theme.lamp : .clear, lineWidth: px(2)))
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: px(5)) {
                        Text(name(angle)).font(.label(14)).lineLimit(1).minimumScaleFactor(0.75)
                        if isWanted { Image(systemName: "scissors").font(.symbol(11)).foregroundStyle(isGood ? Theme.good : Theme.lamp) }
                    }
                    Text(state).font(.gear(14)).foregroundStyle(isGood ? Theme.good : print != nil || isDark ? Theme.record : Theme.dim)
                }
                Spacer(minLength: 0)
            }
            .padding(px(4)).background(isHere ? .white.opacity(0.14) : .clear, in: .rect(cornerRadius: px(5))).contentShape(.rect)
        }
        .buttonStyle(Press()).disabled(isDark)
        .accessibilityLabel(isWanted ? say("\(name(angle)). \(state). The editor needs it") : say("\(name(angle)). \(state)")).accessibilityAddTraits(isHere ? .isSelected : []).accessibilityIdentifier("shot.\(angle.rawValue)")
    }

    private func name(_ angle: AutoCrew.Angle) -> String {
        guard let part = angle.favours, let player = day.players[part] else { return angle == .master ? say("Wide") : say("Profile") }
        let first = CastMember.named(player.member).firstName
        return angle == .overA || angle == .overB ? say("Over, on \(first)") : say("Close, \(first)")
    }
}

/// Somebody needs an answer, now.
struct TroubleCard: View {
    @Environment(\.room) private var room
    var trouble: Trouble
    var answer: (Int) -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: px(13)) {
                    Text(trouble.who.said).font(.label(15)).foregroundStyle(Theme.lamp)
                    Text(trouble.text.said).font(.title(21)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    VStack(spacing: px(7)) {
                        ForEach(Array(trouble.answers.enumerated()), id: \.offset) { i, option in
                            Button { answer(i) } label: {
                                Text(option.text.said).font(.label(16)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, minHeight: px(44), alignment: .leading)
                                    .padding(.horizontal, px(14)).padding(.vertical, px(3)).background(Theme.key, in: .rect(cornerRadius: px(6))).contentShape(.rect)
                            }
                            .buttonStyle(Press()).accessibilityIdentifier("answer.\(i)")
                        }
                    }
                }
                .padding(px(20)).frame(maxWidth: px(560)).background(Theme.slate, in: .rect(cornerRadius: px(10))).overlay(RoundedRectangle(cornerRadius: px(10)).stroke(Theme.line))
                .padding(px(16)).frame(maxWidth: .infinity, minHeight: room.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .reads()
        .transition(.opacity)
        .onAppear { Haptics.failure() }
    }
}

/// The meter on the sound mixer's cart.
struct SoundBars: View {
    var level: () -> Double

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.08)) { _ in
            let now = level()
            HStack(spacing: px(2)) {
                Image(systemName: "mic.fill").font(.symbol(12)).foregroundStyle(Theme.dim).padding(.trailing, px(3))
                ForEach(0 ..< 14, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1).fill(Double(i) / 14 < now ? (i > 11 ? Theme.record : i > 8 ? Theme.lamp : Theme.good) : .white.opacity(0.15)).frame(width: px(5), height: px(14))
                }
            }
        }
        .monitorPanel(9).accessibilityHidden(true)
    }
}
