import StudioCore
import SwiftUI
import Wording

/// The end credits of a film nobody has made yet. Every vacant line is a job to learn.
struct CareerScreen: View {
    @Environment(Game.self) private var game
    @Environment(\.wings) private var wings
    @Environment(\.room) private var room

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        VStack(spacing: px(room.isShallow ? 1 : 6)) {
                            Text(say("The whole crew")).font(.title(room.isShallow ? 26 : 34)).accessibilityAddTraits(.isHeader)
                            Text(say("Touch a job to learn it. Every little box is one lesson.")).font(.label(16)).foregroundStyle(.white.opacity(0.85)).multilineTextAlignment(.center)
                            Text(say("\(game.progress.earned.count) of \(Role.all.count) credits earned")).font(.label(14)).foregroundStyle(Theme.dim)
                        }
                        .padding(.horizontal, px(20)).padding(.top, px(!Device.canPoint ? 34 : room.isShallow ? 0 : 14)).padding(.bottom, px(room.isShallow ? 0 : 20))
                        ForEach(Department.allCases) { department in
                            let roles = Role.all.filter { $0.department == department }
                            Text(department.name.said).font(.title(19)).foregroundStyle(Theme.paper(department)).padding(.top, px(room.isShallow ? 14 : 24)).padding(.bottom, px(room.isShallow ? 0 : 6)).accessibilityAddTraits(.isHeader).id("department.\(department.id)")
                            ForEach(roles) { role in CreditLine(role: role).padding(.horizontal, Device.canPoint ? 0 : px(240)).id(role.id) }
                        }
                        Color.clear.frame(height: px(110))
                    }
                    .frame(maxWidth: .infinity)
                }
                .safeAreaInset(edge: .top, spacing: 0) { if Device.canPoint { departments(proxy) } }
                .onAppear {
                    // Back to the job one comes from, and otherwise to the one that comes next.
                    if case let .role(id) = game.marks[game.path] { proxy.scrollTo(id, anchor: .center) } else if let next = game.progress.next, !game.progress.records.isEmpty { proxy.scrollTo(next.role, anchor: .center) }
                }
            }
            BackButton().inCorner()
            if let next = game.progress.next {
                HStack {
                    Spacer()
                    VStack {
                        Spacer()
                        ActionButton(title: say("Next: \(next.title)"), symbol: "play.fill") { game.path.append(.lesson(next.id)) }.accessibilityIdentifier("next").comesFirst(game.marks[game.path] == nil)
                    }
                    .remoteRegion(fills: false)
                }
                .padding(.horizontal, px(20)).padding(.bottom, px(room.isShallow ? 12 : 20))
                // The list goes out under the button, and does not run into it.
                .background(alignment: .bottom) { LinearGradient(colors: [.clear, .black.opacity(0.92)], startPoint: .top, endPoint: .bottom).frame(height: px(96)).ignoresSafeArea().allowsHitTesting(false) }
            }
        }
        .background(Theme.black)
        .onAppear { game.sound.ambience(set: nil) }
    }

    /// Forty jobs are a long list. A touch on a department goes straight to it.
    private func departments(_ list: ScrollViewProxy) -> some View {
        Choices<Department?>(options: Department.allCases.map { ($0, $0.name) }, selection: Binding { nil } set: { new in
            if let new { withAnimation { list.scrollTo("department.\(new.id)", anchor: .top) } }
        })
        // The way out stands before it.
        .padding(.leading, px(68) - min(wings, px(52))).padding(.trailing, px(14)).padding(.vertical, px(12)).background(Theme.black.opacity(0.92))
    }
}

private struct CreditLine: View {
    @Environment(Game.self) private var game
    var role: Role

    var body: some View {
        let hasEarned = game.progress.hasEarned(role.id), share = game.progress.share(of: role.id), lessons = Lesson.lessons(for: role.id)
        Button { game.path.append(.role(role.id)) } label: {
            HStack(alignment: .firstTextBaseline, spacing: px(22)) {
                Text(role.credit.said).foregroundStyle(hasEarned ? .white.opacity(0.75) : .white.opacity(0.6)).frame(maxWidth: .infinity, alignment: .trailing).multilineTextAlignment(.trailing)
                HStack(spacing: px(12)) {
                    if hasEarned {
                        Text(game.playerName).foregroundStyle(.white)
                    } else {
                        // One frame of film for each lesson. A long road runs over several lines.
                        Flow(spacing: px(4)) {
                            ForEach(lessons) { lesson in
                                RoundedRectangle(cornerRadius: 1.5).fill(game.progress.isPassed(lesson.id) ? AnyShapeStyle(Theme.lamp) : AnyShapeStyle(.clear))
                                    .overlay(RoundedRectangle(cornerRadius: 1.5).stroke(.white.opacity(game.progress.isPassed(lesson.id) ? 0 : 0.35))).frame(width: px(15), height: px(11))
                            }
                        }
                        .alignmentGuide(.firstTextBaseline) { _ in px(10) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.title(20)).padding(.horizontal, px(24)).frame(minHeight: px(46)).contentShape(.rect)
        }
        .buttonStyle(Press())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hasEarned ? say("\(role.title). Credit earned") : say("\(role.title). \(Int((share * Double(lessons.count)).rounded())) of \(lessons.count) lessons passed"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("role.\(role.id)")
    }
}

/// The job, on its department's paper.
struct RoleScreen: View {
    @Environment(Game.self) private var game
    var role: Role

    var body: some View {
        let chapters = Chapter.path(of: role.id)
        ZStack(alignment: .topLeading) {
            ScrollViewReader { proxy in
                ScrollView {
                    Paper(colour: Theme.paper(role.department)) {
                        VStack(alignment: .leading, spacing: px(18)) {
                            VStack(alignment: .leading, spacing: px(6)) {
                                Text(role.department.name.said).font(.label(15)).opacity(0.65)
                                Text(role.title.said).font(.title(34)).accessibilityAddTraits(.isHeader)
                                Text(role.pitch.said).font(.script(17)).fixedSize(horizontal: false, vertical: true)
                            }
                            if let shift = Shift.named(role.id) { DayCard(shift: shift) }
                            tools
                            if let chapters {
                                ForEach(Array(chapters.enumerated()), id: \.element.id) { i, chapter in
                                    VStack(alignment: .leading, spacing: px(3)) {
                                        HStack(alignment: .firstTextBaseline, spacing: px(12)) {
                                            Text(numeral(i + 1)).font(.gear(22)).frame(width: px(28), alignment: .leading)
                                            Text(chapter.title.said).font(.title(21))
                                        }
                                        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                                        Text(chapter.line.said).font(.script(14)).opacity(0.85).fixedSize(horizontal: false, vertical: true).padding(.leading, px(40)).padding(.bottom, px(4))
                                        list(chapter.lessons.compactMap(Lesson.named))
                                    }
                                    .padding(.top, px(6)).id(chapter.id)
                                }
                            } else {
                                list(Lesson.lessons(for: role.id))
                            }
                            if game.progress.hasEarned(role.id) {
                                Text(say("Your name is in the credits. Every film you make from now on says so.")).font(.script(15))
                            }
                        }
                    }
                    .frame(maxWidth: px(660)).padding(.vertical, px(26)).padding(.horizontal, px(74))
                    .frame(maxWidth: .infinity)
                }
                .onAppear {
                    if case let .lesson(id) = game.marks[game.path] { return proxy.scrollTo(id, anchor: .center) }
                    // A long road opens where the player stopped.
                    guard let chapters, let here = chapters.first(where: { $0.lessons.contains { !game.progress.isPassed($0) } }), here.id != chapters[0].id else { return }
                    proxy.scrollTo(here.id, anchor: .top)
                }
            }
            BackButton().inCorner()
        }
        .background(Theme.black)
    }

    /// What somebody in this job has in their hands. Everything stands in the rental house, to be taken apart.
    @ViewBuilder private var tools: some View {
        let things = Equipment.used(by: role.id)
        if !things.isEmpty {
            VStack(alignment: .leading, spacing: px(8)) {
                Text(say("What you work with")).font(.label(15)).opacity(0.7).accessibilityAddTraits(.isHeader)
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: px(9)) {
                        ForEach(things) { thing in
                            Button { game.path.append(.item(thing.id)); Haptics.click() } label: {
                                VStack(alignment: .leading, spacing: px(4)) {
                                    GearPhoto(item: thing.id, model: thing.models[0].id).clipShape(.rect(cornerRadius: px(4)))
                                    Text(thing.name.said).font(.label(12.5)).lineLimit(2).multilineTextAlignment(.leading)
                                }
                                .frame(width: px(112)).contentShape(.rect)
                            }
                            .buttonStyle(Press()).padding(Device.canPoint ? 0 : px(6)).accessibilityElement(children: .ignore).accessibilityLabel(thing.name.said).accessibilityAddTraits(.isButton).accessibilityIdentifier("tool.\(thing.id)")
                        }
                    }
                }
                // The row ends where the paper ends. A lit thing grows a little, and has room for that inside.
                .scrollIndicators(.never)
            }
        }
    }

    private func list(_ lessons: [Lesson]) -> some View {
        VStack(spacing: 0) {
            ForEach(lessons) { lesson in
                Button { game.path.append(.lesson(lesson.id)) } label: {
                    HStack(spacing: px(14)) {
                        Image(systemName: lesson.symbol).font(.symbol(18)).frame(width: px(28)).opacity(0.75)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(lesson.title.said).font(.label(19)).multilineTextAlignment(.leading)
                            // On somebody else's road it helps to know whose job this is.
                            if lesson.role != role.id { Text(Role.named(lesson.role).title.said).font(.label(13)).opacity(0.6) }
                        }
                        Spacer()
                        if game.progress.isPassed(lesson.id) {
                            PaperStars(count: game.progress.stars(lesson.id))
                        } else {
                            Image(systemName: "arrow.forward").font(.symbol(15, .semibold))
                        }
                    }
                    .frame(minHeight: px(52)).contentShape(.rect)
                }
                .buttonStyle(Press())
                .accessibilityIdentifier("lesson.\(lesson.id)")
                Rectangle().fill(Theme.ink.opacity(0.18)).frame(height: px(1))
            }
        }
    }
}

/// The way onto the set: a day in this job, with everything that goes wrong in one.
private struct DayCard: View {
    @Environment(Game.self) private var game
    var shift: Shift

    var body: some View {
        Button { game.path.append(.shift(shift.role)) } label: {
            HStack(spacing: px(14)) {
                Image(systemName: "sun.horizon.fill").font(.symbol(20)).frame(width: px(30)).foregroundStyle(Theme.lamp)
                VStack(alignment: .leading, spacing: px(2)) {
                    Text(say("A day on the job")).font(.label(13)).foregroundStyle(.white.opacity(0.75))
                    Text(shift.title.said).font(.label(19)).foregroundStyle(.white).multilineTextAlignment(.leading)
                }
                Spacer(minLength: px(8))
                if game.progress.attempts(shift.id) > 0 { Stars(count: game.progress.stars(shift.id), size: 14) } else { Image(systemName: "arrow.forward").font(.symbol(15, .semibold)).foregroundStyle(.white) }
            }
            .padding(.horizontal, px(16)).frame(minHeight: px(62)).background(Theme.ink, in: .rect(cornerRadius: px(5))).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityIdentifier("shift.\(shift.role)")
    }
}

struct PaperStars: View {
    var count: Int
    var body: some View {
        HStack(spacing: px(3)) { ForEach(0 ..< 3, id: \.self) { Image(systemName: $0 < count ? "star.fill" : "star").font(.symbol(13)).opacity($0 < count ? 0.9 : 0.3) } }
            .accessibilityElement().accessibilityLabel(say("\(count) of 3 stars"))
    }
}

extension Lesson {
    var symbol: String {
        switch activity {
        case .stage: "camera.aperture"
        case .cue: "hand.tap"
        case .follow: "scope"
        case .board: "rectangle.stack"
        case .mix: "slider.horizontal.3"
        case .spot: "eye"
        case .floor: "megaphone"
        }
    }
}
