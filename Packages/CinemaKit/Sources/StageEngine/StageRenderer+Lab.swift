import CoreGraphics
import FilmScience
import Foundation
import Metal
import StageModel
import StageShared
import simd

/// The optical and photographic half of the renderer: anti-aliasing, focus, shutter, glow, lab and scopes.
extension StageRenderer {
    /// Blends the new picture with the ones before it, which removes jagged edges and noise.
    func encodeResolve(_ p: Prepared, targets t: RenderTargets, commands: MTLCommandBuffer) throws {
        var u = screenUniforms(p, targets: t)
        u.historyWeight = memory.hasHistory ? 0.92 : 0
        let next = 1 - memory.historyIndex
        try pass("temporal", to: t.history[next], commands: commands) { encoder in
            encoder.setFragmentBytes(&u, length: MemoryLayout<ScreenUniforms>.stride, index: 0)
            encoder.setFragmentTexture(t.color, index: 0)
            encoder.setFragmentTexture(t.history[memory.historyIndex], index: 1)
            encoder.setFragmentTexture(t.velocity, index: 2)
            encoder.setFragmentTexture(t.depth, index: 3)
        }
        memory.historyIndex = next
        memory.hasHistory = true
    }

    private func lensUniforms(_ p: Prepared, targets t: RenderTargets) -> LensUniforms {
        let camera = p.camera, family = camera.family
        var u = LensUniforms()
        u.resolution = SIMD2(Float(t.width), Float(t.height))
        u.texel = 1 / u.resolution
        u.nearPlane = p.uniforms.cameraForward.w
        u.focusDistance = Float(camera.focusDistance)
        if p.frame.viewer == nil {
            let f = camera.focalLength / 1000, focus = max(camera.focusDistance, f * 1.5)
            let framePixels = Double(t.height) * Double(p.frame.window.size.y)
            u.blurScale = Float(0.5 * (f * f / camera.exposure.tStop) / (focus - f) / (camera.gate.height / 1000) * framePixels)
        }
        u.maxBlur = min(96, 0.105 * Float(t.height))
        let stopped = max(0, log2(camera.exposure.tStop / family.widestStop))
        u.blades = stopped < 0.25 ? 0 : Float(family.irisBlades)
        u.bladeRotation = 0.3
        u.squeeze = Float(family.squeeze)
        u.catsEye = Float((family == .modern ? 0.28 : 0.5) * max(0, 1 - stopped / 2))
        u.edgeBrightness = Float(family.edgeBrightness)
        if p.delta > 0.001, p.delta < 0.12 { u.shutter = Float(min(camera.exposure.exposureTime / p.delta, 2)) }
        u.maxStreak = 0.08 * Float(t.height)
        u.frameIndex = p.uniforms.frameIndex
        u.taps = Int32(quality.focusTaps)
        return u
    }

    /// Focus blur, then motion blur, then glow. Returns the finished picture.
    func encodeLens(_ p: Prepared, targets t: RenderTargets, commands: MTLCommandBuffer) throws -> MTLTexture {
        var u = lensUniforms(p, targets: t)
        let size = MemoryLayout<LensUniforms>.stride
        var picture = t.history[memory.historyIndex]
        if u.blurScale > 0.3 {
            try pass("focusPrepare", to: t.prepared, commands: commands) { encoder in
                encoder.setFragmentBytes(&u, length: size, index: 0)
                encoder.setFragmentTexture(picture, index: 0)
                encoder.setFragmentTexture(t.depth, index: 1)
            }
            if let blit = commands.makeBlitCommandEncoder() {
                blit.generateMipmaps(for: t.prepared)
                blit.endEncoding()
            }
            try pass("focusTile", to: t.focusTiles, commands: commands) { encoder in
                encoder.setFragmentBytes(&u, length: size, index: 0)
                encoder.setFragmentTexture(t.prepared, index: 0)
            }
            try pass("focusSpread", to: t.focusSpread, commands: commands) { $0.setFragmentTexture(t.focusTiles, index: 0) }
            try pass("focusGather", to: t.gathered, commands: commands) { encoder in
                encoder.setFragmentBytes(&u, length: size, index: 0)
                encoder.setFragmentTexture(t.prepared, index: 0)
                encoder.setFragmentTexture(t.focusSpread, index: 1)
            }
            try pass("focusFill", to: t.filled, commands: commands) { $0.setFragmentTexture(t.gathered, index: 0) }
            try pass("focusBlend", to: t.focused, commands: commands) { encoder in
                encoder.setFragmentBytes(&u, length: size, index: 0)
                encoder.setFragmentTexture(picture, index: 0)
                encoder.setFragmentTexture(t.filled, index: 1)
                encoder.setFragmentTexture(t.depth, index: 2)
            }
            picture = t.focused
        }
        if u.shutter > 0, !p.frame.isCut {
            try pass("motionTile", to: t.motionTiles, commands: commands) { encoder in
                encoder.setFragmentBytes(&u, length: size, index: 0)
                encoder.setFragmentTexture(t.velocity, index: 0)
            }
            try pass("motionSpread", to: t.motionSpread, commands: commands) { $0.setFragmentTexture(t.motionTiles, index: 0) }
            try pass("motionBlur", to: t.moved, commands: commands) { encoder in
                encoder.setFragmentBytes(&u, length: size, index: 0)
                encoder.setFragmentTexture(picture, index: 0)
                encoder.setFragmentTexture(t.velocity, index: 1)
                encoder.setFragmentTexture(t.depth, index: 2)
                encoder.setFragmentTexture(t.motionSpread, index: 3)
            }
            picture = t.moved
        }
        try encodeGlow(p, source: picture, targets: t, commands: commands)
        return picture
    }

    /// Veiling glare, streaks and ghosts.
    func encodeGlow(_ p: Prepared, source: MTLTexture, targets t: RenderTargets, commands: MTLCommandBuffer) throws {
        for (i, level) in t.bloom.enumerated() {
            var first: Float = i == 0 ? 1 : 0
            try pass("bloomDown", to: level, commands: commands) { encoder in
                encoder.setFragmentBytes(&first, length: 4, index: 0)
                encoder.setFragmentTexture(i == 0 ? source : t.bloom[i - 1], index: 0)
            }
        }
        let family = p.camera.family
        let isThroughLens = p.frame.viewer == nil
        // Without a matte box, light from outside the frame strikes the glass and washes over it.
        let exposed = p.camera.matteBox ? 0.6 : 1.5
        var flareUniforms = FlareUniforms(
            streak: isThroughLens ? Float(family.streak * 0.9) : 0, ghosts: isThroughLens ? Float(family.flare * exposed) : 0, threshold: 4,
            aspect: Float(t.width) / Float(t.height)
        )
        try pass("flare", to: t.flare, commands: commands) { encoder in
            encoder.setFragmentBytes(&flareUniforms, length: MemoryLayout<FlareUniforms>.stride, index: 0)
            encoder.setFragmentTexture(t.bloom[1], index: 0)
        }
        var spread: Float = 1.2
        for i in stride(from: t.bloom.count - 1, to: 2, by: -1) {
            try pass("bloomUp", to: t.bloom[i - 1], commands: commands, load: .load, blend: .mix, blendAmount: 0.58) { encoder in
                encoder.setFragmentBytes(&spread, length: 4, index: 0)
                encoder.setFragmentTexture(t.bloom[i], index: 0)
            }
        }
    }

    // MARK: Lab

    func labUniforms(_ p: Prepared, picture: MTLTexture, output: SIMD2<Float>, isMeasuring: Bool = false) -> LabUniforms {
        let camera = p.camera, family = camera.family, grade = p.frame.grade, look = FilmLook.named(grade.look)
        let isThroughLens = p.frame.viewer == nil
        var u = LabUniforms()
        let balance = ColorScience.whiteBalance(
            kelvin: isThroughLens ? camera.whiteBalance : Self.eyeBalance(p.frame), tint: isThroughLens ? camera.tint : 0
        )
        u.whiteBalance = simd_float4x4(columns: (
            SIMD4(SIMD3<Float>(balance.columns.0), 0), SIMD4(SIMD3<Float>(balance.columns.1), 0), SIMD4(SIMD3<Float>(balance.columns.2), 0), SIMD4(0, 0, 0, 1)
        ))
        u.lift = SIMD4(SIMD3<Float>(grade.lift), 0)
        u.gamma = SIMD4(SIMD3<Float>(grade.gamma), 0)
        u.gain = SIMD4(SIMD3<Float>(grade.gain), 0)
        let shift = RGB(grade.temperature, 0, -grade.temperature) * 0.06 + RGB(grade.tint, -grade.tint, grade.tint) * 0.03
        u.balance = SIMD4(SIMD3<Float>(shift), Float(pow(2, grade.exposure)))
        u.lookShadow = SIMD4(SIMD3<Float>(look.shadow), Float(look.blackLevel * grade.lookStrength))
        u.lookHighlight = SIMD4(SIMD3<Float>(look.highlight), Float(look.shoulder))
        u.lookMix = SIMD4(Float(look.saturation), Float(look.contrast), Float(look.separation), Float(grade.lookStrength))
        u.dye = SIMD4(SIMD3<Float>(RGB.one + (look.dye - RGB.one) * grade.lookStrength), Float(look.twoStrip * grade.lookStrength))
        u.paint = SIMD4(SIMD3<Float>(look.paint), look.paint == .zero ? 0 : Float(grade.lookStrength))
        u.contrast = Float(grade.contrast)
        u.saturation = Float(grade.saturation)
        u.frameRect = SIMD4(p.frame.window.origin.x, p.frame.window.origin.y, p.frame.window.size.x, p.frame.window.size.y)
        u.crop = isMeasuring ? u.frameRect : SIMD4(0, 0, 1, 1)
        u.resolution = SIMD2(Float(picture.width), Float(picture.height))
        u.outputResolution = output
        u.frameIndex = p.uniforms.frameIndex

        // Bigger sensors gather more light for the same picture, so they look cleaner.
        let gain = Float(camera.exposure.exposureIndex / 800 * SensorFormat.super35.width / camera.format.width)
        u.clip = Float(Exposure.middleGrey * pow(2, 6.5 + log2(camera.exposure.exposureIndex / 800)))
        let stopped = Float(max(0, log2(camera.exposure.tStop / family.widestStop)))
        if isThroughLens {
            if !isMeasuring {
                u.noise = 0.0009 * gain
                u.shotNoise = 6e-5 * gain
            }
            u.vignette = 0.10 + 0.24 * max(0, 1 - stopped / 2)
            u.distortion = Float(family.distortion)
            u.aberration = Float(family.aberration)
        } else {
            u.clip = 24
            u.eye = isMeasuring ? 0 : 0.45
        }
        u.bloom = Float(family.veil + (camera.matteBox ? 0 : 0.03))
        u.halation = Float(look.halation * grade.lookStrength)
        u.diffusion = Float(camera.diffusion) * 0.62
        // There is no film in an eye.
        u.grain = isMeasuring || !isThroughLens ? 0 : Float(look.grain * grade.lookStrength)
        u.grainSize = Float(look.grainSize)
        u.fade = isMeasuring ? 1 : Float(p.frame.monitor.fade)
        u.headroom = isMeasuring ? 1 : max(1, p.frame.headroom)
        u.flicker = Float(p.frame.flicker)
        u.outsideDim = Float(p.frame.monitor.outsideDim)
        u.view = p.frame.monitor.view.rawValue
        if isThroughLens, !isMeasuring {
            if let zebra = p.frame.monitor.zebra {
                u.tools |= TOOL_ZEBRA
                u.zebraLevel = Float(zebra)
            }
            if p.frame.monitor.peaking { u.tools |= TOOL_PEAKING }
            u.peakingStrength = 0.9
            if p.frame.monitor.isSqueezed { u.squeezePreview = Float(family.squeeze) }
        }
        u.plate = SIMD4(1, 0, 0, 1)
        if let key = p.frame.key {
            u.keyStrength = Float(key.strength)
            u.keyTolerance = Float(key.tolerance)
            u.keySoftness = Float(key.softness)
            u.keySpill = Float(key.spill)
            u.plate = SIMD4(Float(pow(2, key.plateExposure)), Float(key.plateBlur * 6), Float(key.blackLift), Float(max(key.plateScale, 0.2)))
        }
        return u
    }

    /// Eyes get used to lamplight, but never quite. Whoever stands on a set sees it half way between daylight and what the
    /// film camera is set to.
    static func eyeBalance(_ frame: StageFrame) -> Double {
        let daylight = 5000.0
        guard frame.isAtWork else { return daylight }
        return 2e6 / (1e6 / daylight + 1e6 / min(max(frame.state.camera.whiteBalance, 2400), 7500))
    }

    private func develop(
        _ uniforms: LabUniforms, picture: MTLTexture, plate: MTLTexture, targets t: RenderTargets, output: MTLTexture, commands: MTLCommandBuffer,
        then more: (MTLRenderCommandEncoder) throws -> Void = { _ in }
    ) throws {
        var u = uniforms
        try pass("lab", to: output, commands: commands) { encoder in
            encoder.setFragmentBytes(&u, length: MemoryLayout<LabUniforms>.stride, index: 0)
            encoder.setFragmentTexture(picture, index: 0)
            encoder.setFragmentTexture(t.bloom[1], index: 1)
            encoder.setFragmentTexture(t.bloom[2], index: 2)
            encoder.setFragmentTexture(t.flare, index: 3)
            encoder.setFragmentTexture(plate, index: 4)
            encoder.setFragmentTexture(noise, index: 5)
        } then: { try more($0) }
    }

    private func plate(_ p: Prepared) -> MTLTexture {
        p.frame.plate.flatMap { try? content.texture($0) } ?? black
    }

    func encodeLab(_ p: Prepared, picture: MTLTexture, targets t: RenderTargets, output: MTLTexture, commands: MTLCommandBuffer) throws {
        let u = labUniforms(p, picture: picture, output: SIMD2(Float(output.width), Float(output.height)))
        try develop(u, picture: picture, plate: plate(p), targets: t, output: output, commands: commands) { try inset(p.frame.feed?.place, into: output, with: $0) }
    }

    /// Two small copies of the recorded frame, log and graded, read back for scopes and scoring.
    func encodeScopes(_ p: Prepared, picture: MTLTexture, targets t: RenderTargets, commands: MTLCommandBuffer) throws -> MTLBuffer? {
        let height = max(8, Int(Double(ScopeImage.width) / p.camera.aspect.rawValue))
        if scopeTarget?.graded.height != height {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: ScopeImage.width, height: height, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .private
            guard let a = device.makeTexture(descriptor: d), let b = device.makeTexture(descriptor: d) else { throw StageError.allocationFailed("scopes") }
            scopeTarget = (a, b)
        }
        guard let scopeTarget else { return nil }
        let size = SIMD2(Float(ScopeImage.width), Float(height))
        var graded = labUniforms(p, picture: picture, output: size, isMeasuring: true)
        graded.view = MONITOR_GRADED
        var log = graded
        log.view = MONITOR_LOG
        // Measure the picture at the size of the scope, not single pixels of it.
        let source = t.bloom[0].width >= ScopeImage.width ? t.bloom[0] : picture
        try develop(graded, picture: source, plate: plate(p), targets: t, output: scopeTarget.graded, commands: commands)
        try develop(log, picture: source, plate: plate(p), targets: t, output: scopeTarget.log, commands: commands)
        let bytes = ScopeImage.width * height * 4
        guard let buffer = device.makeBuffer(length: bytes * 2, options: .storageModeShared), let blit = commands.makeBlitCommandEncoder() else { return nil }
        for (i, texture) in [scopeTarget.log, scopeTarget.graded].enumerated() {
            blit.copy(
                from: texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(), sourceSize: MTLSize(width: ScopeImage.width, height: height, depth: 1),
                to: buffer, destinationOffset: i * bytes, destinationBytesPerRow: ScopeImage.width * 4, destinationBytesPerImage: bytes
            )
        }
        blit.endEncoding()
        return buffer
    }

    // MARK: Files

    /// Copies a finished picture into another texture and waits for it, for writing movie frames.
    public func lay(_ source: MTLTexture, into target: MTLTexture, at origin: MTLOrigin) throws {
        guard let commands = queue.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder() else { throw StageError.noGPU }
        blit.copy(
            from: source, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(), sourceSize: MTLSize(width: min(source.width, target.width - origin.x), height: min(source.height, target.height - origin.y), depth: 1),
            to: target, destinationSlice: 0, destinationLevel: 0, destinationOrigin: origin
        )
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        if let error = commands.error { throw error }
    }

    // MARK: Stills

    /// Renders one picture and returns it. `samples` above 1 averages that many pictures for true depth of field.
    public func still(_ frame: StageFrame, width: Int, height: Int, samples: Int = 1, warmUp: Int = 6) throws -> CGImage {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .private
        guard let target = device.makeTexture(descriptor: d), let buffer = device.makeBuffer(length: width * height * 4, options: .storageModeShared) else {
            throw StageError.allocationFailed("still")
        }
        // Meters, bounce boards and bounce light each need a few pictures to settle.
        var opening = frame
        opening.isCut = true
        for i in 0 ..< max(1, warmUp) {
            var f = i == 0 ? opening : frame
            f.time += Double(i) * 1e-5
            try draw(f, to: target)
            if i < 4 { waitUntilIdle() }
        }
        if samples > 1 {
            var f = frame
            f.isCut = false
            try master(Array(repeating: f, count: samples), to: target)
        }
        waitUntilIdle()
        guard let commands = queue.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder() else { throw StageError.noGPU }
        blit.copy(
            from: target, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(), sourceSize: MTLSize(width: width, height: height, depth: 1),
            to: buffer, destinationOffset: 0, destinationBytesPerRow: width * 4, destinationBytesPerImage: width * height * 4
        )
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        if let error = commands.error { throw error }
        let data = Data(bytes: buffer.contents(), count: width * height * 4)
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        guard let provider = CGDataProvider(data: data as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB),
              let image = CGImage(
                  width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space, bitmapInfo: info,
                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
              )
        else { throw StageError.allocationFailed("picture") }
        return image
    }
}
