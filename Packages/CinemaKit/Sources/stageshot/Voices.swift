import AVFAudio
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
        if option("melody") != nil {
            // Every sound with its length in hundredths of a second and its height in half tones over the middle of the line.
            let middle = Double(voiced[voiced.count / 2])
            print(said.sounds.map { sound, start, end in
                guard sound.isPhone else { return sound.symbol == "<sp>" ? "|" : sound.symbol }
                let part = said.pitch[min(said.pitch.count, Int(start * said.pace)) ..< min(said.pitch.count, Int(end * said.pace))].filter { $0 > 0 }.map(Double.init)
                let height = part.isEmpty || !sound.isVowel ? "" : String(format: "%+.1f", 12 * log2(part.reduce(0, +) / Double(part.count) / middle))
                return "\(sound.stress == 1 ? "ˈ" : sound.stress == 2 ? "ˌ" : "")\(sound.symbol)\(sound.isVowel ? "(\(Int(((end - start) * 100).rounded())) \(height))" : "")"
            }.joined(separator: " "))
        }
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

    /// stageshot ear: how well a take is laid over its script. One voice of the game follows another, whose times are known.
    static func ear() {
        let speaker = Speaker(folder: folder), lines = Array(AnyIterator { readLine() }), clock = ContinuousClock()
        var errors: [Double] = [], right: [Double] = [], wrong: [Double] = [], spent = Duration.zero
        for (i, line) in lines.enumerated() {
            for (voice, feeling) in [("mara", "neutral"), ("walter", "sad"), ("ruth", "excited"), ("theo", "angry"), ("sam", "nervous")] {
                guard let said = speaker.say(line, as: .named(voice), .feeling(feeling)) else { continue }
                var listening = Listening(), heard: Heard?
                spent += clock.measure { listening = Ear.listen(to: said.samples, rate: said.rate); heard = speaker.follow(listening, saying: line) }
                guard let heard else { print("nothing heard:", voice, line); continue }
                let off = zip(said.words, heard.words).map { abs($0.start - $1.start) }
                errors += off
                right.append(heard.nearness)
                if let other = speaker.follow(listening, saying: lines[(i + 1) % lines.count]) { wrong.append(other.nearness) }
                if option("all") != nil { print(String(format: "%@ %@: %.0f ms, at most %.0f, likeness %.2f", voice, feeling, off.reduce(0, +) / Double(off.count) * 1000, (off.max() ?? 0) * 1000, heard.likeness), line) }
            }
        }
        errors.sort(); right.sort(); wrong.sort()
        func at(_ x: [Double], _ share: Double) -> Double { x.isEmpty ? 0 : x[min(x.count - 1, Int(Double(x.count) * share))] }
        print(String(format: "word starts: half within %.0f ms, nine of ten within %.0f, worst %.0f", at(errors, 0.5) * 1000, at(errors, 0.9) * 1000, (errors.last ?? 0) * 1000))
        print(String(format: "nearness of the right line: half %.2f, nine of ten below %.2f, worst %.2f; of another line: half %.2f, a tenth below %.2f, best %.2f", at(right, 0.5), at(right, 0.9), right.last ?? 0, at(wrong, 0.5), at(wrong, 0.1), wrong.first ?? 0))
        print("\(right.count) takes, \(spent / max(right.count, 1)) each")
    }

    /// stageshot lean: one word after the other is leaned on. How often is it the one that is heard?
    static func lean() {
        let speaker = Speaker(folder: folder)
        var right = 0, all = 0
        while let line = readLine() {
            for voice in ["mara", "walter", "theo"] {
                guard let count = speaker.reading(of: line)?.words.count else { continue }
                for word in 0 ..< count {
                    guard let said = speaker.say(line, as: .named(voice), Delivery(strong: [word])), let heard = speaker.follow(Ear.listen(to: said.samples, rate: said.rate), saying: line) else { continue }
                    all += 1
                    if heard.strongest == word { right += 1 } else { print(voice, line[heard.words[word].range], "->", line[heard.words[heard.strongest ?? 0].range], heard.leans.map { String(format: "%.1f", $0) }.joined(separator: " ")) }
                }
            }
        }
        print("\(right) of \(all) heard")
    }

    /// stageshot manner: every feeling against the same line said plainly.
    static func manner() {
        let speaker = Speaker(folder: folder)
        while let line = readLine() {
            for voice in ["mara", "walter"] {
                guard let plain = speaker.say(line, as: .named(voice)).map({ Ear.listen(to: $0.samples, rate: $0.rate).manner }) else { continue }
                for feeling in Delivery.feelings.keys.sorted() {
                    guard let m = speaker.say(line, as: .named(voice), .feeling(feeling)).map({ Ear.listen(to: $0.samples, rate: $0.rate).manner }) else { continue }
                    print(voice, feeling.padding(toLength: 11, withPad: " ", startingAt: 0), String(format: "pitch %+.1f swing %.2f force %+.1f edge %+.1f length %.2f rests %+.2f voicing %.2f", m.pitch > 0 ? 12 * log2(m.pitch / plain.pitch) : 0, m.swing / max(plain.swing, 0.1), m.force - plain.force, m.edge - plain.edge, m.duration / plain.duration, m.rests - plain.rests, m.voicing))
                }
            }
        }
    }

    /// stageshot follow: reads "file | text" from standard input and lays each recording over its words.
    static func follow() throws {
        let speaker = Speaker(folder: folder)
        while let row = readLine() {
            let parts = row.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2 else { continue }
            let file = try AVAudioFile(forReading: URL(filePath: parts[0])), buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
            try file.read(into: buffer)
            let samples = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
            guard let heard = speaker.follow(Ear.listen(to: samples, rate: file.processingFormat.sampleRate), saying: parts[1]) else { print("nothing heard:", row); continue }
            print(String(format: "nearness %.2f, %.0f Hz, %.2f s:", heard.nearness, heard.pitch, heard.duration), heard.words.map { "\(parts[1][$0.range]) \(String(format: "%.2f", $0.start))" }.joined(separator: " "))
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
