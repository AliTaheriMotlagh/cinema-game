import StudioCore
import SwiftUI

/// One picture and one plan have to sell the film.
struct ReleaseJob: View {
    @Environment(Bench.self) private var bench
    var leave: (Bool) -> Void
    @State private var isTall = false

    var body: some View {
        @Bindable var bench = bench
        VStack(alignment: .leading, spacing: px(14)) {
            JobBar(title: "Release", picksScene: false, leave: leave)
            let layout = isTall ? AnyLayout(VStackLayout(spacing: px(16))) : AnyLayout(HStackLayout(alignment: .top, spacing: px(24)))
            layout {
                Poster(film: bench.film).aspectRatio(2 / 3, contentMode: .fit).frame(maxHeight: .infinity)
                ScrollView {
                    VStack(alignment: .leading, spacing: px(12)) {
                        Text("The poster").font(.label(16)).foregroundStyle(Theme.dim).accessibilityAddTraits(.isHeader)
                        Fader(title: "Frame", value: Binding(get: { bench.film.posterMoment }, set: { bench.film.posterTime = $0 }), range: FilmProject.titleLength ... FilmProject.titleLength + max(bench.film.picturesLength - FilmProject.gapLength, 1), label: { String(format: "%.1f s", $0 - FilmProject.titleLength) })
                        Text("The campaign").font(.label(16)).foregroundStyle(Theme.dim).padding(.top, px(8)).accessibilityAddTraits(.isHeader)
                        ForEach(FilmProject.Campaign.allCases, id: \.self) { plan in
                            let isOn = bench.film.campaign == plan
                            Button { bench.film.campaign = plan; Haptics.click() } label: {
                                HStack(spacing: px(12)) {
                                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle").font(.symbol(18)).foregroundStyle(isOn ? Theme.lamp : Theme.dim)
                                    VStack(alignment: .leading, spacing: px(2)) {
                                        Text(plan.name).font(.label(17)).foregroundStyle(.white)
                                        Text(plan.note).font(.label(14)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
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
        .onGeometryChange(for: Bool.self) { $0.size.height > $0.size.width } action: { isTall = $0 }
    }
}
