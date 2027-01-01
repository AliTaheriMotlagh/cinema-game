import FilmScience
import StageModel
import StudioCore
import SwiftUI
import Wording

/// The production board: one strip for every job, on the paper of its department.
struct FilmScreen: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    var id: UUID
    @State private var title = ""
    @State private var isDeleting = false
    @State private var isMore = false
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
                BackButton().inCorner()
            }
            .background(Theme.black)
            .onAppear { title = film.title.said; game.sound.ambience(set: nil) }
            .confirmationDialog(say("Delete “\(film.title)”? The film cannot be brought back."), isPresented: $isDeleting, titleVisibility: .visible) {
                Button(say("Delete the film"), role: .destructive) { game.path.removeLast(); game.delete(film) }
            }
        }
    }

    /// The film itself: its name, its poster, and the button that shows it.
    private func front(_ film: FilmProject) -> some View {
        let wide = px(room.isShallow ? 112 : isTight ? 130 : 190)
        return VStack(alignment: .leading, spacing: px(room.isShallow ? 8 : 12)) {
            Poster(film: film).frame(width: wide, height: wide * 1.5)
            TextField(say("Title|of a film"), text: $title).font(.title(min(22, max(12, 450 / Double(max(title.count, 1)))))).fieldInABox().focused($isNaming).submitLabel(.done).autocorrectionDisabled()
                .frame(width: px(230)).frame(minHeight: px(44)).inkWhenLit(isNaming).comesLast().accessibilityIdentifier("filmTitle")
                .onSubmit { rename(film) }.onChange(of: isNaming) { if !isNaming { rename(film) } }
            ActionButton(title: film.premiere == nil ? say("Premiere") : say("Watch the film"), symbol: "play.fill") { game.path.append(.premiere(id)) }.accessibilityIdentifier("premiere")
            if film.done.count < FilmProject.Job.allCases.count {
                Text(say("The company does every job you leave open.")).font(.label(13)).foregroundStyle(Theme.dim).frame(width: px(230), alignment: .leading).fixedSize(horizontal: false, vertical: true)
            }
            Text(film.script.logline.said).font(.script(14)).foregroundStyle(Theme.dim).frame(width: px(230), alignment: .leading).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func rename(_ film: FilmProject) {
        let name = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(48))
        guard !name.isEmpty, name != film.title.said else { title = film.title.said; return }
        var new = film
        new.title = name
        new.own?.title = name
        title = name
        game.store(new)
    }

    /// What comes next stands on top. Below it are the jobs, in the order in which a film passes through them.
    private func board(_ film: FilmProject) -> some View {
        VStack(alignment: .leading, spacing: px(5)) {
            if film.premiere == nil, let job = film.ringing { Ringing(film: film, job: job) }
            if film.premiere == nil, let next = film.nextJob { NextStep(film: film, job: next) }
            if !film.isOwn, let homage = film.script.homage { Teacher(film: film, homage: homage).padding(.top, px(4)) }
            ForEach(FilmProject.Phase.allCases, id: \.self) { phase in
                HStack(spacing: px(8)) {
                    Text(phase.title.said).font(.label(16)).accessibilityAddTraits(.isHeader)
                    Text(phase.note.said).font(.label(13)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.8)
                }
                .padding(.top, px(12))
                if phase == .prepare, film.isOwn { PaperStrip(title: "The script", detail: say("\(film.script.scenes.count) scenes, about \(clock(film.script.length))"), symbol: "pencil.line", paper: .story, to: .script(film.id)).accessibilityIdentifier("script") }
                ForEach(phase.jobs) { Strip(film: film, job: $0) }
            }
            if film.isOwn { plan(film).padding(.top, px(12)) }
            more(film).padding(.top, px(14))
        }
        .frame(maxWidth: px(620))
    }

    /// Whoever wrote the film may want to shoot it one day.
    private func plan(_ film: FilmProject) -> some View {
        PaperStrip(title: "The plan for the real set", detail: say("Storyboard, light and power, days, lists"), symbol: "calendar.day.timeline.left", paper: .production, to: .plan(film.id)).accessibilityIdentifier("plan")
    }

    /// What a film can do without. It opens where somebody asks for it.
    @ViewBuilder private func more(_ film: FilmProject) -> some View {
        QuietButton(title: isMore ? "Less" : "More for this film", symbol: isMore ? "chevron.up" : "chevron.down") { withAnimation(.easeOut(duration: 0.2)) { isMore.toggle() } }.accessibilityIdentifier("moreFilm")
        if isMore {
            PaperStrip(title: "Camera test", detail: film.package.map { say("\(CameraPackage.values(.sensor)[$0[.sensor]]), \(CameraPackage.values(.family)[$0[.family]])") } ?? say("Try cameras on your scene, and choose one for the film"), symbol: "camera.metering.matrix", paper: .camera, to: .cameras(film.id)).accessibilityIdentifier("cameraTest")
            if !film.isOwn { plan(film) }
            RuleStrip(film: film).padding(.top, px(8))
            if !film.decisions.isEmpty { Gauges(book: film.ledger, change: nil).frame(maxWidth: .infinity, alignment: .leading) }
            QuietButton(title: "Delete the film", symbol: "trash") { isDeleting = true }.accessibilityIdentifier("deleteFilm")
        }
    }
}

/// One big button for whoever does not know where to go on.
private struct NextStep: View {
    @Environment(Game.self) private var game
    var film: FilmProject
    var job: FilmProject.Job

    var body: some View {
        Button { game.path.append(.job(film.id, job)) } label: {
            HStack(spacing: px(14)) {
                Image(systemName: job.symbol).font(.symbol(22)).frame(width: px(32))
                VStack(alignment: .leading, spacing: px(1)) {
                    Text(film.done.isEmpty ? say("Begin with: \(job.title)") : say("Next: \(job.title)")).font(.label(19))
                    Text(job.brief).font(.label(13.5)).opacity(0.75).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: px(8))
                Image(systemName: "arrow.forward").font(.symbol(16, .semibold))
            }
            .foregroundStyle(Theme.black).padding(.horizontal, px(14)).padding(.vertical, px(9)).frame(maxWidth: .infinity, minHeight: px(60)).background(.white, in: .rect(cornerRadius: px(6))).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityElement(children: .combine).accessibilityIdentifier("next")
    }
}

/// The famous scene that this script has learnt from, and the offer to work the way it was made.
private struct Teacher: View {
    @Environment(Game.self) private var game
    var film: FilmProject
    var homage: Homage

    var body: some View {
        VStack(alignment: .leading, spacing: px(8)) {
            Button { game.path.append(.classic(homage.film.id)); Haptics.click() } label: {
                HStack(spacing: px(10)) {
                    VStack(alignment: .leading, spacing: px(3)) {
                        Text(film.script.source == nil ? say("After “\(homage.film.title)”, \(homage.film.year)") : homage.film.credit).font(.label(16)).fixedSize(horizontal: false, vertical: true)
                        Text(homage.how.said).font(.script(13.5)).opacity(0.85).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: px(6))
                    Image(systemName: "chevron.forward").font(.symbol(13, .semibold)).opacity(0.6)
                }
                .multilineTextAlignment(.leading).contentShape(.rect)
            }
            .buttonStyle(Press()).accessibilityElement(children: .combine).accessibilityIdentifier("teacher")
            if let source = film.script.source {
                Text(verbatim: "\(source.writers.said) \(source.freedom.said)").font(.label(12.5)).opacity(0.7).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("source")
                Flow(spacing: px(8)) {
                    if CallSheet.hasBothHands, let scene = film.script.scenes.first { QuietButton(title: FloorTask.inside.title, symbol: FloorTask.inside.symbol) { game.path.append(.inside(scene.id)) }.accessibilityIdentifier("inside") }
                    QuietButton(title: "Where does the film cut?", symbol: "scissors") { game.path.append(.cuts(film.story)) }.accessibilityIdentifier("cuts")
                    if !Crossroad.of(homage.film.id).isEmpty { QuietButton(title: "What would you have done?", symbol: "arrow.triangle.branch") { game.path.append(.crossroads(homage.film.id)) }.accessibilityIdentifier("crossroads") }
                }
            }
            if let rule = film.script.theirRule {
                Breaker(title: say("Shoot it their way: \(rule.name)"), isOn: Binding(get: { film.rule == rule }, set: { isOn in
                    var new = film
                    new.obey(isOn ? rule : nil)
                    game.store(new)
                })).accessibilityIdentifier("theirWay")
            }
        }
        .foregroundStyle(.white).padding(.horizontal, px(14)).padding(.vertical, px(11)).frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [homage.film.tint.0, homage.film.tint.1], startPoint: .leading, endPoint: .trailing), in: .rect(cornerRadius: px(6)))
    }
}

/// A sheet that belongs to the whole film and to no department.
private struct PaperStrip: View {
    @Environment(Game.self) private var game
    var title: String
    var detail: String
    var symbol: String
    var paper: Department
    var to: Route

    var body: some View {
        Button { game.path.append(to) } label: {
            HStack(spacing: px(14)) {
                Image(systemName: symbol).font(.symbol(18)).frame(width: px(28)).opacity(0.75)
                VStack(alignment: .leading, spacing: px(1)) {
                    Text(title.said).font(.label(18))
                    Text(detail).font(.script(13)).opacity(0.75).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: px(8))
                Image(systemName: "chevron.forward").font(.symbol(13, .semibold)).opacity(0.6)
            }
            .foregroundStyle(Theme.ink).padding(.horizontal, px(14)).frame(minHeight: px(52)).background(Theme.paper(paper), in: .rect(cornerRadius: px(3))).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityElement(children: .combine)
    }
}

/// Minutes and seconds.
func clock(_ seconds: Double) -> String { numerals(String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)) }

/// Making a film is mostly answering the telephone.
private struct Ringing: View {
    @Environment(Game.self) private var game
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var film: FilmProject
    var job: FilmProject.Job
    @State private var isLoud = false

    var body: some View {
        Button { game.path.append(.call(film.id, job)) } label: {
            HStack(spacing: px(14)) {
                Image(systemName: job.call.channel.symbol).font(.symbol(18)).frame(width: px(28)).rotationEffect(.degrees(isLoud ? 9 : -9))
                VStack(alignment: .leading, spacing: px(1)) {
                    Text(say("Somebody needs a decision")).font(.label(13)).opacity(0.8)
                    Text(job.call.who.said).font(.label(18))
                }
                Spacer(minLength: px(8))
                Image(systemName: "arrow.forward").font(.symbol(15, .semibold))
            }
            .foregroundStyle(.white).padding(.horizontal, px(14)).frame(minHeight: px(56)).background(Theme.record, in: .rect(cornerRadius: px(3))).contentShape(.rect)
        }
        .buttonStyle(Press()).padding(.bottom, px(6)).accessibilityIdentifier("ringing")
        .onAppear {
            game.sound.play(job.call.channel.sound, gain: 0.45)
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.09).repeatCount(18, autoreverses: true)) { isLoud = true }
        }
        .id(job)
    }
}

/// What the film forbids itself, chosen before anybody starts to work.
private struct RuleStrip: View {
    @Environment(Game.self) private var game
    var film: FilmProject

    var body: some View {
        VStack(alignment: .leading, spacing: px(6)) {
            Text(say("A rule for this film")).font(.label(16))
            Choices(options: [(nil, "None")] + Rule.allCases.map { ($0, $0.name) }, selection: Binding(get: { film.rule }, set: { rule in
                var new = film
                new.obey(rule)
                game.store(new)
            }))
            Text(film.rule?.note.said ?? say("Everything is allowed. That is not always a help.")).font(.script(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("rule")
            if let homage = film.rule.flatMap({ Homage.of(.rule($0.rawValue)) }) { HomageCard(homage: homage).padding(.top, px(4)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, px(8))
    }
}

/// A reminder of the rule, at the place where it hurts.
struct RuleNote: View {
    var text: String

    var body: some View {
        Label(text.said, systemImage: "hand.raised").font(.label(13)).foregroundStyle(Theme.lamp).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("ruleNote")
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
                        Text(job.title.said).font(.label(18))
                        Text(film.summary(of: job)).font(.script(13)).opacity(0.75).lineLimit(1)
                    }
                    Spacer(minLength: px(8))
                    Text(isMine ? game.playerName : say("The Company")).font(.title(15)).opacity(isMine ? 1 : 0.55).lineLimit(1)
                }
                .foregroundStyle(Theme.ink).padding(.horizontal, px(14)).frame(minHeight: px(52)).background(Theme.paper(job.department).opacity(isMine ? 1 : 0.62), in: .rect(cornerRadius: px(3))).contentShape(.rect)
            }
            .buttonStyle(Press())
            .accessibilityElement(children: .ignore).accessibilityLabel(isMine ? say("\(job.title), done by you. \(film.summary(of: job))") : say("\(job.title), left to the company. \(film.summary(of: job))")).accessibilityAddTraits(.isButton).accessibilityIdentifier("job.\(job.rawValue)")
            if isMine {
                MonitorButton(symbol: "arrow.uturn.backward", label: say("Give \(job.title) back to the company")) {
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
        case .casting: say("Find faces that belong in the script.")
        case .design: say("Paint, dress and strip the set until it tells the truth.")
        case .direction: say("Place the actors, set how big they play it, and rehearse.")
        case .lighting: say("Give each scene its light, and set the stop for it.")
        case .camera: say("Pick an angle, roll, and operate the take yourself.")
        case .editing: say("Choose which picture is seen, and for how long.")
        case .sound: say("Set the voices and noises right, dub a line, and mix it all.")
        case .music: say("Choose the music, and where it comes and goes.")
        case .colour: say("Give the whole film one look.")
        case .release: say("Choose the poster and how the film meets its audience.")
        }
    }
}

extension FilmProject {
    /// Where a job stands, in a few words.
    func summary(of job: Job) -> String {
        switch job {
        case .casting: return cast.keys.sorted().compactMap { cast[$0].map { CastMember.named($0).name.said } }.joined(separator: say(", "))
        case .design:
            let struck = scenes.map { $0.state.struck.subtracting($0.script.struck).count }.reduce(0, +), painted = Set(scenes.flatMap(\.state.paint.keys)).count
            return struck + painted == 0 ? say("As it was found") : say("\(painted) painted, \(struck) struck")
        case .direction:
            let level = scenes.map(\.intensity).reduce(0, +) / Double(max(scenes.count, 1))
            let names = scenes.map { work in work.eyes.flatMap { self.names(in: work)[$0] } }
            let play = level < 0.85 ? say("Played quietly") : level > 1.15 ? say("Played big") : say("Played as written")
            guard Set(names).count == 1 else { return play }
            return names[0].map { say("\(play), on \($0)’s side") } ?? say("\(play), on nobody’s side")
        case .lighting:
            let lamps = scenes.map(\.state.lights.count).reduce(0, +)
            return scenes.contains(where: \.needsLight) ? say("Not lit yet") : lamps == 0 ? say("Daylight") : lamps == 1 ? say("1 lamp") : say("\(lamps) lamps")
        case .camera:
            let shots = scenes.flatMap(\.shots), mine = shots.count(where: \.isPlayers)
            return shots.isEmpty ? say("Nothing shot yet") : mine == 0 ? say("\(shots.count) angles") : say("\(shots.count) angles, \(mine) yours")
        case .editing:
            let cuts = scenes.map { max($0.visibleClips.count - 1, 0) }.reduce(0, +)
            return cuts == 0 ? say("Nothing cut yet") : cuts == 1 ? say("1 cut") : say("\(cuts) cuts")
        case .sound:
            let dubbed = scenes.flatMap { ($0.sound?.lines ?? [:]).values }.count { $0.take != nil }, noises = scenes.map { $0.sound?.effects.count ?? 0 }.reduce(0, +)
            return dubbed + noises == 0 ? say("The voices from the set") : say("\(dubbed) lines dubbed, \(noises) noises added")
        case .music: return words(for: music).name.said
        case .colour: return say("\(FilmLook.named(grade.look).name), \(Int(grade.lookStrength * 100))%")
        case .release: return campaign.name.said
        }
    }
}
