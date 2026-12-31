import FilmScience
import Metal
import StageModel
import StageShared
import simd

/// What the displays on a set show, and how bright they have to be to look right to whoever sees them.
struct Screens {
    var picture: MTLTexture
    /// In cd/m².
    var light: Float
}

/// The monitor of the film camera: a small picture with a memory of its own.
final class LivePicture {
    /// What the lab writes, ready for a screen.
    let picture: MTLTexture
    /// The same picture as amounts of light, for a display that stands on the set.
    let light: MTLTexture
    var memory = StageRenderer.Memory()
    /// When it was last drawn, and from where.
    var time = -1.0
    var camera: CameraState?
    /// What stood about on a photograph, ready to be drawn.
    var dressing: (key: Int, solid: [Drawable], glass: [Drawable])?

    var height: Int { picture.height }

    init(device: MTLDevice, height: Int) throws {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: height * 16 / 9, height: height, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead, .pixelFormatView]
        d.storageMode = .private
        guard let picture = device.makeTexture(descriptor: d), let light = picture.makeTextureView(pixelFormat: .rgba8Unorm_srgb) else { throw StageError.allocationFailed("monitor") }
        picture.label = "monitor"
        (self.picture, self.light) = (picture, light)
    }
}

/// While somebody walks about on a set, the film camera sees the scene as well. People and lamps are in their places already,
/// so they are only looked at once more, from there and small.
extension StageRenderer {
    /// Fifteen pictures a second are enough for a monitor, and leave room for everything else.
    private static let pause = 1.0 / 15

    /// Draws what the film camera sees, when somebody can see a monitor and it is time for a new picture. Returns whether it did.
    func encodeLive(beside p: Prepared, to target: MTLTexture, commands: MTLCommandBuffer) throws -> Bool {
        guard let feed = p.frame.feed, feed.place != nil || showsMonitor(p) else { return false }
        let live = try monitor(for: feed.place, on: target), gap = p.frame.time - live.time
        // Stills hardly move their clock, and there every picture counts.
        let isStill = gap >= 0 && gap < 0.001, isNew = p.frame.isCut || live.camera == nil || gap < 0 || gap > 0.5
        guard isNew || isStill || gap > Self.pause - 0.006 else { return false }
        let hasMoved = live.camera.map { simd_distance($0.position, feed.camera.position) > 0.4 || $0.focalLength != feed.camera.focalLength } ?? true
        (live.time, live.camera) = (p.frame.time, feed.camera)

        var frame = p.frame
        frame.viewer = nil
        frame.feed = nil
        frame.hidesGear = true
        frame.meters = []
        frame.state.camera = feed.camera
        frame.grade = feed.grade
        frame.monitor = Monitor()
        frame.monitor.outsideDim = 0
        frame.headroom = 1
        frame.window = .fitted(aspect: feed.camera.aspect.rawValue, in: SIMD2(16, 9))
        frame.isCut = isNew || hasMoved

        swap(&memory, &live.memory)
        defer { swap(&memory, &live.memory) }
        let targets = try targets(live.picture.width, live.picture.height), exposure = Float(feed.camera.exposure.luminanceScale)
        // Walls that somebody has rolled away for whoever walks about are where they belong in the film.
        let back = p.frame.state.struck.subtracting(feed.struck).flatMap { struckDrawables[$0] ?? [] }.filter { !$0.material.isGlass }
        var solid = p.solid, glass = p.glass
        // On a photograph things stand where they stood, and nobody has them in their hands.
        if let old = feed.dressing {
            if live.dressing?.key != old.hashValue {
                let all = try dress(old)
                live.dressing = (old.hashValue, all.filter { !$0.material.isGlass }, all.filter(\.material.isGlass))
            }
            let built = setDrawables.prefix(builtCount)
            solid = built.filter { !$0.material.isGlass } + (live.dressing?.solid ?? [])
            glass = built.filter(\.material.isGlass) + (live.dressing?.glass ?? [])
        } else { live.dressing = nil }
        var seen = try see(
            frame, plan: lighting(p.frame, exposure: exposure), exposure: exposure, solid: solid + back,
            movers: feed.dressing != nil ? [] : p.movers.filter { one in !one.isPaintedOut && !(one.owner.map(feed.hidden.contains) ?? false) }, glass: glass,
            targets: targets, isLive: true
        )
        // What moves remembers where it was one picture ago, and not one picture of the monitor: no streaks here.
        seen.delta = 0
        try encodeSurfaces(seen, targets: targets, mirror: nil, commands: commands)
        try encodeScreenEffects(seen, targets: targets, commands: commands)
        try encodeResolve(seen, targets: targets, commands: commands)
        let picture = try encodeLens(seen, targets: targets, commands: commands)
        try encodeLab(seen, picture: picture, targets: targets, output: live.picture, commands: commands)
        return true
    }

    /// The monitor picture that is there, for the displays in a view with this exposure.
    func screens(for frame: StageFrame, exposure: Float) -> Screens? {
        guard frame.crew.isEmpty == false, let live, live.camera != nil else { return nil }
        return Screens(picture: live.light, light: 1 / max(exposure, 1e-9))
    }

    /// Lays the monitor picture into a corner of the glass.
    func inset(_ place: FrameWindow?, into target: MTLTexture, with encoder: MTLRenderCommandEncoder) throws {
        guard let place, let live, live.camera != nil else { return }
        let size = SIMD2(Double(target.width), Double(target.height)), from = SIMD2<Double>(place.origin) * size, to = simd_min(from + SIMD2<Double>(place.size) * size, size)
        let x = max(0, Int(from.x.rounded())), y = max(0, Int(from.y.rounded())), wide = Int(to.x.rounded()) - x, tall = Int(to.y.rounded()) - y
        guard wide > 8, tall > 8 else { return }
        try encoder.setRenderPipelineState(library.screen("copyFragment", format: target.pixelFormat))
        encoder.setViewport(MTLViewport(originX: Double(x), originY: Double(y), width: Double(wide), height: Double(tall), znear: 0, zfar: 1))
        encoder.setScissorRect(MTLScissorRect(x: x, y: y, width: wide, height: tall))
        encoder.setFragmentTexture(live.picture, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    /// As sharp as it is shown, in steps, so that a view that changes a little does not start over.
    private func monitor(for place: FrameWindow?, on target: MTLTexture) throws -> LivePicture {
        let most = min(540, quality.maxHeight * 3 / 5)
        guard let place else {
            if let live { return live }
            return try monitor(height: min(270, most))
        }
        let wanted = Double(place.size.y) * Double(target.height), height = min(most, max(180, Int((wanted / 90).rounded(.up)) * 90))
        if let live, live.height == height { return live }
        return try monitor(height: height)
    }

    private func monitor(height: Int) throws -> LivePicture {
        let new = try LivePicture(device: device, height: height / 9 * 9)
        live = new
        return new
    }

    /// Somebody stands near enough to a display to see what is on it.
    private func showsMonitor(_ p: Prepared) -> Bool {
        let eye = p.camera.position, frustum = Frustum(p.viewProjection, isBounded: false)
        func isSeen(_ item: Drawable) -> Bool {
            guard item.screen != nil else { return false }
            let size = simd_length(item.high - item.low), away = simd_distance((item.low + item.high) / 2, eye)
            return size / max(away, 0.1) > 0.03 && frustum.sees(item.low, item.high)
        }
        return p.solid.contains(where: isSeen) || p.movers.contains(where: isSeen)
    }
}
