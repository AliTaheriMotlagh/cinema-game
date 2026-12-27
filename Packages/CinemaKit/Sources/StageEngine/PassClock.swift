import Foundation
import Metal
import StageShared
import simd

/// Where the time of a picture goes, pass by pass. The game never asks. `stageshot cost` does, for whoever wants to keep a
/// device cool and has to know what is worth the trouble.
public final class PassClock {
    public struct Lap: Sendable {
        public var name: String
        /// Seconds for the corners, and for the points between them. A computation has only the second.
        public var corners: Double
        public var points: Double
    }

    /// Every lamp of the last picture: what it is, how strong it is on something white three metres away, how far it is asked, and
    /// how many of the things that were drawn asked it.
    public internal(set) var lamps: [String] = []
    var asked: [Int] = []

    private static let most = 1024
    private let samples: MTLCounterSampleBuffer
    private var names: [String] = []

    /// Nil where the graphics cannot be asked.
    public init?(_ device: MTLDevice) {
        guard device.supportsCounterSampling(.atStageBoundary), let set = device.counterSets?.first(where: { $0.name == MTLCommonCounterSet.timestamp.rawValue }) else { return nil }
        let shape = MTLCounterSampleBufferDescriptor()
        shape.counterSet = set
        shape.sampleCount = Self.most
        shape.storageMode = .shared
        guard let samples = try? device.makeCounterSampleBuffer(descriptor: shape) else { return nil }
        self.samples = samples
    }

    /// Where the four times of the next pass go, or nil when there is no more room.
    private func place(for name: String) -> Int? {
        guard names.count * 4 + 3 < Self.most else { return nil }
        names.append(name)
        return (names.count - 1) * 4
    }

    func time(_ pass: MTLRenderPassDescriptor, _ name: String) {
        guard let at = place(for: name), let row = pass.sampleBufferAttachments[0] else { return }
        row.sampleBuffer = samples
        row.startOfVertexSampleIndex = at
        row.endOfVertexSampleIndex = at + 1
        row.startOfFragmentSampleIndex = at + 2
        row.endOfFragmentSampleIndex = at + 3
    }

    func time(_ pass: MTLComputePassDescriptor, _ name: String) {
        guard let at = place(for: name), let row = pass.sampleBufferAttachments[0] else { return }
        row.sampleBuffer = samples
        row.startOfEncoderSampleIndex = at + 2
        row.endOfEncoderSampleIndex = at + 3
    }

    /// What everything since the last time has taken. The graphics have to be done with it: see `waitUntilIdle`.
    public func laps() -> [Lap] {
        defer { names = [] }
        guard !names.isEmpty, let data = try? samples.resolveCounterRange(0 ..< names.count * 4) else { return [] }
        let times = data.withUnsafeBytes { Array($0.bindMemory(to: MTLCounterResultTimestamp.self)) }.map(\.timestamp)
        func gap(_ i: Int) -> Double {
            let (from, to) = (times[i], times[i + 1])
            guard from != MTLCounterErrorValue, to != MTLCounterErrorValue, to > from, from > 0 else { return 0 }
            return Double(to - from) / 1e9
        }
        return names.enumerated().map { i, name in Lap(name: name, corners: gap(i * 4), points: gap(i * 4 + 2)) }
    }
}

extension StageRenderer {
    func note(_ plan: LightingPlan) {
        guard let clock else { return }
        clock.lamps = plan.lights.enumerated().map { i, l in
            let area = 4 * l.right.w * l.up.w, strength = max(l.radiance.x, l.radiance.y, l.radiance.z) * area / (9 * Float.pi)
            let kind = l.direction.w == Float(LIGHT_KIND_SUN) ? "sun" : l.direction.w == Float(LIGHT_KIND_OMNI) ? "round" : "panel"
            return String(format: "%@ %@, %.2f by %.2f m, %.4f, %.0f m, shadow %.0f, asked %d times", plan.ids[i], kind, l.right.w * 2, l.up.w * 2, strength, l.position.w, l.shadow.x, clock.asked.indices.contains(i) ? clock.asked[i] : 0)
        }
        clock.asked = Array(repeating: 0, count: plan.lights.count)
    }

    /// A pass with a name, on the clock if there is one.
    func rendering(_ commands: MTLCommandBuffer, _ pass: MTLRenderPassDescriptor, _ name: String) -> MTLRenderCommandEncoder? {
        clock?.time(pass, name)
        let encoder = commands.makeRenderCommandEncoder(descriptor: pass)
        encoder?.label = name
        return encoder
    }

    func computing(_ commands: MTLCommandBuffer, _ name: String) -> MTLComputeCommandEncoder? {
        let pass = MTLComputePassDescriptor()
        clock?.time(pass, name)
        let encoder = commands.makeComputeCommandEncoder(descriptor: pass)
        encoder?.label = name
        return encoder
    }
}
