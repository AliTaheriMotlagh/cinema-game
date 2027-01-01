import StageEngine
import StageModel
import StudioCore
import SwiftUI
import Wording

/// The board of the production: every scene that one can walk into, on a strip in the colour of its day.
struct SetsScreen: View {
    @Environment(Game.self) private var game
    @Environment(\.room) private var room

    var body: some View {
        ZStack(alignment: .topLeading) {
            Returning { switch $0 { case let .floor(id), let .inside(id): id; default: nil } } list: { ScrollView {
                VStack(alignment: .leading, spacing: px(18)) {
                    VStack(alignment: .leading, spacing: px(3)) {
                        Text(say("On set|the walkable set")).font(.title(38)).accessibilityAddTraits(.isHeader)
                        Text(say("Walk in, talk to the crew, and do their work. Whatever you shoot can go into a film.")).font(.label(16)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, px(54))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: px(room.isNarrow ? 300 : 330)), spacing: px(16), alignment: .top)], spacing: px(16)) {
                        ForEach(Array(ScriptScene.onSet.enumerated()), id: \.element.id) { i, scene in
                            Button { game.path.append(.floor(scene.id)); Haptics.click() } label: { SceneStrip(scene: scene, number: i + 1) }.buttonStyle(Press()).accessibilityIdentifier("set.\(scene.id)").comesFirst(game.marks[game.path].map { $0 == .floor(scene.id) } ?? (i == 0))
                        }
                    }
                }
                .padding(.horizontal, px(20)).padding(.top, px(20)).padding(.bottom, px(40))
            } }
            BackButton().inCorner()
        }
        .background(Theme.black)
        .onAppear { game.sound.ambience(set: nil) }
    }
}

/// One scene: a picture of the set, and the strip that lies on the board of every assistant director. White is a day inside,
/// yellow a day outside, blue a night inside and green a night outside.
private struct SceneStrip: View {
    @Environment(Game.self) private var game
    var scene: ScriptScene
    var number: Int

    private var story: Story { .of(scene.id) }

    private var colour: Color {
        switch (scene.isOutside, scene.isAtNight) {
        case (false, false): Color(red: 0.96, green: 0.95, blue: 0.92)
        case (true, false): Color(red: 0.97, green: 0.86, blue: 0.42)
        case (false, true): Color(red: 0.62, green: 0.77, blue: 0.92)
        case (true, true): Color(red: 0.60, green: 0.80, blue: 0.62)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScenePhoto(id: scene.id)
            HStack(spacing: px(12)) {
                Text(numeral(number)).font(.gear(30)).frame(minWidth: px(30))
                VStack(alignment: .leading, spacing: px(1)) {
                    Text(scene.heading.said).font(.script(14, bold: true)).lineLimit(2).multilineTextAlignment(.leading).minimumScaleFactor(0.8)
                    Text(story.title.said).font(.label(13)).opacity(0.7).lineLimit(1)
                    if let film = Homage.of(.scene(scene.id))?.film { Text(story.source == nil ? say("After “\(film.title)”, \(film.year)") : film.credit).font(.label(12.5)).opacity(0.7).lineLimit(1).minimumScaleFactor(0.8) }
                    // There are more jobs than a narrow strip is wide, and a strip that grows runs into its neighbour.
                    Flow(spacing: px(7)) {
                        ForEach(FloorTask.offered(in: story)) { task in
                            let stars = game.progress.stars("\(task.id).\(scene.id)")
                            Image(systemName: task.symbol).font(.symbol(13)).opacity(stars > 0 ? 1 : 0.28).accessibilityLabel(stars > 0 ? say("\(task.title): \(stars) stars") : task.title.said)
                        }
                    }
                    .padding(.top, px(5))
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.ink).padding(.horizontal, px(13)).padding(.vertical, px(10)).frame(maxWidth: .infinity, minHeight: px(84)).background(colour, in: .rect)
        }
        .clipShape(.rect(cornerRadius: px(5))).contentShape(.rect).accessibilityElement(children: .combine)
    }
}

/// A photograph of a set at work. All of them travel with the game.
struct ScenePhoto: View {
    var id: String
    @State private var picture: CGImage?

    var body: some View {
        Color.clear.aspectRatio(16 / 9, contentMode: .fit)
            .overlay { if let picture { Image(decorative: picture, scale: 1).resizable().scaledToFill().transition(.opacity) } }
            .background(Color(white: 0.055), in: .rect).clipped()
            .task(id: id) {
                let new = await Self.album.photo(id)
                withAnimation(.easeOut(duration: 0.18)) { picture = new }
            }
    }

    static let album = PhotoAlbum("scenes")
}
