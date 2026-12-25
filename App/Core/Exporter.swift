import AVFoundation
import CoreText
import CoreVideo
import FilmScience
import Observation
import Metal
#if !os(tvOS)
import Photos
#endif
import SoundLab
import StageEngine
import StageModel
import StudioCore
import VideoToolbox
import Wording

/// Renders a film to a movie file: 24 frames a second, each frame averaged over the time the shutter was open.
@Observable
final class Exporter {
    enum State: Equatable {
        case idle
        case working(Double)
        case done(URL)
        case failed(String)
    }

    private(set) var state = State.idle
    @ObservationIgnored private var task: Task<Void, Never>?

    func cancel() {
        task?.cancel()
        state = .idle
    }

    /// Smaller files where the machine has the encoder for it. Everything can write H.264.
    private static let codec: AVVideoCodecType = {
        #if targetEnvironment(simulator)
        return .h264
        #else
        var session: VTCompressionSession?
        let status = VTCompressionSessionCreate(allocator: nil, width: 1920, height: 1080, codecType: kCMVideoCodecType_HEVC, encoderSpecification: nil, imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil, refcon: nil, compressionSessionOut: &session)
        if let session { VTCompressionSessionInvalidate(session) }
        return status == noErr ? .hevc : .h264
        #endif
    }()

    func start(_ film: FilmProject, game: Game, soundtrack: Audio, height: Int, samples: Int) {
        guard task == nil else { return }
        state = .working(0)
        let url = URL.temporaryDirectory.appending(path: "\(film.title.said.replacing("/", with: "-")).mov")
        task = Task {
            do {
                try await render(film, game: game, soundtrack: soundtrack, height: height, samples: samples, to: url)
                state = Task.isCancelled ? .idle : .done(url)
            } catch is CancellationError {
                state = .idle
            } catch {
                state = .failed(error.localizedDescription)
            }
            task = nil
        }
    }

    private func render(_ film: FilmProject, game: Game, soundtrack: Audio, height: Int, samples: Int, to url: URL) async throws {
        try? FileManager.default.removeItem(at: url)
        let aspect = film.scenes.first?.shots.first?.take.base.aspect.rawValue ?? 2.39
        let width = Int((Double(height) * 16 / 9 / 2).rounded()) * 2, picture = Int((Double(width) / aspect / 2).rounded()) * 2
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let colour = [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2]
        let picture709: [String: Any] = [
            AVVideoCodecKey: Self.codec, AVVideoWidthKey: width, AVVideoHeightKey: height, AVVideoColorPropertiesKey: colour,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: (height >= 1080 ? 18_000_000 : 9_000_000) * (Self.codec == .hevc ? 1 : 3) / 2],
        ]
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: picture709)
        video.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferMetalCompatibilityKey as String: true, kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any],
        ] as [String: Any])
        let sound = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: Audio.rate, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 192_000] as [String: Any])
        sound.expectsMediaDataInRealTime = false
        writer.add(video)
        writer.add(sound)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)

        var cache: CVMetalTextureCache?
        CVMetalTextureCacheCreate(nil, nil, game.renderer.device, nil, &cache)
        guard let cache, let pool = adaptor.pixelBufferPool else { throw CocoaError(.fileWriteUnknown) }
        // The picture is drawn at its own shape, then laid into the 16:9 file with black above and below.
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: picture, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private
        guard let target = game.renderer.device.makeTexture(descriptor: descriptor) else { throw CocoaError(.fileWriteUnknown) }

        let oldQuality = game.renderer.quality, oldAdapts = game.renderer.adaptsResolution
        game.renderer.adaptsResolution = false
        game.renderer.quality = .master
        defer {
            game.renderer.waitUntilIdle()
            game.renderer.quality = oldQuality
            game.renderer.adaptsResolution = oldAdapts
            game.stage.cut()
        }

        let calls = try film.scenes.map { try game.company.call($0) }
        let titles = TitleCards(film: film, credits: film.credits(player: game.playerName, earned: game.progress.earned), width: width, height: height)
        let frames = Int((film.length * 24).rounded(.up))
        let feed = SoundFeed(input: sound, audio: soundtrack)
        var isCut = true, lastShot = ""

        for n in 0 ..< frames {
            try Task.checkCancellation()
            // Sound and picture are fed side by side; the writer wants them interleaved, and holds one back for the other.
            feed.give(upTo: Double(n) / 24 + 1)
            while !video.isReadyForMoreMediaData {
                guard writer.status == .writing else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
                feed.give()
                try await Task.sleep(for: .milliseconds(4))
                try Task.checkCancellation()
            }
            var pixels: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixels)
            guard let pixels else { throw CocoaError(.fileWriteUnknown) }
            let time = Double(n) / 24
            switch film.moment(at: time) {
            case let .scene(index, at, shotID, _):
                let work = film.scenes[index]
                guard let shot = work.shot(shotID), let play = work.performance else { break }
                isCut = shotID != lastShot
                lastShot = shotID
                let first = shot.take.camera(at: at), open = first.exposure.exposureTime
                let moments = (0 ..< samples).map { i -> StageFrame in
                    let t = at + open * (Double(i) + 0.5) / Double(samples)
                    var state = work.state
                    state.camera = shot.take.camera(at: t)
                    var frame = StageFrame(state: state, poses: calls[index].poses(work.state, play, at: t), time: t)
                    frame.grade = film.grade
                    frame.hidesGear = true
                    frame.isCut = isCut && i == 0
                    return frame
                }
                if isCut {
                    // Let bounce light and reflections settle before the first frame of a shot.
                    for i in 0 ..< 4 {
                        var warm = moments[0]
                        warm.isCut = i == 0
                        try game.renderer.draw(warm, to: target)
                        game.renderer.waitUntilIdle()
                    }
                }
                try game.renderer.master(moments, to: target)
                try Self.copy(target, into: pixels, cache: cache, device: game.renderer)
                if film.showsSubtitles { titles.subtitle(film.subtitle(at: time), into: pixels) }
            case let moment:
                lastShot = ""
                titles.draw(moment, into: pixels)
            }
            if !adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: 24)) { throw writer.error ?? CocoaError(.fileWriteUnknown) }
            if n.isMultiple(of: 6) {
                state = .working(Double(n) / Double(frames))
                await Task.yield()
            }
        }
        video.markAsFinished()
        while !feed.isDone {
            try Task.checkCancellation()
            guard writer.status == .writing else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
            feed.give()
            try await Task.sleep(for: .milliseconds(4))
        }
        await writer.finishWriting()
        if writer.status != .completed { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }

    private static func copy(_ source: MTLTexture, into pixels: CVPixelBuffer, cache: CVMetalTextureCache, device renderer: StageRenderer) throws {
        let width = CVPixelBufferGetWidth(pixels), height = CVPixelBufferGetHeight(pixels)
        CVPixelBufferLockBaseAddress(pixels, [])
        if let base = CVPixelBufferGetBaseAddress(pixels) { memset(base, 0, CVPixelBufferGetBytesPerRow(pixels) * height) }
        CVPixelBufferUnlockBaseAddress(pixels, [])
        var wrapped: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, pixels, nil, .bgra8Unorm, width, height, 0, &wrapped)
        guard let wrapped, let texture = CVMetalTextureGetTexture(wrapped) else { throw CocoaError(.fileWriteUnknown) }
        try renderer.lay(source, into: texture, at: MTLOrigin(x: 0, y: (height - source.height) / 2, z: 0))
    }

    /// A television has no photo library to save to.
    static let canSaveToPhotos: Bool = {
        #if os(tvOS)
        false
        #else
        true
        #endif
    }()

    static func saveToPhotos(_ url: URL) async -> Bool {
        #if os(tvOS)
        return false
        #else
        guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else { return false }
        return await withCheckedContinuation { done in
            PHPhotoLibrary.shared().performChanges {
                @Sendable in PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            } completionHandler: {
                @Sendable ok, _ in done.resume(returning: ok)
            }
        }
        #endif
    }
}

/// Hands the soundtrack to the file a second at a time, and says at once when there is no more. The picture would
/// otherwise wait for sound that never comes.
private final class SoundFeed {
    private let input: AVAssetWriterInput
    private let audio: Audio
    private var place = 0
    private(set) var isDone = false

    init(input: AVAssetWriterInput, audio: Audio) {
        self.input = input
        self.audio = audio
    }

    /// Gives as much as the file takes, up to a moment of the film.
    func give(upTo end: Double = .infinity) {
        while !isDone, Double(place) / Audio.rate < end, input.isReadyForMoreMediaData {
            let count = min(48000, audio.count - place)
            if count > 0, let buffer = Self.sampleBuffer(audio, from: place, count: count) { input.append(buffer) }
            place += count
            if place >= audio.count {
                input.markAsFinished()
                isDone = true
            }
        }
    }

    private static func sampleBuffer(_ audio: Audio, from: Int, count: Int) -> CMSampleBuffer? {
        var description = AudioStreamBasicDescription(
            mSampleRate: Audio.rate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked, mBytesPerPacket: 8, mFramesPerPacket: 1, mBytesPerFrame: 8,
            mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0
        )
        var format: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(allocator: nil, asbd: &description, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &format)
        var samples = [Float](repeating: 0, count: count * 2)
        for i in 0 ..< count {
            samples[i * 2] = audio.left[from + i]
            samples[i * 2 + 1] = audio.right[from + i]
        }
        var block: CMBlockBuffer?
        let bytes = samples.count * 4
        CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: bytes, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: bytes, flags: 0, blockBufferOut: &block)
        guard let format, let block else { return nil }
        CMBlockBufferReplaceDataBytes(with: samples, blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes)
        var out: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: count, presentationTimeStamp: CMTime(value: CMTimeValue(from), timescale: CMTimeScale(Audio.rate)), packetDescriptions: nil, sampleBufferOut: &out
        )
        return out
    }
}

/// Draws the title card, the subtitles and the rolling credits into video frames, the same design as on screen.
struct TitleCards {
    var film: FilmProject
    var credits: [(role: Role, name: String)]
    var width: Int
    var height: Int

    private var unit: CGFloat { CGFloat(height) / 1080 }

    /// Opens a video frame for drawing on.
    private func paint(on pixels: CVPixelBuffer, _ work: (CGContext) -> Void) {
        CVPixelBufferLockBaseAddress(pixels, [])
        defer { CVPixelBufferUnlockBaseAddress(pixels, []) }
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        if let context = CGContext(
            data: CVPixelBufferGetBaseAddress(pixels), width: width, height: height, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pixels), space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info
        ) { work(context) }
    }

    /// Places a line by its middle, measured from the top of the frame.
    private func write(_ s: String, _ face: Typeface, _ size: CGFloat, x: CGFloat, y: CGFloat, align: CTTextAlignment, alpha: CGFloat = 1, tracking: CGFloat = 0, on context: CGContext) {
        let attributes: [CFString: Any] = [
            kCTFontAttributeName: face.fixed(size * unit), kCTKernAttributeName: Typeface.tracking(tracking * unit),
            kCTForegroundColorAttributeName: CGColor(red: 1, green: 1, blue: 1, alpha: max(0, alpha)),
        ]
        guard let string = CFAttributedStringCreate(nil, s as CFString, attributes as CFDictionary) else { return }
        let line = CTLineCreateWithAttributedString(string)
        var ascent: CGFloat = 0, descent: CGFloat = 0
        let wide = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
        let left = align == .center ? x - wide / 2 : align == .right ? x - wide : x
        context.textPosition = CGPoint(x: left, y: CGFloat(height) - y - (ascent - descent) / 2)
        CTLineDraw(line, context)
    }

    /// The words under a picture that is already there.
    func subtitle(_ rows: [String], into pixels: CVPixelBuffer) {
        guard !rows.isEmpty else { return }
        paint(on: pixels) { context in
            context.setShadow(offset: .zero, blur: 8 * unit, color: CGColor(red: 0, green: 0, blue: 0, alpha: 1))
            for (i, row) in rows.enumerated() {
                let y = CGFloat(height) / 2 + (340 - CGFloat(rows.count - 1 - i) * 58) * unit
                // Twice, so that the shadow holds against a white wall.
                for _ in 0 ..< 2 { write(row, .label, 44, x: CGFloat(width) / 2, y: y, align: .center, on: context) }
            }
        }
    }

    func draw(_ moment: FilmProject.Moment, into pixels: CVPixelBuffer) { paint(on: pixels) { draw(moment, on: $0) } }

    private func draw(_ moment: FilmProject.Moment, on context: CGContext) {
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let unit = unit, w = CGFloat(width), h = CGFloat(height)
        func text(_ s: String, _ face: Typeface, _ size: CGFloat, x: CGFloat, y: CGFloat, align: CTTextAlignment, alpha: CGFloat = 1, tracking: CGFloat = 0) {
            write(s, face, size, x: x, y: y, align: align, alpha: alpha, tracking: tracking, on: context)
        }
        switch moment {
        case let .title(t):
            text(film.title.said, .title, 88, x: w / 2, y: h / 2, align: .center, alpha: min(1, t / 0.8) * min(1, max(0, (FilmProject.titleLength - 0.4 - t) / 0.6)), tracking: 2)
        case let .credits(t):
            let y = CreditsLayout.scroll(at: t, length: film.creditsLength, rows: credits.count)
            // The job comes first, on whichever side the language begins.
            let side: CGFloat = Wording.language.isRightToLeft ? 1 : -1
            text(film.title.said, .title, 60, x: w / 2, y: h * y, align: .center)
            for (i, credit) in credits.enumerated() {
                let row = h * (y + CreditsLayout.head + Double(i) * CreditsLayout.row)
                guard row > -80, row < h + 80 else { continue }
                text(credit.role.credit.said, .title, 30, x: w / 2 + 24 * unit * side, y: row, align: side < 0 ? .right : .left, alpha: 0.68)
                text(credit.name.said, .title, 30, x: w / 2 - 24 * unit * side, y: row, align: side < 0 ? .left : .right)
            }
        default: break
        }
    }
}

/// One set of numbers for the rolling credits, on screen and in the file.
enum CreditsLayout {
    static let head = 0.16
    static let row = 0.062
    /// Height of the film title, as a share of the screen, at a time in the credits.
    static func scroll(at t: Double, length: Double, rows: Int) -> Double {
        let travel = 1.05 + head + Double(rows) * row + 0.05
        return 1.05 - travel * min(1, t / max(length - 1, 1))
    }
}
