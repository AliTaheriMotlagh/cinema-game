import AVFoundation
import SoundLab
import StageEngine

extension SoundKit {
    /// The recordings that ship with the game. Every part of the app asks this one, so nothing is read twice.
    nonisolated static let shared: SoundKit = {
        let folder = StageContent.locate().appending(path: "sounds")
        guard let listing = try? Data(contentsOf: folder.appending(path: "orchestra.json")) else { return SoundKit() }
        return SoundKit(listing: listing) { read(folder.appending(path: $0)) }
    }()

    private nonisolated static func read(_ url: URL) -> Recording? {
        guard let file = try? AVAudioFile(forReading: url), let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil, let channels = buffer.floatChannelData else { return nil }
        let count = Int(buffer.frameLength), left = Array(UnsafeBufferPointer(start: channels[0], count: count))
        let right = file.processingFormat.channelCount > 1 ? Array(UnsafeBufferPointer(start: channels[1], count: count)) : left
        return Recording(left: left, right: right, rate: file.processingFormat.sampleRate)
    }
}
