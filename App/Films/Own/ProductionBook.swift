#if !os(tvOS)
import FilmScience
import StageModel
import StudioCore
import SwiftUI
import Wording

/// Prints the whole plan into one file that can be mailed, printed, and pinned up in the kitchen.
struct BookButton: View {
    @Environment(Game.self) private var game
    var desk: PlanDesk
    @State private var file: URL?
    @State private var isPrinting = false

    private var isDeveloped: Bool { desk.stills.count >= desk.plan?.setups.count ?? 0 }

    var body: some View {
        button.onChange(of: game.sheet) { if game.sheet == "print", isDeveloped { print() } }
    }

    @ViewBuilder private var button: some View {
        if let file {
            ShareLink(item: file, preview: SharePreview(desk.film.title.said)) { Look(symbol: "square.and.arrow.up", text: say("Share the book")) }.buttonStyle(Press()).accessibilityIdentifier("shareBook")
                .onChange(of: desk.film) { self.file = nil }
        } else {
            Button(action: print) { Look(symbol: "book.closed", text: isPrinting ? say("Printing") : say("Make a book of it")) }.buttonStyle(Press()).disabled(isPrinting || !isDeveloped).accessibilityIdentifier("printBook")
        }
    }

    private struct Look: View {
        var symbol: String
        var text: String

        var body: some View {
            Label(text, systemImage: symbol).font(.label(16)).lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(Theme.black).padding(.horizontal, px(16)).frame(minHeight: px(44)).background(.white, in: .rect(cornerRadius: px(5)))
        }
    }

    private func print() {
        guard let plan = desk.plan else { return }
        isPrinting = true
        Task {
            try? await Task.sleep(for: .milliseconds(60))
            do { file = try ProductionBook(film: desk.film, plan: plan, stills: desk.stills, author: game.playerName, manifest: desk.manifest).print() } catch { game.problem = say("The book could not be printed. \(error.localizedDescription)") }
            isPrinting = false
            LaunchPlan.log("book \(file?.path ?? "failed")")
            Haptics.success()
        }
    }
}

/// A4 pages with everything a crew needs to have in its hands.
struct ProductionBook {
    var film: FilmProject
    var plan: ProductionPlan
    var stills: [String: CGImage]
    var author: String
    var manifest: (String) -> SetManifest?

    static let size = CGSize(width: 595, height: 842)
    /// What is left of it between the edges, above the line with the number.
    static let room = CGSize(width: size.width - 2 * 48, height: size.height - 46 - 30 - 18)

    /// Writes the file, page after page. The words in it stay words, so they can be searched and copied.
    func print() throws -> URL {
        let name = film.title.said.filter { !"/\\:?*\"<>|".contains($0) }, url = FileManager.default.temporaryDirectory.appending(path: "\(name.isEmpty ? "Film" : name).pdf")
        var box = CGRect(origin: .zero, size: Self.size)
        guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else { throw CocoaError(.fileWriteUnknown) }
        let pages = pages()
        for (i, page) in pages.enumerated() {
            let renderer = ImageRenderer(content: dressed(Sheet(title: film.title.said, number: i + 1, count: pages.count, content: page).frame(width: Self.size.width, height: Self.size.height)))
            renderer.proposedSize = ProposedViewSize(Self.size)
            renderer.render { _, draw in
                context.beginPDFPage(nil)
                draw(context)
                context.endPDFPage()
            }
        }
        context.closePDF()
        return url
    }

    // MARK: What is on which page

    private func pages() -> [AnyView] {
        var out = [fitted(cover)]
        out += sheets(plan.warnings, atMost: 14) { part, _ in warnings(part) }
        let lists = Breakdown.all(in: film, plan: plan)
        for scene in plan.scenes {
            let work = film.scenes[scene.index]
            out += sheets(work.script.beats, atMost: 40) { beats, isFirst in script(scene, work.script, beats, isFirst: isFirst) }
            out += sheets(scene.setups, atMost: 8) { part, _ in board(scene, part) }
            if let list = lists.first(where: { $0.id == scene.index }) { out.append(fitted(things(scene, list))) }
            out.append(fitted(light(scene, work)))
        }
        out += sheets(plan.days, atMost: 12) { part, _ in days(part) }
        let answered = Checklist.answered(in: film, plan: plan).union(film.ticks ?? [])
        out += sheets(Checklist.lists(for: film, plan: plan), atMost: 4) { part, _ in todo(part, answered) }
        if film.own?.kit?.prices.values.contains(where: { $0 > 0 }) == true { out.append(fitted(bill)) }
        return out
    }

    /// As many of them on a page as there is room for. However much somebody writes, nothing runs over the edge.
    private func sheets<T, Page: View>(_ list: [T], atMost most: Int, _ page: (_ part: [T], _ isFirst: Bool) -> Page) -> [AnyView] {
        var out: [AnyView] = [], rest = list[...]
        while !rest.isEmpty {
            var count = min(most, rest.count)
            while count > 1, height(of: page(Array(rest.prefix(count)), out.isEmpty)) > Self.room.height { count -= 1 }
            out.append(fitted(page(Array(rest.prefix(count)), out.isEmpty)))
            rest = rest.dropFirst(count)
        }
        return out
    }

    /// What belongs on one page and is too tall for it gets smaller.
    private func fitted(_ page: some View) -> AnyView {
        let small = min(1, Self.room.height / max(1, height(of: page)))
        return small < 1 ? AnyView(page.frame(width: Self.room.width, alignment: .topLeading).fixedSize(horizontal: false, vertical: true).scaleEffect(small, anchor: .top).frame(height: Self.room.height, alignment: .top)) : AnyView(page)
    }

    private func height(of page: some View) -> CGFloat {
        let renderer = ImageRenderer(content: dressed(page.frame(width: Self.room.width, alignment: .topLeading).fixedSize(horizontal: false, vertical: true)))
        renderer.proposedSize = ProposedViewSize(width: Self.room.width, height: nil)
        var height: CGFloat = 0
        renderer.render { size, _ in height = size.height }
        return height
    }

    /// In the language of the player, and in ink.
    private func dressed(_ page: some View) -> some View { page.reads().environment(\.locale, Wording.language.locale).environment(\.colorScheme, .light) }

    private struct Sheet: View {
        var title: String
        var number: Int
        var count: Int
        var content: AnyView

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                HStack { Text(title); Spacer(); Text(say("\(number) of \(count)")) }.font(.card(.script, 9)).foregroundStyle(Color(white: 0.4))
            }
            .padding(EdgeInsets(top: 46, leading: 48, bottom: 30, trailing: 48)).foregroundStyle(.black).background(.white)
        }
    }

    private func heading(_ text: String) -> some View { Text(text).font(.card(.title, 22)).padding(.bottom, 10) }

    private var cover: some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer().frame(height: 60)
            Text(film.title.said).font(.card(.title, 40))
            Text(film.script.logline.said).font(.card(.script, 14)).fixedSize(horizontal: false, vertical: true)
            if let change = film.own?.change, !change.isEmpty { Text(say("At the end: \(change)")).font(.card(.script, 13)).fixedSize(horizontal: false, vertical: true) }
            Text(say("By \(author)")).font(.card(.label, 15))
            if let first = plan.setups.max(by: { $0.seconds < $1.seconds }), let picture = stills[first.id] { Image(decorative: picture, scale: 1).resizable().scaledToFit().frame(maxWidth: .infinity) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3), alignment: .leading, spacing: 12) {
                fact(clock(plan.seconds), "Length")
                fact(numeral(plan.days.count), "Days of shooting")
                fact(numeral(plan.setups.count), "Setups")
                fact(numeral(plan.places.count), "Locations")
                fact(numeral(plan.calls.count), "Actors")
                fact(numeral(plan.crew), "Behind the camera")
            }
            ForEach(film.script.parts.keys.sorted(), id: \.self) { letter in Text(say("\(film.script.parts[letter]?.said ?? ""): seen as \(CastMember.named(film.cast[letter] ?? "").name)")).font(.card(.script, 11)) }
        }
    }

    private func fact(_ value: String, _ name: String) -> some View { VStack(alignment: .leading, spacing: 0) { Text(value).font(.card(.gear, 26)); Text(name.said).font(.card(.label, 11)).foregroundStyle(Color(white: 0.4)) } }

    private func warnings(_ part: [ProductionPlan.Warning]) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            heading(say("What will not work by itself"))
            ForEach(part) { warning in
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: warning.weight.symbol).font(.system(size: 12)).foregroundStyle(warning.weight == .mind ? Color(white: 0.4) : .red).frame(width: 16)
                    VStack(alignment: .leading, spacing: 2) { Text(warning.title.said).font(.card(.label, 13)); Text(warning.advice.said).font(.card(.script, 11)).foregroundStyle(Color(white: 0.2)) }.fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func script(_ scene: ProductionPlan.Scene, _ page: ScriptScene, _ beats: [ScriptScene.Beat], isFirst: Bool) -> some View {
        let marks = manifest(scene.set)?.marks ?? []
        func name(_ part: String) -> String { film.script.character(page.character(part)) }
        return VStack(alignment: .leading, spacing: 9) {
            Text(say("\(scene.index + 1). \(scene.heading)")).font(.card(.scriptBold, 14))
            if isFirst {
                if !page.action.isEmpty { Text(page.action.said).font(.card(.script, 12)).fixedSize(horizontal: false, vertical: true) }
                if let aim = page.aim, !aim.isEmpty { Text(say("What has changed when it is over: \(aim)")).font(.card(.script, 11)).foregroundStyle(Color(white: 0.4)).fixedSize(horizontal: false, vertical: true) }
            }
            ForEach(Array(beats.enumerated()), id: \.offset) { _, beat in
                switch beat.kind {
                case let .line(text):
                    VStack(alignment: .leading, spacing: 1) { Text(say("\(name(beat.part)), \(beat.emotion.direction)")).font(.card(.scriptBold, 11)); Text(text.said).font(.card(.script, 12)).fixedSize(horizontal: false, vertical: true) }.padding(.leading, 70).padding(.trailing, 50)
                case .pause: Text(say("(a pause)")).font(.card(.script, 11)).padding(.leading, 100)
                case let .walk(mark): Text(say("(\(name(beat.part)) walks: \((marks.first { $0.id == mark }?.label ?? "").said))")).font(.card(.script, 11)).padding(.leading, 100)
                case .lookAway: Text(say("(\(name(beat.part)) looks away)")).font(.card(.script, 11)).padding(.leading, 100)
                }
            }
        }
    }

    private func board(_ scene: ProductionPlan.Scene, _ setups: [ProductionPlan.Setup]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heading(say("Scene \(scene.index + 1), storyboard"))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16, alignment: .top), GridItem(.flexible(), alignment: .top)], alignment: .leading, spacing: 18) {
                ForEach(setups) { setup in
                    VStack(alignment: .leading, spacing: 4) {
                        if let picture = stills[setup.id] { Image(decorative: picture, scale: 1).resizable().scaledToFit() }
                        HStack(alignment: .firstTextBaseline) { Text(setup.number).font(.card(.gear, 18)); Text(setup.title).font(.card(.label, 12)); Spacer(minLength: 0); Text(say("\(setup.minutes) min")).font(.card(.gear, 12)) }
                        Text(setup.camera).font(.card(.script, 9.5)).foregroundStyle(Color(white: 0.2)).fixedSize(horizontal: false, vertical: true)
                        // Two lines to write on.
                        ForEach(0 ..< 2, id: \.self) { _ in Rectangle().fill(Color(white: 0.85)).frame(height: 0.6).padding(.top, 11) }
                    }
                }
            }
        }
    }

    private func things(_ scene: ProductionPlan.Scene, _ list: Breakdown) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            heading(say("Scene \(scene.index + 1), set and clothes"))
            if let picture = plan.widest(scene.index).flatMap({ stills[$0.id] }) { Image(decorative: picture, scale: 1).resizable().scaledToFit().frame(maxWidth: .infinity) }
            ForEach(list.people) { person in
                HStack(alignment: .top, spacing: 10) {
                    if let dye = person.dye { Rectangle().fill(Color(dye)).frame(width: 14, height: 14) } else { Rectangle().stroke(.gray, lineWidth: 0.6).frame(width: 14, height: 14) }
                    VStack(alignment: .leading, spacing: 1) { Text(person.name).font(.card(.label, 13)); Text(person.clothes.isEmpty ? " " : person.clothes).font(.card(.script, 12)) }.fixedSize(horizontal: false, vertical: true)
                }
            }
            if !list.objects.isEmpty { note("In their hands", list.objects) }
            if !list.things.isEmpty { note("In the room", list.things.map { $0.count == 1 ? $0.name.said : say("\($0.count) × \($0.name)") }.joined(separator: say(", "))) }
            HStack(spacing: 14) { ForEach(list.paint) { paint in HStack(spacing: 6) { Rectangle().fill(Color(paint.colour)).frame(width: 14, height: 14); Text(paint.id.said).font(.card(.script, 11)) } } }
        }
    }

    private func note(_ title: String, _ text: String) -> some View { VStack(alignment: .leading, spacing: 1) { Text(title.said).font(.card(.label, 11)).foregroundStyle(Color(white: 0.4)); Text(text).font(.card(.script, 12)).fixedSize(horizontal: false, vertical: true) } }

    private func light(_ scene: ProductionPlan.Scene, _ work: SceneWork) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            heading(say("Scene \(scene.index + 1), plan and light"))
            LightPlan(work: work, manifest: manifest(scene.set), location: film.own?.location(scene.set), setups: scene.setups, names: film.names(in: work), isPrinted: true).frame(height: 440)
            ForEach(work.state.lights.filter(\.isOn)) { lamp in
                Text(say("\(lamp.name.said): \(Fixture.named(lamp.fixture).name), \(Double(lamp.position.y), digits: 1) m high, \(lamp.dimmer * 100, digits: 0)%")).font(.card(.script, 11))
            }
            Text(say("\(scene.watts, digits: 0) watts, \(scene.amperes, digits: 1) amperes at 230 volts")).font(.card(.gear, 14))
        }
    }

    private func days(_ part: [ProductionPlan.Day]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heading(say("The days"))
            // The same sheet as on the screen, in ink.
            ForEach(part) { day in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) { Text(say("Day \(day.number)")).font(.card(.title, 16)); if let date = film.own?.kit?.date(of: day.number) { Text(date).font(.card(.label, 11)) }; Spacer(); Text(plan.hours(of: day)).font(.card(.gear, 16)) }
                    Text(plan.place(of: day)).font(.card(.label, 12))
                    ForEach(Array(day.slots.enumerated()), id: \.offset) { _, slot in Text(plan.work(in: slot)).font(.card(.script, 11)) }
                    Text(plan.people(on: day, of: film)).font(.card(.script, 11)).foregroundStyle(Color(white: 0.4))
                    Rectangle().fill(Color(white: 0.8)).frame(height: 0.6).padding(.vertical, 8)
                }
            }
        }
    }

    private func todo(_ lists: [Checklist], _ done: Set<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            heading(say("Do not forget"))
            ForEach(lists) { list in
                Text(list.name.said).font(.card(.label, 14)).padding(.top, 5)
                ForEach(list.items) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) { Image(systemName: done.contains(item.id) ? "checkmark.square" : "square").font(.system(size: 11)); Text(item.title.said).font(.card(.script, 11)) }
                }
            }
        }
    }

    private var bill: some View {
        let budget = Budget(plan, kit: film.own?.kit)
        return VStack(alignment: .leading, spacing: 9) {
            heading(say("Money"))
            ForEach(budget.lines) { line in HStack { Text(line.name.said).font(.card(.label, 13)); Text(line.unit.said).font(.card(.script, 10)).foregroundStyle(Color(white: 0.4)); Spacer(); Text(money(line.total)).font(.card(.gear, 15)) } }
            Rectangle().fill(.black).frame(height: 1)
            HStack { Text(say("For whatever you have forgotten, ten per cent")).font(.card(.label, 12)); Spacer(); Text(money(budget.reserve)).font(.card(.gear, 14)) }
            HStack { Text(say("Together")).font(.card(.label, 16)); Spacer(); Text(money(budget.total)).font(.card(.gear, 22)) }
        }
    }
}
#endif
