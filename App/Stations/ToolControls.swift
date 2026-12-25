import FilmScience
import simd
import StageModel
import StudioCore
import SwiftUI
import Wording

extension Tool {
    var name: String {
        switch self {
        case .move: "Move"
        case .height: "Height"
        case .lens: "Lens"
        case .iris: "Iris"
        case .focus: "Focus"
        case .shutter: "Shutter"
        case .frameRate: "Speed"
        case .sensitivity: "ISO"
        case .filter: "ND"
        case .whiteBalance: "White"
        case .roll: "Roll"
        case .support: "Support"
        case .aspect: "Frame|its shape"
        case .family: "Glass"
        case .diffusion: "Diffusion"
        case .lights: "Lamps"
        case .grip: "Grip"
        case .practicals: "Practicals"
        case .hour: "Hour"
        case .haze: "Haze"
        case .rain: "Water"
        case .paint: "Paint"
        case .wardrobe: "Wardrobe"
        case .powder: "Powder"
        case .dressing: "Dressing"
        case .blocking: "Blocking"
        case .grade: "Grade"
        case .key: "Key|the green screen"
        }
    }

    /// Tools that need more than a dial open in the side panel.
    var hasPanel: Bool { [.lights, .grip, .practicals, .paint, .wardrobe, .dressing, .blocking, .grade, .key].contains(self) }
}

/// Connects camera and set values to dials.
struct ToolBinding {
    let stage: Stage
    let tool: Tool

    var spec: DialSpec? {
        let camera = stage.setup.camera
        switch tool {
        case .lens: return DialSpec(title: "Focal length", values: camera.family.focalLengths, label: { String(format: "%.0f mm", $0) })
        case .iris:
            let stops = Exposure.thirdStops(from: camera.family.widestStop, to: 22)
            return DialSpec(title: "Iris", values: stops, label: { Exposure.name(ofStop: $0) }, isMajor: { v in Exposure.fullStops.contains { abs($0 - v) < 0.06 } })
        case .focus:
            let marks = [0.4, 0.5, 0.7, 1, 1.5, 2, 3, 4, 6, 10, 20], near = camera.family.closestFocus
            var values = (0 ... 150).map { near * pow(30 / near, Double($0) / 150) }
            for m in marks { if let i = values.indices.min(by: { abs(values[$0] - m) < abs(values[$1] - m) }) { values[i] = m } }
            return DialSpec(title: "Focus", values: values, label: { DistanceFormat.metres($0) }, isMajor: { marks.contains($0) })
        case .shutter: return DialSpec(title: "Shutter angle", values: [45, 60, 72, 90, 108, 120, 135, 144, 150, 160, 165, 170, 172.8, 175, 180, 190, 200, 216, 240, 270, 300, 330, 358], label: { $0 == 172.8 ? "172.8°" : String(format: "%.0f°", $0) })
        case .frameRate: return DialSpec(title: "Frames a second", values: [12, 18, 24, 25, 30, 48, 60, 96, 120], label: { String(format: "%.0f", $0) })
        case .sensitivity: return DialSpec(title: "Sensitivity", values: [100, 125, 160, 200, 250, 320, 400, 500, 640, 800, 1000, 1280, 1600, 2000, 2560, 3200], label: { String(format: "%.0f", $0) }, isMajor: { [100, 200, 400, 800, 1600, 3200].contains($0) })
        case .filter: return DialSpec(title: "ND filter", values: Exposure.ndFilters, label: { $0 == 0 ? say("Clear") : say("\($0, digits: 0) stops") })
        case .whiteBalance: return DialSpec(title: "White balance", values: Array(stride(from: 2000.0, through: 10000, by: 100)), label: { String(format: "%.0f K", $0) }, isMajor: { [2000, 2700, 3200, 4300, 5600, 6500, 8000, 10000].contains($0) })
        case .roll: return DialSpec(title: "Roll", values: Array(stride(from: -30.0, through: 30, by: 1)), label: { numeral($0, digits: 0, unit: "°") }, isMajor: { $0.truncatingRemainder(dividingBy: 10) == 0 })
        case .height:
            let range = camera.support.heightRange, high = min(Double(range.upperBound), Double(stage.manifest?.high.y ?? 3) - 0.1)
            return DialSpec(title: "Camera height", values: Array(stride(from: 0.2, through: max(high, 2), by: 0.05)).map { ($0 * 100).rounded() / 100 }, label: { say("\($0, digits: 2) m") }, isMajor: { abs(($0 * 2).rounded() - $0 * 2) < 0.01 })
        case .diffusion: return percent("Lens diffusion")
        case .haze: return percent("Haze")
        case .rain: return percent("Water on the ground")
        case .powder: return percent("Powder")
        case .hour: return DialSpec(title: "Time of day", values: Array(stride(from: 5.0, through: 21, by: 0.1)).map { ($0 * 10).rounded() / 10 }, label: { numerals(String(format: "%02d:%02d", Int($0), Int(($0 * 60).rounded()) % 60)) }, isMajor: { $0.truncatingRemainder(dividingBy: 1) == 0 })
        default: return nil
        }
    }

    private func percent(_ title: String) -> DialSpec {
        DialSpec(title: title, values: (0 ... 40).map { Double($0) / 40 }, label: { say("\($0 * 100, digits: 0)%") }, isMajor: { ($0 * 40).rounded().truncatingRemainder(dividingBy: 10) == 0 })
    }

    var value: Binding<Double> {
        Binding(get: { get() }, set: { set($0) })
    }

    private func get() -> Double {
        let c = stage.setup.camera, a = stage.setup.state.atmosphere
        return switch tool {
        case .lens: c.focalLength
        case .iris: c.exposure.tStop
        case .focus: c.focusDistance
        case .shutter: c.exposure.shutterAngle
        case .frameRate: c.exposure.frameRate
        case .sensitivity: c.exposure.exposureIndex
        case .filter: c.exposure.neutralDensity
        case .whiteBalance: c.whiteBalance
        case .roll: Double(c.roll) * 180 / .pi
        case .height: Double(c.position.y)
        case .diffusion: c.diffusion
        case .haze: a.haze
        case .rain: a.wetness
        case .hour: a.hour
        case .powder: stage.setup.state.actors.first?.powder ?? 0
        default: 0
        }
    }

    private func set(_ v: Double) {
        switch tool {
        case .lens: stage.setup.camera.focalLength = v
        case .iris: stage.setup.camera.exposure.tStop = v
        case .focus: stage.setup.camera.focusDistance = v
        case .shutter: stage.setup.camera.exposure.shutterAngle = v
        case .frameRate: stage.setup.camera.exposure.frameRate = v
        case .sensitivity: stage.setup.camera.exposure.exposureIndex = v
        case .filter: stage.setup.camera.exposure.neutralDensity = v
        case .whiteBalance: stage.setup.camera.whiteBalance = v
        case .roll: stage.setup.camera.roll = Float(v * .pi / 180)
        case .height: stage.setup.camera.position.y = Float(v)
        case .diffusion: stage.setup.camera.diffusion = v
        case .haze: stage.setup.state.atmosphere.haze = v
        case .rain: stage.setup.state.atmosphere.wetness = v
        case .hour: stage.setup.state.atmosphere.hour = v
        case .powder: if !stage.setup.state.actors.isEmpty { stage.setup.state.actors[0].powder = v }
        default: break
        }
    }

    /// Short reading for the tool's button.
    var reading: String {
        let c = stage.setup.camera
        switch tool {
        case .move: return say("Stick")
        case .support: return c.support.name.said
        case .aspect: return c.aspect.name.said
        case .family: return c.family.name.said
        case .lights: return numeral(stage.setup.state.lights.count { $0.isOn })
        case .grip: return numeral(stage.setup.state.grip.count)
        case .paint, .wardrobe, .dressing, .blocking, .practicals, .key, .grade: return ""
        default:
            guard let spec else { return "" }
            return spec.label(get())
        }
    }
}

/// The controls under the picture: a dial or a row of choices for the tool in hand.
struct ToolControl: View {
    @Environment(Stage.self) private var stage
    var tool: Tool
    var isFlat = false
    var showsReading = true

    private static var moveHelp: String {
        #if os(tvOS)
        say("Choose Operate, then swipe on the remote. Play/Pause changes between aiming, walking and lifting.")
        #elseif os(macOS)
        say("Drag the picture to aim. W, A, S and D walk the camera, Q and E lower and lift it. Scroll to push in.")
        #elseif os(visionOS)
        say("Pinch and drag the picture to aim. Use the stick to walk the camera.")
        #else
        say("Drag the picture to aim, pinch to push in. Use the stick to walk the camera.")
        #endif
    }

    var body: some View {
        @Bindable var stage = stage
        let binding = ToolBinding(stage: stage, tool: tool)
        Group {
            if let spec = binding.spec {
                Dial(spec: spec, value: binding.value, isFlat: isFlat, showsReading: showsReading)
            } else {
                switch tool {
                case .aspect: Choices(options: FrameAspect.allCases.map { ($0, $0.name) }, selection: $stage.setup.camera.aspect)
                case .support: Choices(options: CameraSupport.allCases.map { ($0, $0.name) }, selection: $stage.setup.camera.support)
                case .family: Choices(options: LensFamily.allCases.map { ($0, $0.name) }, selection: Binding(get: { stage.setup.camera.family }, set: { family in
                        stage.setup.camera.family = family
                        stage.setup.camera.focalLength = family.focalLengths.min { abs($0 - stage.setup.camera.focalLength) < abs($1 - stage.setup.camera.focalLength) } ?? 50
                        stage.setup.camera.exposure.tStop = max(stage.setup.camera.exposure.tStop, family.widestStop)
                    }))
                case .move: Text(Self.moveHelp).font(.label(14)).foregroundStyle(Theme.dim).multilineTextAlignment(.center).frame(minHeight: px(44))
                default: EmptyView()
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// The tools of a job and the control of the one in hand. On a phone they share a line when they fit.
struct ToolDesk: View {
    @Environment(\.room) private var room
    var tools: [Tool]
    @Binding var selection: Tool

    private var isFlat: Bool { room.isHandheld }

    var body: some View {
        Group {
            if !isFlat {
                VStack(spacing: px(2)) { row; control }
            } else if selection.hasPanel {
                row
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: px(12)) {
                        if tools.count > 1 { ToolRow(tools: tools, selection: $selection, isWhole: true) }
                        control.frame(minWidth: px(250), idealWidth: px(250), maxWidth: .infinity)
                    }
                    VStack(spacing: px(2)) { row; control }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var row: some View { if tools.count > 1 { ToolRow(tools: tools, selection: $selection) } }
    @ViewBuilder private var control: some View { if !selection.hasPanel { ToolControl(tool: selection, isFlat: isFlat, showsReading: !isFlat || tools.count < 2).frame(maxWidth: px(640)) } }
}

/// The row of tools.
struct ToolRow: View {
    @Environment(Stage.self) private var stage
    var tools: [Tool]
    @Binding var selection: Tool
    /// Shows every tool, and takes the width that needs.
    var isWhole = false

    var body: some View {
        if isWhole {
            buttons.fixedSize()
        } else {
            ScrollView(.horizontal) { buttons }
                .scrollIndicators(.never)
                .scrollClipDisabled(!Device.canPoint)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        }
    }

    private var buttons: some View {
        HStack(spacing: px(5)) {
            ForEach(tools, id: \.self) { tool in
                let isOn = tool == selection, reading = ToolBinding(stage: stage, tool: tool).reading
                Button { selection = tool; Haptics.click() } label: {
                    HStack(spacing: px(6)) {
                        Text(tool.name.said).font(.label(13)).foregroundStyle(isOn ? Theme.black.opacity(0.6) : Theme.dim)
                        if !reading.isEmpty { Text(reading).font(.gear(17)).foregroundStyle(isOn ? Theme.black : .white) }
                    }
                    .lineLimit(1).padding(.horizontal, px(11)).frame(height: px(36)).background(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(Theme.key), in: .rect(cornerRadius: px(5))).frame(minHeight: px(44)).contentShape(.rect)
                }
                .buttonStyle(Press())
                .accessibilityLabel(tool.name.said).accessibilityValue(reading).accessibilityAddTraits(isOn ? .isSelected : []).accessibilityIdentifier("tool.\(tool.rawValue)")
            }
        }
    }
}
