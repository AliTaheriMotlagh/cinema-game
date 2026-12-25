import FilmScience
import simd
import StageModel
import StudioCore
import SwiftUI
import Wording

/// Walking through a location before it is rented: with any lens, at any hour, with somebody standing where the actors will.
struct WalkScreen: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    var place: Location
    var close: () -> Void
    @State private var tool = Tool.hour
    @State private var hasPeople = true
    @State private var sees = 0

    var body: some View {
        SetScreen(canLook: true) { _ in EmptyView() } top: {
            HStack(spacing: px(8)) {
                MonitorButton(symbol: "xmark", label: "Back to the plan", action: close).accessibilityIdentifier("backToPlan").comesLast()
                Text(place.name.isEmpty ? say("Your location") : place.name).font(.label(15)).lineLimit(1).padding(.horizontal, px(12)).frame(height: px(38)).background(Theme.key, in: .rect(cornerRadius: px(5)))
                Spacer(minLength: 0)
                Text(facts).font(.label(13)).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, px(12)).frame(height: px(38)).background(Theme.key, in: .rect(cornerRadius: px(5))).accessibilityIdentifier("walkFacts")
            }
            .reads()
        } leading: { EmptyView() } trailing: {
            SideButtons {
                MonitorButton(symbol: hasPeople ? "person.2.fill" : "person.2", label: "Somebody to look at", isOn: hasPeople) { hasPeople.toggle(); open(keepingCamera: true) }.accessibilityIdentifier("standIns")
                MonitorButton(symbol: "arrow.triangle.2.circlepath.camera", label: "Look from the next corner") { sees += 1; stand() }.accessibilityIdentifier("nextCorner")
                #if os(iOS)
                if Stage.hasMotion { MonitorButton(symbol: "gyroscope", label: "Look around with the device", isOn: stage.usesMotion) { stage.usesMotion.toggle() } }
                #endif
            }
        } bottom: { ToolDesk(tools: [.hour, .lens, .height], selection: $tool).frame(maxWidth: .infinity) } stick: { WalkControl() } shutter: { EmptyView() }
            .onAppear { open(keepingCamera: false) }
            .onDisappear { stage.usesMotion = false; stage.onTick = nil; game.sound.silence() }
    }

    /// What the lens in hand can do in this room.
    private var facts: String {
        let camera = stage.setup.camera
        guard let who = stage.people.min(by: { simd_distance($0.value.eyes, camera.position) < simd_distance($1.value.eyes, camera.position) })?.value else { return say("\(camera.focalLength, digits: 0) mm") }
        let far = Double(simd_distance(who.eyes, camera.position)), size = who.framed(by: camera)?.shotSize
        return size.map { say("\(camera.focalLength, digits: 0) mm, \(far, digits: 1) m away: \($0.name)") } ?? say("\(camera.focalLength, digits: 0) mm, \(far, digits: 1) m away")
    }

    private func open(keepingCamera: Bool) {
        let camera = stage.setup.camera, hour = keepingCamera ? stage.setup.state.atmosphere.hour : 11
        let faces = Array((game.films.first { $0.own?.locations?.contains { $0.key == place.key } == true }?.cast ?? [:]).sorted { $0.key < $1.key }.map(\.value).prefix(2))
        let people = hasPeople ? zip(["a", "b"], place.marks).enumerated().map { i, pair in ActorState(id: pair.0, cast: faces.indices.contains(i) ? faces[i] : ["mara", "sam"][i], position: pair.1.position, facing: pair.1.facing, posture: pair.1.posture) } : []
        var state = StageState(set: place.id, actors: people, atmosphere: Atmosphere(hour: hour, cloud: 0.1, haze: place.isOutside ? 0.08 : 0.12))
        state.camera.focalLength = 24
        state.camera.family = .modern
        state.camera.exposure.exposureIndex = 800
        stage.open(Setup(state: state, grade: Grade(look: "neutral", lookStrength: 1)))
        stage.hidesGear = true
        if keepingCamera { stage.setup.camera = camera } else { stand() }
        expose()
        game.sound.ambience(set: place.id, isNight: false, gain: 0.5)
    }

    /// From one corner after another, at the height of an eye.
    private func stand() {
        let low = place.low, high = simd_min(place.high, SIMD3(place.width / 2 - 0.12, 9, place.depth / 2 - 0.12)), eye = min(1.62, place.height - 0.4)
        let corners = [SIMD3(high.x, eye, high.z), SIMD3(low.x, eye, high.z), SIMD3(low.x, eye, low.z), SIMD3(high.x, eye, low.z)]
        stage.setup.camera.position = corners[sees % 4] * SIMD3(0.92, 1, 0.92)
        stage.setup.camera.aim(at: SIMD3(0, eye * 0.72, 0))
        stage.setup.camera.focusDistance = Double(simd_length(SIMD2(stage.setup.camera.position.x, stage.setup.camera.position.z)))
        stage.cut()
    }

    /// Nobody measures light while they look for a place, so the camera does it by itself, as slowly as an eye. A night stays a night.
    private func expose() {
        stage.setup.camera.exposure.tStop = 4
        stage.setup.camera.exposure.neutralDensity = place.isOutside ? 6 : 2
        stage.onTick = { [stage] _, _ in
            guard let picture = stage.reading?.scope?.graded, !picture.isEmpty else { return }
            var sum = 0, count = 0
            for i in stride(from: 1, to: picture.count, by: 28) { sum += Int(picture[i]); count += 1 }
            let error = log2(0.42 / max(Double(sum) / Double(max(count, 1)) / 255, 0.02))
            guard abs(error) > 0.12 else { return }
            stage.setup.camera.exposure.neutralDensity = min(max(stage.setup.camera.exposure.neutralDensity - error * 0.035, -3), 11)
        }
    }
}
