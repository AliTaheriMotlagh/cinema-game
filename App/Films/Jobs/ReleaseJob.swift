import StudioCore
import SwiftUI
import Wording

/// One picture and one plan have to sell the film.
struct ReleaseJob: View {
    @Environment(\.room) private var room
    @Environment(Bench.self) private var bench
    var leave: (Bool) -> Void

    private var isTall: Bool { room.isTall }

    var body: some View {
        @Bindable var bench = bench
        VStack(alignment: .leading, spacing: px(14)) {
            JobBar(title: "Release", picksScene: false, leave: leave).remoteRegion()
            let layout = isTall ? AnyLayout(VStackLayout(spacing: px(16))) : AnyLayout(HStackLayout(alignment: .top, spacing: px(24)))
            layout {
                Poster(film: bench.film).aspectRatio(2 / 3, contentMode: .fit).frame(maxHeight: .infinity)
                ScrollView {
                    VStack(alignment: .leading, spacing: px(12)) {
                        Text(say("The poster")).font(.label(16)).foregroundStyle(Theme.dim).accessibilityAddTraits(.isHeader)
                        Fader(title: "Frame|of the film", value: Binding(get: { bench.film.posterMoment }, set: { bench.film.posterTime = $0 }), range: FilmProject.titleLength ... FilmProject.titleLength + max(bench.film.picturesLength - FilmProject.gapLength, 1), label: { say("\($0 - FilmProject.titleLength, digits: 1) s") })
                        Text(say("The campaign")).font(.label(16)).foregroundStyle(Theme.dim).padding(.top, px(8)).accessibilityAddTraits(.isHeader)
                        ForEach(FilmProject.Campaign.allCases, id: \.self) { plan in
                            let isOn = bench.film.campaign == plan
                            Button { bench.film.campaign = plan; Haptics.click() } label: {
                                HStack(spacing: px(12)) {
                                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle").font(.symbol(18)).foregroundStyle(isOn ? Theme.lamp : Theme.dim)
                                    VStack(alignment: .leading, spacing: px(2)) {
                                        Text(plan.name.said).font(.label(17)).foregroundStyle(.white)
                                        Text(plan.note.said).font(.label(14)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .multilineTextAlignment(.leading).padding(px(12)).background(.white.opacity(isOn ? 0.12 : 0.05), in: .rect(cornerRadius: px(6))).contentShape(.rect)
                            }
                            .buttonStyle(Press()).accessibilityAddTraits(isOn ? .isSelected : []).accessibilityIdentifier("campaign.\(plan.rawValue)")
                        }
                    }
                    .frame(maxWidth: px(480), alignment: .leading)
                }
            }
        }
        .padding(.horizontal, px(14)).padding(.vertical, px(8))
        .background(Theme.slate.ignoresSafeArea())
    }
}
