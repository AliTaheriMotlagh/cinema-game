import SoundLab
import StudioCore
import SwiftUI
import Wording

/// Somebody rings while the film is being made. There is no clock here: a film takes longer than a day, and so may an answer.
struct CallScreen: View {
    @Environment(Game.self) private var game
    @Environment(\.room) private var room
    var film: UUID
    var job: FilmProject.Job
    @State private var choice: Int?
    @State private var change: Effect?

    private var isWide: Bool { room.width > room.height * 1.15 }

    var body: some View {
        ZStack {
            Theme.black.ignoresSafeArea()
            if let project = game.film(film) {
                DecisionDesk(book: project.ledger, change: change, isWide: isWide) {
                    if change == nil { CallWords(dilemma: job.call, isWide: isWide) { EmptyView() } } else { AnswerWords(dilemma: job.call, choice: choice, isWide: isWide) }
                } answers: {
                    if change == nil { CallChoices(dilemma: job.call, turn: project.done.count) { decide(project, $0) } } else {
                        VStack(alignment: .leading, spacing: px(16)) {
                            Wisdom(dilemma: job.call) { if !game.path.isEmpty { game.path.removeLast() } }
                            // It has happened to others as well, and one can go and see how it ended.
                            if let homage = Homage.of(.call(job.rawValue)) { HomageCard(homage: homage) }
                        }
                    }
                }
            }
        }
        .animation(.easeOut(duration: 0.3), value: change)
        .onAppear { game.sound.play(job.call.channel == .telephone ? .switch : job.call.channel.sound, gain: 0.6) }
    }

    private func decide(_ project: FilmProject, _ index: Int) {
        var new = project
        choice = index
        change = new.answer(job, with: index)
        game.store(new)
        Haptics.verdict((change?.sum ?? 0) > 0)
    }
}
