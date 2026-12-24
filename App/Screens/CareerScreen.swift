import StudioCore
import SwiftUI

/// The end credits of a film nobody has made yet. Every vacant line is a job to learn.
struct CareerScreen: View {
    @Environment(Game.self) private var game

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        VStack(spacing: px(6)) {
                            Text("Crew").font(.title(34)).accessibilityAddTraits(.isHeader)
                            Text("\(game.progress.earned.count) of \(Role.all.count) credits earned").font(.label(16)).foregroundStyle(Theme.dim)
                        }
                        .padding(.top, px(34)).padding(.bottom, px(26))
                        ForEach(Department.allCases) { department in
                            let roles = Role.all.filter { $0.department == department }
                            Text(department.name).font(.title(19)).foregroundStyle(Theme.paper(department)).padding(.top, px(24)).padding(.bottom, px(6)).accessibilityAddTraits(.isHeader)
                            ForEach(roles) { role in CreditLine(role: role).padding(.horizontal, Device.canPoint ? 0 : px(240)).id(role.id) }
                        }
                        Color.clear.frame(height: px(110))
                    }
                    .frame(maxWidth: .infinity)
                }
                .onAppear { if let next = game.progress.next, !game.progress.records.isEmpty { proxy.scrollTo(next.role, anchor: .center) } }
            }
            BackButton().padding(px(16))
            if let next = game.progress.next {
                HStack {
                    Spacer()
                    VStack {
                        Spacer()
                        ActionButton(title: "Next: \(next.title)", symbol: "play.fill") { game.path.append(.lesson(next.id)) }.accessibilityIdentifier("next")
                    }
                    .remoteRegion(fills: false)
                }
                .padding(px(20))
            }
        }
        .background(Theme.black)
        .onAppear { game.sound.ambience(set: nil) }
    }
}

private struct CreditLine: View {
    @Environment(Game.self) private var game
    var role: Role

    var body: some View {
        let hasEarned = game.progress.hasEarned(role.id), share = game.progress.share(of: role.id), lessons = Lesson.lessons(for: role.id)
        Button { game.path.append(.role(role.id)) } label: {
            HStack(alignment: .firstTextBaseline, spacing: px(22)) {
                Text(role.credit).foregroundStyle(hasEarned ? .white.opacity(0.75) : .white.opacity(0.6)).frame(maxWidth: .infinity, alignment: .trailing).multilineTextAlignment(.trailing)
                HStack(spacing: px(12)) {
                    if hasEarned {
                        Text(game.playerName).foregroundStyle(.white)
                    } else {
                        // One frame of film for each lesson.
                        HStack(spacing: px(4)) {
                            ForEach(lessons) { lesson in
                                RoundedRectangle(cornerRadius: 1.5).fill(game.progress.isPassed(lesson.id) ? AnyShapeStyle(Theme.lamp) : AnyShapeStyle(.clear))
                                    .overlay(RoundedRectangle(cornerRadius: 1.5).stroke(.white.opacity(game.progress.isPassed(lesson.id) ? 0 : 0.35))).frame(width: px(15), height: px(11))
                            }
                        }
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.title(20)).padding(.horizontal, px(24)).frame(minHeight: px(46)).contentShape(.rect)
        }
        .buttonStyle(Press())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(role.title). \(hasEarned ? "Credit earned" : "\(Int(share * Double(lessons.count))) of \(lessons.count) lessons passed")")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("role.\(role.id)")
    }
}

/// The job, on its department's paper.
struct RoleScreen: View {
    @Environment(Game.self) private var game
    var role: Role

    var body: some View {
        let lessons = Lesson.lessons(for: role.id)
        ZStack(alignment: .topLeading) {
            ScrollView {
                Paper(colour: Theme.paper(role.department)) {
                    VStack(alignment: .leading, spacing: px(18)) {
                        VStack(alignment: .leading, spacing: px(6)) {
                            Text(role.department.name).font(.label(15)).opacity(0.65)
                            Text(role.title).font(.title(34)).accessibilityAddTraits(.isHeader)
                            Text(role.pitch).font(.script(17)).fixedSize(horizontal: false, vertical: true)
                        }
                        VStack(spacing: 0) {
                            ForEach(lessons) { lesson in
                                Button { game.path.append(.lesson(lesson.id)) } label: {
                                    HStack(spacing: px(14)) {
                                        Image(systemName: lesson.symbol).font(.symbol(18)).frame(width: px(28)).opacity(0.75)
                                        Text(lesson.title).font(.label(19)).multilineTextAlignment(.leading)
                                        Spacer()
                                        if game.progress.isPassed(lesson.id) {
                                            PaperStars(count: game.progress.stars(lesson.id))
                                        } else {
                                            Image(systemName: "arrow.right").font(.symbol(15, .semibold))
                                        }
                                    }
                                    .frame(minHeight: px(52)).contentShape(.rect)
                                }
                                .buttonStyle(Press())
                                .accessibilityIdentifier("lesson.\(lesson.id)")
                                Rectangle().fill(Theme.ink.opacity(0.18)).frame(height: px(1))
                            }
                        }
                        if game.progress.hasEarned(role.id) {
                            Text("Your name is in the credits. Every film you make from now on says so.").font(.script(15))
                        }
                    }
                }
                .frame(maxWidth: px(660)).padding(.vertical, px(26)).padding(.horizontal, px(74))
                .frame(maxWidth: .infinity)
            }
            BackButton().padding(px(16))
        }
        .background(Theme.black)
    }
}

struct PaperStars: View {
    var count: Int
    var body: some View {
        HStack(spacing: px(3)) { ForEach(0 ..< 3, id: \.self) { Image(systemName: $0 < count ? "star.fill" : "star").font(.symbol(13)).opacity($0 < count ? 0.9 : 0.3) } }
            .accessibilityElement().accessibilityLabel("\(count) of 3 stars")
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
        }
    }
}
