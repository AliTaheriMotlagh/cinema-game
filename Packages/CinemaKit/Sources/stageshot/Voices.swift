import Foundation
import SoundLab

/// stageshot read             prints how every line on standard input is said, sound by sound.
/// stageshot say FILE.wav TEXT [--voice NAME=SHARE,…] [--length 1.0] [--pitch 0] [--seed 0] [--<manner> VALUE]
enum Voices {
    static let folder = URL(filePath: #filePath).resolvingSymlinksInPath().deletingLastPathComponent().appending(path: "../../../../Content/voices").standardizedFileURL

    static func read() {
        let speaker = Speaker(folder: folder)
        while let line = readLine() {
            print(speaker.reading(of: line)?.spelled ?? "-")
        }
    }

    static func number(_ name: String, _ usual: Double) -> Double { option(name).flatMap(Double.init) ?? usual }

    static func say(_ text: String, to path: String) throws {
        let names = (option("voice") ?? "").split(separator: ",").reduce(into: [String: Float]()) { out, part in let pair = part.split(separator: "="); out[String(pair[0])] = pair.count > 1 ? Float(pair[1]) ?? 1 : 1 }
        let build = Build(length: number("length", 1), pitch: number("throat", 0), edge: number("edge", 0), breath: number("breath", 0), grain: number("grain", 0))
        let timbre = Timbre(english: names.isEmpty ? ["F2": 1] : names, build, persian: names.isEmpty ? ["mana": 1] : names, build)
        let way = Delivery(
            pace: number("pace", 1), pitch: number("pitch", 0), range: number("range", 1), force: number("force", 0), tremble: number("tremble", 0), isWhispered: option("whisper") != nil, drawl: number("drawl", 1), rests: number("rests", 1),
            strong: Set((option("strong") ?? "").split(separator: ",").compactMap { Int($0) }), seed: UInt64(number("seed", 0))
        )
        let speaker = Speaker(folder: folder), clock = ContinuousClock()
        _ = speaker.reading(of: text)
        var said: Utterance?
        let time = clock.measure { said = speaker.say(text, as: timbre, way) }
        guard let said else { print("Nothing to say"); return }
        try wave(said.samples, rate: said.rate).write(to: URL(filePath: path))
        let voiced = said.pitch.filter { $0 > 0 }.sorted(), loud = (said.samples.reduce(0) { $0 + $1 * $1 } / Float(said.samples.count)).squareRoot()
        print(String(format: "%.2f s in %.0f ms, pitch %.0f Hz (%.0f to %.0f), level %.1f dB, peak %.2f", said.duration, Double(time.components.attoseconds) / 1e15 + Double(time.components.seconds) * 1000, voiced[voiced.count / 2], voiced[voiced.count / 10], voiced[voiced.count * 9 / 10], 20 * log10(loud), said.samples.map(abs).max() ?? 0))
        if option("words") != nil { for word in said.words { print(String(format: "%.2f–%.2f %@", word.start, word.end, String(text[word.range]))) } }
    }

    /// stageshot voices LIST.json FOLDER: says many lines at once, to try out voices and manners.
    static func many(_ list: String, to folder: String) throws {
        struct Job: Decodable { var file: String, text: String, timbre: Timbre, way: Delivery }
        let speaker = Speaker(folder: Self.folder)
        for job in try JSONDecoder().decode([Job].self, from: Data(contentsOf: URL(filePath: list))) {
            guard let said = speaker.say(job.text, as: job.timbre, job.way) else { continue }
            try wave(said.samples, rate: said.rate).write(to: URL(filePath: folder).appending(path: job.file))
            let voiced = said.pitch.filter { $0 > 0 }.sorted(), loud = (said.samples.reduce(0) { $0 + $1 * $1 } / Float(said.samples.count)).squareRoot()
            if voiced.isEmpty { print(job.file, "nothing voiced"); continue }
            print(job.file, String(format: "%.2f %.0f %.0f %.0f %.1f", said.duration, voiced[voiced.count / 2], voiced[voiced.count / 10], voiced[voiced.count * 9 / 10], 20 * log10(loud)))
        }
    }

    /// stageshot act FOLDER: reads "file | voice | feeling | line | text" from standard input and records each the way the game does.
    static func act(to folder: String) async throws {
        let booth = VoiceBooth(folder: Self.folder)
        while let row = readLine() {
            let parts = row.split(separator: "|", maxSplits: 4).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 5, Timbre.all[parts[1]] != nil, Delivery.feelings[parts[2]] != nil, let line = Line(rawValue: parts[3]) else { print("not understood:", row); continue }
            guard let take = await booth.record(VoiceRequest(parts[4], as: .named(parts[1]), .feeling(parts[2]))) else { print("nothing to say:", row); continue }
            let heard = parts[3] == "room" ? take.audio : line.carries(take.audio)
            try wave(heard.left, rate: Audio.rate).write(to: URL(filePath: folder).appending(path: parts[0]))
            print(parts[0], String(format: "%.2f s, %.1f LUFS", heard.duration, Loudness.integrated(heard)))
        }
    }

    static func wave(_ samples: [Float], rate: Double) -> Data {
        var out = Data("RIFF".utf8)
        func add(_ value: some FixedWidthInteger) { withUnsafeBytes(of: value.littleEndian) { out.append(contentsOf: $0) } }
        add(UInt32(36 + samples.count * 2))
        out.append(Data("WAVEfmt ".utf8))
        add(UInt32(16)); add(UInt16(1)); add(UInt16(1)); add(UInt32(rate)); add(UInt32(rate) * 2); add(UInt16(2)); add(UInt16(16))
        out.append(Data("data".utf8))
        add(UInt32(samples.count * 2))
        for sample in samples { add(Int16(max(-1, min(1, sample)) * 32767)) }
        return out
    }
}
