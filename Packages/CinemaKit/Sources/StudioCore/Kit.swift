import FilmScience
import Foundation
import StageModel
import Wording

/// What somebody really has: the lenses in the bag, the lamps in the car, the people who said yes. The plan is measured
/// against it, so that a shot that cannot be made is found out at the kitchen table and not in front of the actors.
public struct Kit: Codable, Hashable, Sendable {
    /// Focal lengths in millimetres. Nil while nobody has said what there is, and then everything goes.
    public var lenses: [Double]?
    /// How many of each lamp. Nil while nobody has counted.
    public var lamps: [String: Int]?
    /// The highest sensitivity at which the camera still looks good.
    public var sensitivity: Double?
    /// Heads behind the camera, whoever came to help included.
    public var crew: Int?
    /// From the first arrival to the last car, lunch included.
    public var hours: Double
    /// When it starts, if somebody knows already.
    public var firstDay: Date?
    /// What one of each thing costs, in whatever money the player counts in.
    public var prices: [String: Double]

    public init() {
        hours = 10
        prices = [:]
    }

    /// The nearest lens in the bag, and nil if this one is in it.
    package func substitute(for lens: Double) -> Double? {
        guard let lenses, !lenses.isEmpty, !lenses.contains(where: { abs($0 / lens - 1) < 0.07 }) else { return nil }
        return lenses.min { abs(log($0 / lens)) < abs(log($1 / lens)) }
    }

    /// Lamps of this kind that are missing.
    func missing(_ lamp: ProductionPlan.Lamp) -> Int { lamps.map { max(lamp.count - ($0[lamp.id] ?? 0), 0) } ?? 0 }

    /// How much longer everything takes when four people do the work of ten.
    package static func pace(crew: Int?, needed: Int) -> Double {
        guard let crew, crew > 0, crew < needed else { return 1 }
        return min(pow(Double(needed) / Double(crew), 0.6), 2.2)
    }

    /// Minutes of work in a day: an hour goes on lunch, and one on arriving and packing up.
    var workingDay: Int { max(Int((hours - 2) * 60), 120) }
}

/// What the film costs, line by line: how much of each thing the plan asks for, times what it costs where the player lives.
public struct Budget: Sendable {
    public struct Line: Hashable, Identifiable, Sendable {
        public var id: String
        public var name: String
        public var symbol: String
        /// How many, and of what.
        public var count: Int
        public var unit: Phrase
        public var price: Double
        public var total: Double { Double(count) * price }
    }

    public var lines: [Line]
    public var subtotal: Double { lines.reduce(0) { $0 + $1.total } }
    /// Something always happens.
    public var reserve: Double { subtotal * 0.1 }
    public var total: Double { subtotal + reserve }

    public init(_ plan: ProductionPlan, kit: Kit?) {
        let days = plan.days.count, heads = plan.crew, cast = plan.calls.values.reduce(0) { $0 + $1.count }, people = heads * days + cast
        let lamps = plan.lamps.reduce(0) { n, lamp in n + (kit?.lamps == nil ? lamp.count : kit?.missing(lamp) ?? 0) }
        func line(_ id: String, _ name: String, _ symbol: String, _ count: Int, _ unit: Phrase) -> Line? { count == 0 ? nil : Line(id: id, name: name, symbol: symbol, count: count, unit: unit, price: kit?.prices[id] ?? 0) }
        lines = [
            line("crew", "Crew", "person.3", heads * days, "\(heads) people, \(days) days"),
            line("cast", "Actors", "theatermasks", cast, "\(cast) days in front of the camera"),
            line("food", "Food and drink", "fork.knife", people, "\(people) meals"),
            line("camera", "Camera and lenses", "video", days, "\(days) days"),
            line("lamps", "Lamps to rent", "lightbulb", lamps * days, "\(lamps) lamps, \(days) days"),
            line("sound", "Sound", "waveform", days, "\(days) days"),
            line("place", "Locations", "mappin.and.ellipse", days, "\(days) days in \(plan.places.count) places"),
            line("transport", "Cars and petrol", "car", days, "\(days) days"),
            line("clothes", "Clothes", "tshirt", plan.calls.count, "\(plan.calls.count) people"),
            line("props", "Set and props", "sofa", plan.scenes.count, "\(plan.scenes.count) scenes"),
            line("post", "Editing, mix and colour", "scissors", max(Int((plan.seconds / 60).rounded(.up)), 1), "\(max(Int((plan.seconds / 60).rounded(.up)), 1)) minutes of film"),
            line("festivals", "Festival fees", "ticket", 10, "10 festivals"),
        ].compactMap(\.self)
    }
}
