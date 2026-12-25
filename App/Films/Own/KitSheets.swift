import FilmScience
import StageModel
import StudioCore
import SwiftUI
import Wording

/// What the player really has. The plan is counted again with every change.
struct KitSheet: View {
    @Environment(Game.self) private var game
    var desk: PlanDesk
    var plan: ProductionPlan

    private static let lenses: [Double] = [14, 18, 21, 24, 28, 32, 35, 40, 50, 65, 75, 85, 100, 135, 200]

    var body: some View {
        let kit = desk.kit
        VStack(alignment: .leading, spacing: px(12)) {
            Text(say("Say what you can really get hold of. The plan then tells you which shots, lamps and days do not work with it.")).font(.script(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            Text(say("Lenses")).font(.title(18))
            Flow(spacing: px(6)) {
                chip("All of them", isOn: kit.lenses == nil) { desk.change(game) { $0.lenses = nil } }.accessibilityIdentifier("lens.all")
                ForEach(Self.lenses, id: \.self) { mm in
                    chip(say("\(mm, digits: 0) mm"), isOn: kit.lenses?.contains(mm) == true) {
                        desk.change(game) { kit in
                            var mine = Set(kit.lenses ?? [])
                            if mine.contains(mm) { mine.remove(mm) } else { mine.insert(mm) }
                            kit.lenses = mine.isEmpty ? nil : mine.sorted()
                        }
                    }
                    .accessibilityIdentifier("lens.\(Int(mm))")
                }
            }
            let speed = Binding(get: { Float(log2((kit.sensitivity ?? 800) / 100)) }, set: { value in desk.change(game) { $0.sensitivity = (pow(2, Double(value)) * 100).rounded() } })
            Measure(title: "The camera is good up to ISO", value: speed, range: 1 ... 7, step: 1) { numeral(Int((pow(2, Double($0)) * 100).rounded())) }
            Measure(title: "People behind the camera", value: Binding(get: { Float(kit.crew ?? plan.needed) }, set: { value in desk.change(game) { $0.crew = Int(value) } }), range: 1 ... 40, step: 1) { numeral(Int($0)) }
            Measure(title: "Hours in a day", value: Binding(get: { Float(kit.hours) }, set: { value in desk.change(game) { $0.hours = Double(value) } }), range: 4 ... 14, step: 1) { numeral(Int($0)) }
            firstDay(kit)
            Breaker(title: "I have counted my lamps", isOn: Binding(get: { kit.lamps != nil }, set: { on in desk.change(game) { $0.lamps = on ? [:] : nil } }))
            if kit.lamps != nil {
                ForEach(Fixture.all) { lamp in
                    Measure(title: lamp.name, value: Binding(get: { Float(kit.lamps?[lamp.id] ?? 0) }, set: { value in desk.change(game) { $0.lamps?[lamp.id] = Int(value) } }), range: 0 ... 12, step: 1) { numeral(Int($0)) }
                }
            }
        }
        .frame(maxWidth: px(640), alignment: .leading).frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("kitSheet")
    }

    @ViewBuilder private func firstDay(_ kit: Kit) -> some View {
        #if os(tvOS)
        Measure(title: "First day, from today", value: Binding(get: { Float(Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: kit.firstDay ?? .now).day ?? 0) }, set: { value in
            desk.change(game) { $0.firstDay = Calendar.current.date(byAdding: .day, value: Int(value), to: Calendar.current.startOfDay(for: .now)) }
        }), range: 0 ... 365, step: 1) { numeral(Int($0)) }
        #else
        DatePicker(say("The first day"), selection: Binding(get: { kit.firstDay ?? .now }, set: { date in desk.change(game) { $0.firstDay = date } }), displayedComponents: .date)
            .font(.label(14)).foregroundStyle(Theme.dim).environment(\.calendar, Calendar(identifier: Wording.language == .persian ? .persian : .gregorian)).tint(Theme.record).colorScheme(.dark).frame(minHeight: px(44))
        #endif
    }

    private func chip(_ name: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button { action(); Haptics.click() } label: {
            Text(name.said).font(.label(15)).foregroundStyle(isOn ? Theme.black : .white).padding(.horizontal, px(12)).frame(minHeight: px(40)).background(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.white.opacity(0.13)), in: .rect(cornerRadius: px(5)))
        }
        .buttonStyle(Press()).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// How much of everything, times what it costs where the player lives.
struct MoneySheet: View {
    @Environment(Game.self) private var game
    var desk: PlanDesk
    var plan: ProductionPlan

    var body: some View {
        let budget = Budget(plan, kit: desk.film.own?.kit)
        VStack(alignment: .leading, spacing: px(4)) {
            Text(say("The game counts how much of each thing your film needs. Write what one of them costs you, in your own money. Whatever you get for nothing stays at zero.")).font(.script(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true).padding(.bottom, px(6))
            ForEach(budget.lines) { line in PriceRow(line: line) { price in desk.change(game) { $0.prices[line.id] = price } } }
            Rectangle().fill(Theme.line).frame(height: 1).padding(.vertical, px(6))
            sum("For whatever you have forgotten, ten per cent", budget.reserve)
            sum("Together", budget.total, isBig: true).accessibilityIdentifier("total")
        }
        .frame(maxWidth: px(720), alignment: .leading).frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("moneySheet")
    }

    private func sum(_ name: String, _ value: Double, isBig: Bool = false) -> some View {
        HStack { Text(name.said).font(.label(isBig ? 18 : 14)).foregroundStyle(isBig ? .white : Theme.dim); Spacer(); Text(money(value)).font(.gear(isBig ? 28 : 18)).foregroundStyle(isBig ? Theme.lamp : .white) }.frame(minHeight: px(36))
    }
}

/// An amount with its thousands set apart, in the figures of the language.
func money(_ value: Double) -> String {
    let format = NumberFormatter()
    format.numberStyle = .decimal
    format.maximumFractionDigits = 0
    format.locale = Locale(identifier: "en_US_POSIX")
    format.usesGroupingSeparator = true
    format.groupingSeparator = Wording.language == .persian ? "٬" : ","
    format.groupingSize = 3
    return numerals(format.string(from: value as NSNumber) ?? "0")
}

private struct PriceRow: View {
    var line: Budget.Line
    var set: (Double) -> Void
    @State private var text = ""
    @FocusState private var isWriting: Bool

    var body: some View {
        HStack(spacing: px(10)) {
            Image(systemName: line.symbol).font(.symbol(15)).foregroundStyle(Theme.dim).frame(width: px(26))
            VStack(alignment: .leading, spacing: 0) {
                Text(line.name.said).font(.label(15)).lineLimit(1).minimumScaleFactor(0.75)
                Text(line.unit.said).font(.script(11)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: px(4))
            Text(say("\(line.count) ×")).font(.gear(16)).foregroundStyle(Theme.dim)
            TextField("", text: $text, prompt: Text(numeral(0)).foregroundStyle(Theme.dim)).textFieldStyle(.plain).figuresOnly().focused($isWriting).inkWhenLit(isWriting).font(.gear(19)).multilineTextAlignment(.trailing)
                .padding(.horizontal, px(Device.canPoint ? 9 : 0)).frame(width: px(108), height: px(38)).background(.white.opacity(Device.canPoint ? 0.1 : 0), in: .rect(cornerRadius: px(4))).contentShape(.rect).onTapGesture { isWriting = true }
                .accessibilityLabel(say("Price of one: \(line.name)")).accessibilityIdentifier("price.\(line.id)")
            Text(money(line.total)).font(.gear(18)).lineLimit(1).minimumScaleFactor(0.6).frame(width: px(96), alignment: .trailing)
        }
        .frame(minHeight: px(48))
        .onAppear { text = line.price == 0 ? "" : money(line.price) }
        .onChange(of: text) { if isWriting { set(Self.value(text)) } }
        .onChange(of: isWriting) { if !isWriting { text = line.price == 0 ? "" : money(line.price) } }
    }

    /// Reads figures of any script, and leaves out whatever stands between them.
    static func value(_ text: String) -> Double { text.reduce(0) { sum, c in c.wholeNumberValue.map { min(sum * 10 + Double($0), 1e15) } ?? sum } }
}

private extension View {
    func figuresOnly() -> some View {
        #if os(iOS) || os(visionOS)
        keyboardType(.numberPad)
        #else
        self
        #endif
    }
}
