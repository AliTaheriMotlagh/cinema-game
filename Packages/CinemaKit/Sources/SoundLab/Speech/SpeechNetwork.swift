import Accelerate
import Foundation

/// How a voice was built. The names are those of the file.
package struct SpeechConfig: Decodable, Sendable {
    package var sampleRate: Int, hop: Int
    var f0Min: Double, f0Max: Double, pitchReferenceHz: Double
    var speakers: [String]
    var vocabSize: Int, channels: Int, heads: Int, encoderLayers: Int, prosodyLayers: Int, acousticLayers: Int
    var synthFft: Int, synthHop: Int, noiseFft: Int, noiseHop: Int
    var cepCausal: Int, cepAnti: Int, noiseCep: Int
    var harmonicLimit: Double
    var maxTokens: Int, maxFrames: Int
    var energyScale: Double

    /// Frames a second.
    var pace: Double { Double(sampleRate) / Double(hop) }
}

/// Looks at everything that was said and at everything that is still to come, and changes each moment a little.
struct Stack: Sendable {
    private struct Block: Sendable {
        var calm: RowNorm, ask: Linear, answer: Linear
        var steady: RowNorm, along: [[Float]], alongBias: [Float], widen: Linear, narrow: Linear
    }

    private let blocks: [Block]
    private let norm: RowNorm
    private let heads: Int

    init(_ weights: Weights, _ name: String, layers: Int, heads: Int) throws {
        self.heads = heads
        norm = try RowNorm(weights, name + ".norm")
        blocks = try (0 ..< layers).map { i in
            let at = "\(name).blocks.\(i)"
            // One filter for each column, seven moments long: a row of columns for each of the seven.
            let filter = try weights.grid(at + ".depthwise.weight").turned
            return try Block(
                calm: RowNorm(weights, at + ".norm1"), ask: Linear(weights, at + ".attention.qkv"), answer: Linear(weights, at + ".attention.out"),
                steady: RowNorm(weights, at + ".norm2"), along: (0 ..< filter.rows).map { Array(filter.row($0)) }, alongBias: weights.row(at + ".depthwise.bias"),
                widen: Linear(weights, at + ".expand"), narrow: Linear(weights, at + ".project")
            )
        }
    }

    func callAsFunction(_ input: Grid) -> Grid {
        var x = input
        let n = x.rows, wide = x.columns / heads, half = wide / 2
        // Where a moment stands is told by turning pairs of numbers, slowly for some and fast for others.
        var cosine = [Float](repeating: 0, count: n * half), sine = cosine
        for t in 0 ..< n { for k in 0 ..< half { let angle = Double(t) / pow(10000, Double(2 * k) / Double(wide)); cosine[t * half + k] = Float(cos(angle)); sine[t * half + k] = Float(sin(angle)) } }
        for block in blocks {
            x.add(block.answer(attend(block.ask(block.calm(x)), wide: wide, cosine, sine)))
            x.add(change(block.steady(x), block))
        }
        return norm(x)
    }

    private func attend(_ asked: Grid, wide: Int, _ cosine: [Float], _ sine: [Float]) -> Grid {
        let n = asked.rows, c = wide * heads, half = wide / 2
        var out = Grid(rows: n, columns: c), query = Grid(rows: n, columns: wide), key = Grid(rows: wide, columns: n), value = query
        var soften = 1 / Float(wide).squareRoot()
        for head in 0 ..< heads {
            asked.values.withUnsafeBufferPointer { a in
                query.values.withUnsafeMutableBufferPointer { q in key.values.withUnsafeMutableBufferPointer { k in value.values.withUnsafeMutableBufferPointer { v in
                    for t in 0 ..< n {
                        let at = t * 3 * c + head * wide
                        for i in 0 ..< half {
                            let turn = cosine[t * half + i], lean = sine[t * half + i]
                            let (q0, q1, k0, k1) = (a[at + 2 * i], a[at + 2 * i + 1], a[at + c + 2 * i], a[at + c + 2 * i + 1])
                            q[t * wide + 2 * i] = q0 * turn - q1 * lean
                            q[t * wide + 2 * i + 1] = q0 * lean + q1 * turn
                            k[2 * i * n + t] = k0 * turn - k1 * lean
                            k[(2 * i + 1) * n + t] = k0 * lean + k1 * turn
                        }
                        for i in 0 ..< wide { v[t * wide + i] = a[at + 2 * c + i] }
                    }
                } } }
            }
            var share = query.times(key)
            vDSP_vsmul(share.values, 1, &soften, &share.values, 1, vDSP_Length(n * n))
            Curve.shares(&share.values, columns: n)
            let heard = share.times(value)
            for t in 0 ..< n { out.values.replaceSubrange(t * c + head * wide ..< t * c + (head + 1) * wide, with: heard.row(t)) }
        }
        return out
    }

    private func change(_ x: Grid, _ block: Block) -> Grid {
        let n = x.rows, c = x.columns, reach = block.along.count / 2
        var out = Grid(rows: n, columns: c)
        x.values.withUnsafeBufferPointer { from in
            out.values.withUnsafeMutableBufferPointer { to in
                for t in 0 ..< n {
                    let row = to.baseAddress! + t * c
                    vDSP_vadd(row, 1, block.alongBias, 1, row, 1, vDSP_Length(c))
                    for (k, filter) in block.along.enumerated() where (0 ..< n).contains(t + k - reach) {
                        vDSP_vma(from.baseAddress! + (t + k - reach) * c, 1, filter, 1, row, 1, row, 1, vDSP_Length(c))
                    }
                }
            }
        }
        var wide = block.widen(out)
        Curve.gelu(&wide.values)
        return block.narrow(wide)
    }
}

/// From sounds to everything the throat has to know: how long each sound takes, how high the voice is, how loud, and the
/// shape of the mouth in every hundredth of a second.
///
/// The network is tiny-voca's, by Muhammed Nazeem, and the Persian voices are tiny-ava's, by Mehdi Allahyari. It runs on
/// Accelerate alone, so it sounds the same on every device.
package struct SpeechNetwork: Sendable {
    package let config: SpeechConfig
    let table: [String: Int]
    private let phones: Range<Int>
    private let vowels: Range<Int>
    private let tokens: Grid, stress: Grid, voices: Grid, frameVoices: Grid
    private let encoder: Stack, prosody: Stack, acoustic: Stack
    private let first: Along, second: Along, firstNorm: RowNorm, secondNorm: RowNorm, length: Linear
    private let position: Linear, prosodyHead: Linear, prosodyBack: Linear
    private let harmonic: Linear, noise: Linear

    package init(_ file: URL) throws {
        let weights = try Weights(file), config = try weights.config(SpeechConfig.self)
        self.config = config
        let symbols = Sound.table(config.vocabSize)
        table = Dictionary(uniqueKeysWithValues: symbols.enumerated().map { ($1, $0) })
        phones = Sound.marks.count ..< symbols.count
        vowels = symbols.firstIndex(of: "ə")! ..< symbols.count
        (tokens, stress, voices, frameVoices) = try (weights.grid("tokens.weight"), weights.grid("stress.weight"), weights.grid("voices.weight"), weights.grid("frame_voices.weight"))
        encoder = try Stack(weights, "encoder", layers: config.encoderLayers, heads: config.heads)
        prosody = try Stack(weights, "prosody_stack", layers: config.prosodyLayers, heads: config.heads)
        acoustic = try Stack(weights, "acoustic_stack", layers: config.acousticLayers, heads: config.heads)
        (first, second) = try (Along(weights, "duration.conv1"), Along(weights, "duration.conv2"))
        (firstNorm, secondNorm) = try (RowNorm(weights, "duration.norm1"), RowNorm(weights, "duration.norm2"))
        length = try Linear(weights, "duration.out")
        position = try Linear(weights, "frame_position")
        (prosodyHead, prosodyBack) = try (Linear(weights, "prosody_head"), Linear(weights, "prosody_projection"))
        (harmonic, noise) = try (Linear(weights, "vocoder.harmonic"), Linear(weights, "vocoder.noise"))
    }

    /// What the network gives to the throat.
    package struct Score: Sendable {
        /// Frames for each sound. A pause that nobody makes has none.
        package var lengths: [Int]
        /// Hz in every frame, also where nothing is voiced.
        package var pitch: [Float]
        /// Whether the vocal cords swing, and how strong the voice is, in the network's own measure.
        package var isVoiced: [Bool]
        package var strength: [Float]
        var harmonic: Grid
        var noise: Grid
    }

    /// - Parameter acting: what an actor does on top of what the network would do by itself.
    package func score(_ sounds: [Sound], voice: [Int: Float], acting: Acting) -> Score {
        let ids = sounds.map { table[$0.symbol] ?? table["<unk>"]! }, n = ids.count, c = config.channels
        var x = Grid(rows: n, columns: c)
        for (i, id) in ids.enumerated() { x.values.replaceSubrange(i * c ..< (i + 1) * c, with: zip(tokens.row(id), stress.row(sounds[i].stress)).map(+)) }
        x.addToEveryRow(Self.mix(voices, voice))
        let hidden = encoder(x), lengths = lengths(hidden, ids, sounds, acting)

        // Every sound for as long as it takes, knowing how much of it is over.
        let frames = lengths.reduce(0, +)
        var owner: [Int] = [], place = Grid(rows: frames, columns: 3)
        for (i, length) in lengths.enumerated() {
            for k in 0 ..< length {
                let gone = (Float(k) + 0.5) / Float(length), row = owner.count
                (place[row, 0], place[row, 1], place[row, 2]) = (gone, 1 - gone, log1p(Float(length)) / 4)
                owner.append(i)
            }
        }
        var stretched = position(place)
        stretched.addToEveryRow(Self.mix(frameVoices, voice))
        stretched.values.withUnsafeMutableBufferPointer { v in
            hidden.values.withUnsafeBufferPointer { h in for (row, i) in owner.enumerated() { let at = v.baseAddress! + row * c; vDSP_vadd(at, 1, h.baseAddress! + i * c, 1, at, 1, vDSP_Length(c)) } }
        }
        let melody = prosody(stretched)
        var plan = prosodyHead(melody)
        // A vowel is voiced by definition, whatever the network heard in its recordings.
        for row in 0 ..< frames where vowels.contains(ids[owner[row]]) { plan[row, 1] = max(plan[row, 1], 2) }
        let sung = acting.bend(&plan, owner: owner, config: config)
        var condition = Grid(rows: frames, columns: 3)
        for row in 0 ..< frames {
            condition[row, 0] = min(max(plan[row, 0], -2), 1.5)
            condition[row, 1] = plan[row, 1] > 0 ? 1 : 0
            condition[row, 2] = min(max(plan[row, 2], -4.5), 3)
        }
        var ready = prosodyBack(condition)
        ready.add(melody)
        let shape = acoustic(ready), low = Float(config.f0Min), high = Float(config.f0Max)
        return Score(
            lengths: lengths, pitch: sung.map { min(max(Float(config.pitchReferenceHz) * exp($0), low), high) },
            isVoiced: (0 ..< frames).map { condition[$0, 1] > 0 }, strength: (0 ..< frames).map { condition[$0, 2] }, harmonic: harmonic(shape), noise: noise(shape)
        )
    }

    private func lengths(_ hidden: Grid, _ ids: [Int], _ sounds: [Sound], _ acting: Acting) -> [Int] {
        var x = first(hidden)
        Curve.gelu(&x.values)
        x = second(firstNorm(x))
        Curve.gelu(&x.values)
        let out = length(secondNorm(x)), top = log1p(Float(400))
        var left = config.maxFrames
        return ids.indices.map { i in
            if let hold = acting.holds[i] { let frames = min(left, Int((hold * config.pace).rounded())); left -= frames; return frames }
            let natural = expm1(min(max(out[i, 0], 0), top))
            // Sounds are always heard. A pause is only there when the network says so.
            guard phones.contains(ids[i]) || ids[i] == 4 || out[i, 1] > 0 else { return 0 }
            let frames = min(left, max(1, Int((natural * acting.length(i)).rounded(.toNearestOrEven))))
            left -= frames
            return frames
        }
    }

    /// Between two people's voices there are more voices.
    private static func mix(_ grid: Grid, _ voice: [Int: Float]) -> [Float] {
        var out = [Float](repeating: 0, count: grid.columns)
        for (i, share) in voice where i < grid.rows { for (k, value) in grid.row(i).enumerated() { out[k] += value * share } }
        return out
    }
}
