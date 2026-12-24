import FilmScience
import StageModel
import StudioCore
import SwiftUI

/// The production board: one strip for every job, on the paper of its department.
struct FilmScreen: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    var id: UUID
    @State private var title = ""
    @State private var isDeleting = false
    @FocusState private var isNaming: Bool

    private var isTight: Bool { room.isNarrow }

    var body: some View {
        if let film = game.film(id) {
            ZStack(alignment: .topLeading) {
                ScrollView {
                    let layout = isTight ? AnyLayout(VStackLayout(alignment: .leading, spacing: px(18))) : AnyLayout(HStackLayout(alignment: .top, spacing: px(26)))
                    layout {
                        front(film)
                        board(film)
                    }
                    .padding(.leading, px(isTight ? 20 : 74)).padding(.trailing, px(20)).padding(.top, px(isTight ? 74 : 20)).padding(.bottom, px(30))
                }
                BackButton().padding(px(16))
            }
            .background(Theme.black)
            .onAppear { title = film.title; game.sound.ambience(set: nil) }
            .confirmationDialog("Delete “\(film.title)”? The film cannot be brought back.", isPresented: $isDeleting, titleVisibility: .visible) {
                Button("Delete the film", role: .destructive) { game.path.removeLast(); game.delete(film) }
            }
        }
    }

    private func front(_ film: FilmProject) -> some View {
        let wide = px(isTight ? 150 : 190)
        return VStack(alignment: .leading, spacing: px(12)) {
            Poster(film: film).frame(width: wide, height: wide * 1.5)
            TextField("Title", text: $title).font(.title(22)).focused($isNaming).submitLabel(.done).autocorrectionDisabled()
                .frame(width: px(230)).frame(minHeight: px(44)).inkWhenLit(isNaming).comesLast().accessibilityIdentifier("filmTitle")
                .onSubmit { rename(film) }.onChange(of: isNaming) { if !isNaming { rename(film) } }
            Text(film.script.logline).font(.script(14)).foregroundStyle(Theme.dim).frame(width: px(230), alignment: .leading).fixedSize(horizontal: false, vertical: true)
            ActionButton(title: film.premiere == nil ? "Premiere" : "Watch the film", symbol: "play.fill") { game.path.append(.premiere(id)) }.accessibilityIdentifier("premiere")
            if film.done.count < FilmProject.Job.allCases.count {
                Text("The company does every job you leave open.").font(.label(13)).foregroundStyle(Theme.dim).frame(width: px(230), alignment: .leading).fixedSize(horizontal: false, vertical: true)
            }
            QuietButton(title: "Delete", symbol: "trash") { isDeleting = true }.accessibilityIdentifier("deleteFilm")
        }
    }

    private func rename(_ film: FilmProject) {
        let name = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(48))
        guard !name.isEmpty, name != film.title else { title = film.title; return }
        var new = film
        new.title = name
        title = name
        game.store(new)
    }

    private func board(_ film: FilmProject) -> some View {
        VStack(spacing: px(5)) {
            RuleStrip(film: film)
            ForEach(FilmProject.Job.allCases) { job in
                Strip(film: film, job: job)
            }
        }
        .frame(maxWidth: px(620))
    }
}

/// What the film forbids itself, chosen before anybody starts to work.
private struct RuleStrip: View {
    @Environment(Game.self) private var game
    var film: FilmProject

    var body: some View {
        VStack(alignment: .leading, spacing: px(6)) {
            Text("A rule for this film").font(.label(16))
            Choices(options: [(nil, "None")] + Rule.allCases.map { ($0, $0.name) }, selection: Binding(get: { film.rule }, set: { rule in
                var new = film
                new.obey(rule)
                game.store(new)
            }))
            Text(film.rule?.note ?? "Everything is allowed. That is not always a help.").font(.script(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("rule")
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, px(8))
    }
}

/// A reminder of the rule, at the place where it hurts.
struct RuleNote: View {
    var text: String

    var body: some View {
        Label(text, systemImage: "hand.raised").font(.label(13)).foregroundStyle(Theme.lamp).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("ruleNote")
    }
}

/// One job on the board.
private struct Strip: View {
    @Environment(Game.self) private var game
    var film: FilmProject
    var job: FilmProject.Job

    var body: some View {
        let isMine = film.isPlayers(job)
        HStack(spacing: px(4)) {
            Button { game.path.append(.job(film.id, job)) } label: {
                HStack(spacing: px(14)) {
                    Image(systemName: job.symbol).font(.symbol(18)).frame(width: px(28)).opacity(0.75)
                    VStack(alignment: .leading, spacing: px(1)) {
                        Text(job.title).font(.label(18))
                        Text(film.summary(of: job)).font(.script(13)).opacity(0.75).lineLimit(1)
                    }
                    Spacer(minLength: px(8))
                    Text(isMine ? game.playerName : "The Company").font(.title(15)).opacity(isMine ? 1 : 0.55).lineLimit(1)
                }
                .foregroundStyle(Theme.ink).padding(.horizontal, px(14)).frame(minHeight: px(52)).background(Theme.paper(job.department).opacity(isMine ? 1 : 0.62), in: .rect(cornerRadius: px(3))).contentShape(.rect)
            }
            .buttonStyle(Press())
            .accessibilityElement(children: .ignore).accessibilityLabel("\(job.title), \(isMine ? "done by you" : "left to the company"). \(film.summary(of: job))").accessibilityAddTraits(.isButton).accessibilityIdentifier("job.\(job.rawValue)")
            if isMine {
                MonitorButton(symbol: "arrow.uturn.backward", label: "Give \(job.title) back to the company") {
                    var new = film
                    new.leaveToCrew(job)
                    game.store(new)
                }
                .accessibilityIdentifier("return.\(job.rawValue)")
            }
        }
    }
}

extension FilmProject.Job {
    var symbol: String {
        switch self {
        case .casting: "person.2"
        case .design: "paintbrush"
        case .direction: "megaphone"
        case .lighting: "lightbulb"
        case .camera: "video"
        case .editing: "scissors"
        case .sound: "waveform"
        case .music: "music.note"
        case .colour: "camera.filters"
        case .release: "ticket"
        }
    }

    var department: Department { Role.named(roles[0]).department }

    /// What the job is for, in a line.
    var brief: String {
        switch self {
        case .casting: "Find faces that belong in the script."
        case .design: "Paint, dress and strip the set until it tells the truth."
        case .direction: "Place the actors, set how big they play it, and rehearse."
        case .lighting: "Give each scene its light, and set the stop for it."
        case .camera: "Pick an angle, roll, and operate the take yourself."
        case .editing: "Cut between the angles while the scene plays."
        case .sound: "Balance the voices, the room, the steps and the music."
        case .music: "Shape the score against the picture."
        case .colour: "Give the whole film one look."
        case .release: "Choose the poster and how the film meets its audience."
        }
    }
}

extension FilmProject {
    /// Where a job stands, in a few words.
    func summary(of job: Job) -> String {
        func count(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \(n == 1 ? one : many)" }
        switch job {
        case .casting: return cast.keys.sorted().compactMap { cast[$0].map { CastMember.named($0).name } }.joined(separator: ", ")
        case .design:
            let struck = scenes.map(\.state.struck.count).reduce(0, +), painted = Set(scenes.flatMap(\.state.paint.keys)).count
            return struck + painted == 0 ? "As it was found" : "\(count(painted, "surface", "surfaces")) painted, \(count(struck, "piece", "pieces")) struck"
        case .direction:
            let level = scenes.map(\.intensity).reduce(0, +) / Double(max(scenes.count, 1))
            let names = scenes.map { work in work.eyes.flatMap { cast[$0] }.map { CastMember.named($0).name.components(separatedBy: " ")[0] } ?? "nobody" }
            let side = Set(names).count == 1 ? names[0] == "nobody" ? ", on nobody’s side" : ", on \(names[0])’s side" : ""
            return (level < 0.85 ? "Played quietly" : level > 1.15 ? "Played big" : "Played as written") + side
        case .lighting:
            let lamps = scenes.map(\.state.lights.count).reduce(0, +)
            return scenes.contains(where: \.needsLight) ? "Not lit yet" : lamps == 0 ? "Daylight" : count(lamps, "lamp", "lamps")
        case .camera:
            let shots = scenes.flatMap(\.shots), mine = shots.count(where: \.isPlayers)
            return shots.isEmpty ? "Nothing shot yet" : mine == 0 ? count(shots.count, "angle", "angles") : "\(count(shots.count, "angle", "angles")), \(mine) yours"
        case .editing: return scenes.allSatisfy(\.cuts.isEmpty) ? "Nothing cut yet" : count(scenes.map(\.cuts.count).reduce(0, +), "cut", "cuts")
        case .sound: return "Music \(String(format: "%+.0f", mix.music)) dB under the voices"
        case .music: return "\(Int(music.tempo)) beats a minute, \(music.minor > 0.5 ? "minor" : "major")"
        case .colour: return "\(FilmLook.named(grade.look).name), \(Int(grade.lookStrength * 100))%"
        case .release: return campaign.name
        }
    }
}
