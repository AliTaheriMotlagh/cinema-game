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

    /// Every shot comes out of the lab as a piece of film of its own, and at the end they are joined. What is finished lies on
    /// the disk: whoever goes to another app loses the piece in hand, which is made again, and not the film.
    private func render(_ film: FilmProject, game: Game, soundtrack: Audio, height: Int, samples: Int, to url: URL) async throws {
        try? FileManager.default.removeItem(at: url)
        let shelf = URL.temporaryDirectory.appending(path: "Lab-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: shelf, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: shelf) }

        let oldQuality = game.renderer.quality, oldAdapts = game.renderer.adaptsResolution
        game.renderer.adaptsResolution = false
        game.renderer.quality = .master
        defer {
            game.renderer.waitUntilIdle()
            game.renderer.quality = oldQuality
            game.renderer.adaptsResolution = oldAdapts
            game.stage.cut()
        }

        let lab = try Lab(film: film, game: game, height: height, samples: samples, codec: Self.codec)
        let pieces = Self.pieces(of: film), all = Double(max(pieces.last?.upperBound ?? 1, 1))
        for (i, piece) in pieces.enumerated() {
            try await untilDone(game) {
                try await lab.develop(piece, to: shelf.appending(path: "\(i).mov")) { n in state = .working(Double(n) / all) }
            }
        }
        let sound = shelf.appending(path: "sound.m4a")
        try await untilDone(game) { try await SoundFeed.write(soundtrack, to: sound) }
        try await untilDone(game) {
            try? FileManager.default.removeItem(at: url)
            let made = try await Self.join(pieces.enumerated().map { (shelf.appending(path: "\($0).mov"), $1.count) }, sound: sound, to: url)
            LaunchPlan.log(String(format: "exported %d pieces, %.2f s of pictures, %.2f s of sound", pieces.count, made.pictures, made.sound))
        }
    }

    /// Does a piece of work again for as long as the player was away while it went on.
    private func untilDone(_ game: Game, _ work: () async throws -> Void) async throws {
        while true {
            await game.whenPresent()
            try Task.checkCancellation()
            let absences = game.absences
            do {
                try await work()
                return
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                guard game.absences != absences else { throw error }
                LaunchPlan.log("the lab begins a piece again")
            }
        }
    }

    /// The frames of a film, shot by shot.
    private static func pieces(of film: FilmProject) -> [Range<Int>] {
        func name(_ n: Int) -> String {
            switch film.moment(at: Double(n) / 24) {
            case .title: "title"
            // Where a piece was taken out, the picture jumps, and nothing may be smeared across the jump.
            case let .scene(index, time, shot, _): film.card(at: Double(n) / 24).map { "card" + $0.words } ?? "\(index) \(shot) \(film.scenes[index].pieceStart(at: time))"
            case .black: "black"
            case .credits, .end: "credits"
            }
        }
        let frames = Int((film.length * 24).rounded(.up))
        var out: [Range<Int>] = [], start = 0, last = name(0)
        for n in 1 ..< max(frames, 1) {
            let now = name(n)
            if now != last { out.append(start ..< n); (start, last) = (n, now) }
        }
        out.append(start ..< max(frames, 1))
        return out
    }

    /// Lays the pieces end to end with the sound beside them. Nothing is pressed a second time, so nothing gets worse.
    private nonisolated static func join(_ pieces: [(url: URL, frames: Int)], sound: URL, to url: URL) async throws -> (pictures: Double, sound: Double) {
        let film = AVMutableComposition()
        guard let pictures = film.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid), let words = film.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw CocoaError(.fileWriteUnknown) }
        var place = CMTime.zero
        for piece in pieces {
            let asset = AVURLAsset(url: piece.url), length = CMTime(value: CMTimeValue(piece.frames), timescale: 24)
            guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw CocoaError(.fileReadCorruptFile) }
            try pictures.insertTimeRange(CMTimeRange(start: .zero, duration: length), of: track, at: place)
            place = CMTimeAdd(place, length)
        }
        let tape = AVURLAsset(url: sound)
        guard let track = try await tape.loadTracks(withMediaType: .audio).first else { throw CocoaError(.fileReadCorruptFile) }
        let heard = try await track.load(.timeRange)
        try words.insertTimeRange(CMTimeRange(start: heard.start, duration: CMTimeMinimum(heard.duration, place)), of: track, at: .zero)
        guard let press = AVAssetExportSession(asset: film, presetName: AVAssetExportPresetPassthrough) else { throw CocoaError(.fileWriteUnknown) }
        press.outputURL = url
        press.outputFileType = .mov
        await press.export()
        guard press.status == .completed else { throw press.error ?? CocoaError(.fileWriteUnknown) }
        return (place.seconds, heard.duration.seconds)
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

/// Draws frames of a film and writes them into a file.
private final class Lab {
    private let film: FilmProject
    private let game: Game
    private let samples: Int
    private let width: Int
    private let height: Int
    private let settings: [String: Any]
    private let target: MTLTexture
    private let cache: CVMetalTextureCache
    private let calls: [CrewCall]
    private let titles: TitleCards

    init(film: FilmProject, game: Game, height: Int, samples: Int, codec: AVVideoCodecType) throws {
        (self.film, self.game, self.height, self.samples) = (film, game, height, samples)
        let aspect = film.scenes.first?.shots.first?.take.base.aspect.rawValue ?? 2.39
        width = Int((Double(height) * 16 / 9 / 2).rounded()) * 2
        let colour = [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2]
        let rate = (height >= 1080 ? 18_000_000 : 9_000_000) * (codec == .hevc ? 1 : 3) / 2
        settings = [
            AVVideoCodecKey: codec, AVVideoWidthKey: width, AVVideoHeightKey: height, AVVideoColorPropertiesKey: colour,
            // Every frame in its own order: pieces that end in the middle of a group could not be joined without a gap.
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: rate, AVVideoAllowFrameReorderingKey: false] as [String: Any],
        ]
        // The picture is drawn at its own shape, then laid into the 16:9 file with black above and below, or beside an old, narrow one.
        let isNarrow = aspect < Double(width) / Double(height), across = isNarrow ? Int((Double(height) * aspect / 2).rounded()) * 2 : width
        let picture = isNarrow ? height : Int((Double(width) / aspect / 2).rounded()) * 2, device = game.renderer.device
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: across, height: picture, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private
        var made: CVMetalTextureCache?
        CVMetalTextureCacheCreate(nil, nil, device, nil, &made)
        guard let made, let texture = device.makeTexture(descriptor: descriptor) else { throw CocoaError(.fileWriteUnknown) }
        (cache, target) = (made, texture)
        calls = try film.scenes.map { try game.company.call($0) }
        titles = TitleCards(film: film, credits: film.credits(player: game.playerName, earned: game.progress.earned), width: width, height: height)
    }

    /// Writes some frames of the film into a file of their own, which begins at zero.
    func develop(_ frames: Range<Int>, to url: URL, tell: (Int) -> Void) async throws {
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        video.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferMetalCompatibilityKey as String: true, kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any],
        ] as [String: Any])
        writer.add(video)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)
        guard let pool = adaptor.pixelBufferPool else { throw CocoaError(.fileWriteUnknown) }
        let absences = game.absences
        for n in frames {
            try Task.checkCancellation()
            while !video.isReadyForMoreMediaData {
                guard writer.status == .writing else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
                try await Task.sleep(for: .milliseconds(4))
            }
            // The system has taken the graphics and the encoder away in the meantime.
            guard game.absences == absences else { throw CocoaError(.userCancelled) }
            var pixels: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixels)
            guard let pixels else { throw CocoaError(.fileWriteUnknown) }
            try draw(film.moment(at: Double(n) / 24), at: Double(n) / 24, isFirst: n == frames.lowerBound, into: pixels)
            let time = CMTime(value: CMTimeValue(n - frames.lowerBound), timescale: 24)
            if !adaptor.append(pixels, withPresentationTime: time) { throw writer.error ?? CocoaError(.fileWriteUnknown) }
            if n.isMultiple(of: 6) {
                tell(n)
                await Task.yield()
            }
        }
        video.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(frames.count), timescale: 24))
        await writer.finishWriting()
        if writer.status != .completed { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }

    private func draw(_ moment: FilmProject.Moment, at time: Double, isFirst: Bool, into pixels: CVPixelBuffer) throws {
        guard case let .scene(index, at, shotID, _) = moment else { titles.draw(moment, into: pixels); return }
        if let card = film.card(at: time) { titles.draw(card, into: pixels); return }
        let work = film.scenes[index], renderer = game.renderer
        guard let shot = work.shot(shotID), let play = work.performance else { return }
        let first = shot.take.camera(at: at), open = first.exposure.exposureTime
        let moments = (0 ..< samples).map { i -> StageFrame in
            let t = at + open * (Double(i) + 0.5) / Double(samples)
            var state = work.state
            state.camera = shot.take.camera(at: t)
            var frame = StageFrame(state: state, poses: calls[index].poses(work.state, play, at: t), time: t)
            frame.grade = film.shown
            frame.hidesGear = true
            frame.isCut = isFirst && i == 0
            return frame
        }
        if isFirst {
            // Let bounce light and reflections settle before the first frame of a shot.
            for i in 0 ..< 4 {
                var warm = moments[0]
                warm.isCut = i == 0
                try renderer.draw(warm, to: target)
                renderer.waitUntilIdle()
            }
        }
        try renderer.master(moments, to: target)
        try lay(into: pixels)
        if film.showsSubtitles { titles.subtitle(film.subtitle(at: time), into: pixels) }
    }

    private func lay(into pixels: CVPixelBuffer) throws {
        CVPixelBufferLockBaseAddress(pixels, [])
        if let base = CVPixelBufferGetBaseAddress(pixels) { memset(base, 0, CVPixelBufferGetBytesPerRow(pixels) * height) }
        CVPixelBufferUnlockBaseAddress(pixels, [])
        var wrapped: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, pixels, nil, .bgra8Unorm, width, height, 0, &wrapped)
        guard let wrapped, let texture = CVMetalTextureGetTexture(wrapped) else { throw CocoaError(.fileWriteUnknown) }
        try game.renderer.lay(target, into: texture, at: MTLOrigin(x: (width - target.width) / 2, y: (height - target.height) / 2, z: 0))
    }
}

/// Hands the soundtrack to a file a second at a time.
private final class SoundFeed {
    private let input: AVAssetWriterInput
    private let audio: Audio
    private var place = 0
    private(set) var isDone = false

    init(input: AVAssetWriterInput, audio: Audio) {
        self.input = input
        self.audio = audio
    }

    static func write(_ audio: Audio, to url: URL) async throws {
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .m4a)
        let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: Audio.rate, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 192_000] as [String: Any])
        input.expectsMediaDataInRealTime = false
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)
        let feed = SoundFeed(input: input, audio: audio)
        while !feed.isDone {
            try Task.checkCancellation()
            guard writer.status == .writing else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
            feed.give()
            try await Task.sleep(for: .milliseconds(4))
        }
        await writer.finishWriting()
        if writer.status != .completed { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }

    /// Gives as much as the file takes.
    private func give() {
        while !isDone, input.isReadyForMoreMediaData {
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
    fileprivate func paint(on pixels: CVPixelBuffer, _ work: (CGContext) -> Void) {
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

    func draw(_ card: TitleCard, into pixels: CVPixelBuffer) { paint(on: pixels) { draw(card, on: $0) } }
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
