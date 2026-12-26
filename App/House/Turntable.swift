import QuartzCore
import simd
import StageEngine
import StageModel
import StudioCore
import SwiftUI

/// The turntable in the rental house. It follows the hand a little late, like a heavy plate on good bearings.
///
/// What a screen asks for is observed. Where everything stands at this moment changes with every picture, and only the
/// picture and its labels look at that.
@Observable
final class Turntable {
    private(set) var item = ""
    private(set) var model = ""
    private(set) var parts: [String] = []
    private(set) var isLamp = false

    /// The part that is pointed out. The table turns until it can be seen.
    var picked: String? { didSet { if picked != oldValue { show(picked) } } }
    /// 0 put together, 1 taken apart.
    var spread = 0.0
    var isBurning = false { didSet { if isBurning, !oldValue { goal.turn = nearest(2.5) } } }
    /// What a hand does with it, by the name of the action, 0 to 1.
    var moves: [String: Double] = [:]
    /// Parts that stay apart, or in their place, whatever the others do.
    var places: [String: Double] = [:]
    var missing: Set<String> = []

    /// Off for players who do not want things to move by themselves.
    @ObservationIgnored var turnsByItself = true
    @ObservationIgnored private var room: Showroom?
    @ObservationIgnored private var goal = Pose()
    @ObservationIgnored private var now = Pose()
    @ObservationIgnored private var lastTick = 0.0

    private struct Pose { var turn: Float = 0, pitch: Float = 0.2, zoom: Float = 1, spread: Float = 0, burn: Float = 0 }

    /// Clears the stage for the turntable and puts something on it.
    func open(_ item: String, _ model: String = "", on stage: Stage) {
        self.item = ""
        put(item, model)
        guard let room else { return }
        Self.inUse = self
        stage.open(Setup(state: room.state()))
        stage.allowsCamera = false
        stage.hidesGear = true
        stage.monitor.outsideDim = 1
        stage.onTick = { [weak self, weak stage] _, _ in if let self, let stage { tick(on: stage) } }
    }

    /// The table that has the stage. A screen that goes is still there when the next one comes, and must not clear what
    /// that one has put up.
    @ObservationIgnored private static weak var inUse: Turntable?

    func leave(_ stage: Stage) {
        guard Self.inUse === self else { return }
        Self.inUse = nil
        stage.onTick = nil
        stage.exhibits = []
    }

    /// Something else on the table. Another model of the same thing keeps the way it is turned, and comes in with a swing.
    func put(_ item: String, _ model: String) {
        guard item != self.item || model != self.model, let new = Showroom(item, model) else { return }
        let isOther = item != self.item, before = moves
        room = new
        (self.item, self.model, parts, isLamp) = (item, model, new.parts, new.isLamp)
        picked = nil
        missing = []
        places = [:]
        moves = Dictionary(uniqueKeysWithValues: new.actions.map { ($0.id, isOther ? Double($0.amount) : before[$0.id] ?? Double($0.amount)) })
        if isOther {
            goal = Pose()
            now = Pose(turn: -0.9, zoom: 0.84)
            spread = 0
            isBurning = false
        } else {
            now.turn -= 0.8
        }
        lastTick = CACurrentMediaTime()
    }

    // MARK: The hand

    /// Turned by a drag, in points.
    func drag(_ dx: Double, _ dy: Double) {
        turnsByItself = false
        goal.turn += Float(dx) * 0.0095
        goal.pitch = min(max(goal.pitch + Float(dy) * 0.006, -0.12), 1.25)
    }

    func zoom(by factor: Double) { goal.zoom = min(max(goal.zoom * Float(factor), 0.7), 4.5) }

    /// Back to where it stood when it was put there.
    func settle() {
        picked = nil
        goal.zoom = 1
        goal.pitch = 0.2
        goal.turn = nearest(0)
    }

    /// The same side of the thing, without going the long way round.
    private func nearest(_ turn: Float) -> Float { turn + ((goal.turn - turn) / (2 * .pi)).rounded() * 2 * .pi }

    private func show(_ part: String?) {
        guard let part, let turn = room?.turn(toShow: part) else { return }
        turnsByItself = false
        goal.turn = nearest(turn)
    }

    // MARK: Every picture

    private func tick(on stage: Stage) {
        let clock = CACurrentMediaTime(), dt = Float(min(clock - lastTick, 0.1))
        lastTick = clock
        guard var room else { return }
        func ease(_ a: inout Float, _ b: Float, _ rate: Float) { a += (b - a) * (1 - exp(-dt * rate)) }
        if turnsByItself, picked == nil, spread < 0.05, !isBurning { goal.turn += dt * 0.2 }
        ease(&now.turn, goal.turn, 7)
        ease(&now.pitch, goal.pitch, 7)
        ease(&now.zoom, goal.zoom * (isBurning ? 0.86 : 1) * (picked == nil ? 1 : 1.25), 5)
        ease(&now.spread, Float(spread), 6)
        ease(&now.burn, isBurning ? 1 : 0, isBurning ? 4 : 9)
        // The last little bit is never seen, but it would keep every shadow on the set from being used again.
        if abs(now.spread - Float(spread)) < 0.0005 { now.spread = Float(spread) }
        room.set(turn: now.turn, spread: now.spread)
        (room.pitch, room.zoom, room.gaze) = (now.pitch, now.zoom, picked)
        room.exhibit.picked = picked
        room.exhibit.missing = missing
        for (id, amount) in moves {
            var here = room.exhibit.moves[id] ?? Float(amount)
            ease(&here, Float(amount), 10)
            room.exhibit.moves[id] = here
        }
        for (id, amount) in places {
            var here = room.exhibit.apart[id] ?? now.spread
            ease(&here, Float(amount), 7)
            room.exhibit.apart[id] = here
        }
        if places.isEmpty { room.exhibit.apart = [:] }
        if isLamp { room.light(now.burn < 0.004 ? 0 : now.burn) }
        self.room = room
        stage.setup.state = room.state()
        stage.exhibits = [room.exhibit]
    }

    // MARK: Pointing

    /// Where the parts are in the picture, (0, 0) top left, (1, 1) bottom right.
    func anchors(_ camera: CameraState) -> [(id: String, point: SIMD2<Double>)] {
        guard let room else { return [] }
        let geometry = CameraGeometry(camera)
        return parts.compactMap { id in missing.contains(id) ? nil : room.anchor(of: id).flatMap { geometry.project($0) }.map { (id, $0.frame) } }
    }

    func part(at point: SIMD2<Double>, _ camera: CameraState) -> String? { room?.part(at: point, in: camera) }
}
