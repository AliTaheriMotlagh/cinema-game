import SoundLab
import StudioCore
import SwiftUI
import Wording

/// What a composer is asked for. A touch plays it under the scene.
struct MoodShelf: View {
    @Environment(Bench.self) private var bench
    var desk: SceneDesk

    var body: some View {
        let now = ScoreMood.of(bench.work.cue?.piece ?? bench.film.music)
        PanelScroll {
            VStack(alignment: .leading, spacing: px(5)) {
                Text(say("What should it feel like?")).font(.label(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                ForEach(ScoreMood.all) { mood in row(mood, isOn: mood == now) }
            }
            .padding(px(8))
        }
        .reads().background(Theme.slate.opacity(0.94), in: .rect(cornerRadius: px(10))).overlay(RoundedRectangle(cornerRadius: px(10)).stroke(Theme.line))
    }

    private func row(_ mood: ScoreMood, isOn: Bool) -> some View {
        Button {
            bench.writeMusic { $0 = mood.piece }
            desk.play(bench.film, from: desk.isPlaying ? desk.player.time : max(bench.work.filmTime(of: bench.work.cueInHand.start), 0))
            Haptics.click()
        } label: {
            HStack(spacing: px(8)) {
                Image(systemName: mood.symbol).font(.symbol(15)).frame(width: px(22))
                Text(mood.name.said).font(.label(14.5)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .foregroundStyle(isOn ? Theme.black : .white).padding(.horizontal, px(9)).frame(maxWidth: .infinity, minHeight: px(44)).background(isOn ? Color.white : .white.opacity(0.09), in: .rect(cornerRadius: px(6))).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityHint(mood.note.said).accessibilityAddTraits(isOn ? .isSelected : []).accessibilityIdentifier("mood.\(mood.id)")
    }
}

extension Bench {
    /// The music of this scene if it has some of its own, and otherwise the music of the film.
    func writeMusic(as hand: String? = nil, _ change: (inout ScoreSettings) -> Void) {
        editFilm(as: hand) { film in
            film.scenes[scene].cue?.isOff = false
            if var piece = film.scenes[scene].cue?.piece {
                change(&piece)
                film.scenes[scene].cue?.piece = piece
            } else {
                change(&film.music)
            }
        }
    }
}

/// Where the music plays, and what a composer can still turn.
struct MusicPanel: View {
    @Environment(\.room) private var room
    @Environment(Bench.self) private var bench
    var desk: SceneDesk
    @State private var isFine = false

    var body: some View {
        let work = bench.work, piece = work.cue?.piece ?? bench.film.music, words = bench.film.words(for: piece)
        PanelHead(title: words.name.said, note: words.note.said)
        if bench.film.rule == .noMusic { RuleNote(text: "This film does without music. What you write here waits for the credits.") }
        if bench.film.scenes.count > 1 {
            VStack(alignment: .leading, spacing: px(2)) {
                Text(say("This music is for")).font(.label(13)).foregroundStyle(Theme.dim)
                Choices(options: [(false, "The whole film"), (true, "This scene")], selection: Binding { work.cue?.piece != nil } set: { isOwn in
                    bench.edit { scene in
                        var cue = scene.cueInHand
                        cue.piece = isOwn ? piece : nil
                        scene.cue = !isOwn && cue == MusicCue(start: scene.range.lowerBound, end: scene.range.upperBound) ? nil : cue
                    }
                })
            }
        }
        Breaker(title: "Music in this scene", isOn: Binding { work.cue?.isOff != true } set: { isOn in
            bench.edit { scene in
                var cue = scene.cueInHand
                cue.isOff = !isOn
                scene.cue = cue
            }
        })
        if work.cue?.isOff != true {
            Fader(title: "Volume", value: cue(\.gain, "cueGain"), range: SceneWork.gainReach, label: SoundPanel.decibels)
            Fader(title: "It comes in over", value: cue(\.fadeIn, "fadeIn"), range: 0 ... 5, label: seconds)
            Fader(title: "It goes away over", value: cue(\.fadeOut, "fadeOut"), range: 0 ... 6, label: seconds)
            if !room.isShallow { Text(say("Pull the yellow ends on the timeline to say where the music begins and where it stops.")).font(.label(12.5)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true) }
            PanelButton(title: "Another tune", symbol: "dice") {
                bench.writeMusic { $0.seed = $0.seed % 40 + 1 }
                desk.play(bench.film, from: desk.player.time)
            }
            .accessibilityIdentifier("theme")
            PanelButton(title: isFine ? "Less" : "Fine tuning", symbol: isFine ? "chevron.up" : "chevron.down") { withAnimation { isFine.toggle() } }.accessibilityIdentifier("fine")
            // A remote cannot pull the ends of a clip, and neither can somebody who does not see the timeline.
            if isFine || !Device.canPoint {
                Nudger(title: "Begins", id: "cueBegins", less: "It begins earlier", more: "It begins later") { way in
                    bench.edit(as: "cueBegins") { $0.moveCue(start: $0.stageTime(at: $0.filmTime(of: $0.cueInHand.start) + way / 4)) }
                }
                Nudger(title: "Ends", id: "cueEnds", less: "It ends earlier", more: "It ends later") { way in
                    bench.edit(as: "cueEnds") { $0.moveCue(end: $0.stageTime(at: $0.filmTime(of: $0.cueInHand.end) + way / 4)) }
                }
            }
            if isFine {
                Fader(title: "Pulse", value: note(\.tempo, "tempo"), range: 50 ... 140, label: { say("\(Int($0)) beats a minute") })
                Fader(title: "Bright to dark", value: note(\.minor, "minor"))
                Fader(title: "Calm to tense", value: note(\.tension, "tension"))
                Fader(title: "Few notes to many", value: note(\.density, "density"))
            }
        }
    }

    private func seconds(_ value: Double) -> String { say("\(value, digits: 1) seconds") }

    private func cue(_ part: WritableKeyPath<MusicCue, Double>, _ hand: String) -> Binding<Double> {
        Binding { bench.work.cueInHand[keyPath: part] } set: { new in
            bench.edit(as: hand) { scene in
                var cue = scene.cueInHand
                cue[keyPath: part] = new
                scene.cue = cue
            }
        }
    }

    private func note(_ part: WritableKeyPath<ScoreSettings, Double>, _ hand: String) -> Binding<Double> {
        Binding { (bench.work.cue?.piece ?? bench.film.music)[keyPath: part] } set: { new in bench.writeMusic(as: hand) { $0[keyPath: part] = new } }
    }
}
