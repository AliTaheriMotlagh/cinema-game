import StudioCore
import SwiftUI
import Wording

/// The prints of a film to choose from: as it was, dyed, in colour. Under them stands why each one looks as it does, and whose colours they are.
struct PrintPanel: View {
    @Binding var film: FilmProject

    var body: some View {
        if let now = film.print {
            VStack(alignment: .leading, spacing: px(5)) {
                Choices(options: film.script.prints.map { ($0.id, $0.name) }, selection: Binding(get: { now.id }, set: { id in if let print = film.script.prints.first(where: { $0.id == id }) { film.project(print) } }))
                Text(now.why.said).font(.script(15)).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("printReason")
                if !now.isOriginal { Text(say("The film itself did not look like this. These colours are ours.")).font(.label(12.5)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: px(680), alignment: .leading)
        }
    }
}
