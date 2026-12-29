import Foundation

/// A part of a scene between two cuts, as it lies on the timeline.
public struct CutClip: Hashable, Identifiable, Sendable {
    public var id: Int
    /// The shot on the screen.
    public var shot: String
    /// The part of the performance that is seen and heard, in seconds of the performance.
    public var stage: ClosedRange<Double>
    /// Where it begins, in seconds since the scene began in the film.
    public var start: Double

    public var length: Double { stage.upperBound - stage.lowerBound }
    public var end: Double { start + length }
}

/// Where a piece of the performance was taken out: what stands on both sides of the hole now meets here.
public struct Seam: Hashable, Identifiable, Sendable {
    public var id: Int
    public var out: ClosedRange<Double>
    public var time: Double
}

/// How the picture and the sound come together at a cut. Editors have names for it.
public enum Join: Hashable, Sendable {
    /// Picture and sound change together.
    case straight
    /// Somebody is heard before they are seen.
    case soundFirst(speaker: String)
    /// Somebody is still heard, and the picture is already on somebody else.
    case pictureFirst(speaker: String)
    /// Nobody speaks.
    case pause
    /// The same shot goes on after a piece was taken out, and everybody in it jumps.
    case jump
    /// The same shot goes on and nothing was taken out. Nobody sees it.
    case unseen
}

/// The scene as it was cut. There are two clocks. The performance has one, and every shot, line and step is written down in it.
/// The film has the other: pieces that were taken out are missing from it.
public extension SceneWork {
    /// No clip is shorter than this. A quarter of a second is six pictures.
    static let shortest = 0.25
    private static let hair = 1e-4

    /// What is left of the performance, in order.
    var pieces: [ClosedRange<Double>] {
        let range = range
        guard let outs, !outs.isEmpty else { return [range] }
        var left: [ClosedRange<Double>] = [], from = range.lowerBound
        for out in outs where out.upperBound > range.lowerBound && out.lowerBound < range.upperBound {
            if out.lowerBound - from > Self.hair { left.append(from ... out.lowerBound) }
            from = max(from, out.upperBound)
        }
        if range.upperBound - from > Self.hair { left.append(from ... range.upperBound) }
        return left.isEmpty ? [range] : left
    }

    /// Seconds of the scene in the film.
    var length: Double { outs == nil ? range.upperBound - range.lowerBound : pieces.reduce(0) { $0 + $1.upperBound - $1.lowerBound } }

    /// The moment of the performance that is on the screen some seconds after the scene began.
    func stageTime(at time: Double) -> Double {
        let pieces = pieces
        var left = max(time, 0)
        for (i, piece) in pieces.enumerated() {
            let long = piece.upperBound - piece.lowerBound
            if left < long || i == pieces.count - 1 { return piece.lowerBound + min(left, long) }
            left -= long
        }
        return range.lowerBound
    }

    /// Seconds after the beginning of the scene at which a moment of the performance is on the screen. What was taken out lies
    /// where the hole was closed.
    func filmTime(of stage: Double) -> Double {
        var before = 0.0
        for piece in pieces {
            if stage < piece.lowerBound { return before }
            if stage <= piece.upperBound { return before + stage - piece.lowerBound }
            before += piece.upperBound - piece.lowerBound
        }
        return before
    }

    /// Where the picture last jumped to another place of the performance.
    func pieceStart(at stage: Double) -> Double { pieces.last { $0.lowerBound <= stage + Self.hair }?.lowerBound ?? range.lowerBound }

    /// The scene, clip by clip.
    var clips: [CutClip] {
        var out: [CutClip] = [], start = 0.0
        for piece in pieces {
            var from = piece.lowerBound
            let inside = cuts.map(\.time).filter { $0 > piece.lowerBound + Self.hair && $0 < piece.upperBound - Self.hair }
            for to in inside + [piece.upperBound] {
                guard let shot = cut(at: from + Self.hair)?.shot else { continue }
                out.append(CutClip(id: out.count, shot: shot, stage: from ... to, start: start))
                start += to - from
                from = to
            }
        }
        return out
    }

    func clip(at time: Double) -> CutClip? { clips.last { $0.start <= time + Self.hair } ?? clips.first }

    var seams: [Seam] {
        (outs ?? []).filter { $0.lowerBound > range.lowerBound + Self.hair && $0.upperBound < range.upperBound - Self.hair }.enumerated().map { Seam(id: $0, out: $1, time: filmTime(of: $1.lowerBound)) }
    }

    func isOut(_ stage: Double) -> Bool { outs?.contains { $0.lowerBound < stage && stage < $0.upperBound } ?? false }

    /// The scene as an audience sees it: what was split and goes on unchanged is one picture.
    var visibleClips: [CutClip] {
        clips.reduce(into: []) { seen, clip in
            if let last = seen.last, last.shot == clip.shot, abs(last.stage.upperBound - clip.stage.lowerBound) < 0.01 {
                seen[seen.count - 1].stage = last.stage.lowerBound ... clip.stage.upperBound
            } else {
                var new = clip
                new.id = seen.count
                seen.append(new)
            }
        }
    }

    // MARK: What an editor does

    /// Cuts the film in two at a moment, as with a blade. Nothing changes until one of the halves does.
    @discardableResult
    mutating func split(at stage: Double) -> Bool {
        guard let here = clips.first(where: { $0.stage.contains(stage) }), stage - here.stage.lowerBound >= Self.shortest, here.stage.upperBound - stage >= Self.shortest else { return false }
        cuts.append(Cut(time: stage, shot: here.shot, isSplit: true))
        tidy()
        return true
    }

    /// Shows another angle for as long as one clip lasts.
    mutating func show(_ shot: String, in clip: CutClip) {
        guard self.shot(shot) != nil else { return }
        let after = cut(at: clip.stage.upperBound + Self.hair)?.shot, isLast = clip.stage.upperBound > range.upperBound - Self.hair
        cuts.removeAll { $0.time > clip.stage.lowerBound - Self.hair && $0.time < clip.stage.upperBound - Self.hair }
        cuts.append(Cut(time: clip.stage.lowerBound, shot: shot))
        if !isLast, let after, !cuts.contains(where: { abs($0.time - clip.stage.upperBound) < Self.hair }) { cuts.append(Cut(time: clip.stage.upperBound, shot: after)) }
        tidy()
    }

    /// Takes a clip out, picture and sound, and closes the hole. A second of the scene always stays.
    @discardableResult
    mutating func takeOut(_ clip: CutClip) -> Bool {
        let all = clips
        guard all.count > 1, all.contains(clip), length - clip.length >= 0.5 else { return false }
        if clip.id == 0 {
            trim(from: clip.stage.upperBound, to: range.upperBound)
            return true
        }
        if clip.id == all.count - 1 {
            trim(from: range.lowerBound, to: clip.stage.lowerBound)
            return true
        }
        let after = all[clip.id + 1]
        cuts.removeAll { $0.time > clip.stage.lowerBound - Self.hair && $0.time < after.stage.lowerBound + Self.hair }
        var new = (outs ?? []) + [clip.stage]
        new.sort { $0.lowerBound < $1.lowerBound }
        outs = new.reduce(into: [ClosedRange<Double>]()) { kept, next in
            if let last = kept.last, next.lowerBound <= last.upperBound + Self.hair { kept[kept.count - 1] = last.lowerBound ... max(last.upperBound, next.upperBound) } else { kept.append(next) }
        }
        cuts.append(Cut(time: pieceStart(at: after.stage.lowerBound + Self.hair), shot: after.shot))
        tidy()
        return true
    }

    /// Takes away the cut before a clip. What was seen before it goes on until the next one.
    mutating func joinUp(_ index: Int) {
        let all = clips
        guard all.indices.contains(index), index > 0 else { return }
        let time = all[index].stage.lowerBound
        guard !isSeam(time) else { show(all[index - 1].shot, in: all[index]); return }
        cuts.removeAll { abs($0.time - time) < Self.hair }
        tidy()
    }

    /// Puts back what was taken out at a seam. The shot before it goes on until the next cut.
    mutating func bringBack(_ seam: Seam) {
        outs?.removeAll { $0 == seam.out }
        if outs?.isEmpty == true { outs = nil }
        tidy()
    }

    /// Moves the place where one clip ends and the next one begins. Where a piece is missing, the hole moves along.
    mutating func moveEdge(before index: Int, to time: Double) {
        let all = clips
        guard all.indices.contains(index), index > 0 else { return }
        let before = all[index - 1], here = all[index]
        let wanted = min(max(time, before.start + Self.shortest), here.end - Self.shortest) - here.start
        guard before.start + Self.shortest < here.end - Self.shortest else { return }
        let from = here.stage.lowerBound, to = from + wanted
        if let i = outs?.firstIndex(where: { abs($0.upperBound - from) < Self.hair }), let hole = outs?[i] { outs?[i] = hole.lowerBound + wanted ... hole.upperBound + wanted }
        if let i = cuts.firstIndex(where: { abs($0.time - from) < Self.hair }) { cuts[i].time = to } else { cuts.append(Cut(time: to, shot: here.shot, isSplit: true)) }
        cuts.sort { $0.time < $1.time }
    }

    /// Lets the scene begin later or earlier, in seconds of the film as it is now.
    mutating func moveStart(by seconds: Double) { trim(from: seconds < 0 ? range.lowerBound + seconds : stageTime(at: min(seconds, length - 0.5)), to: range.upperBound) }

    mutating func moveEnd(by seconds: Double) { trim(from: range.lowerBound, to: seconds > 0 ? range.upperBound + seconds : stageTime(at: max(length + seconds, 0.5))) }

    /// What a cut does, for whoever wants to learn it from their own film.
    func join(before index: Int) -> Join? {
        let all = clips
        guard all.indices.contains(index), index > 0 else { return nil }
        let before = all[index - 1], here = all[index], time = here.stage.lowerBound, isWhole = abs(before.stage.upperBound - time) < 0.01
        if before.shot == here.shot { return isWhole ? .unseen : .jump }
        guard isWhole, let line = performance?.lines.last(where: { $0.line.time <= time + 0.12 }), time < line.line.time + line.line.duration - 0.2 else { return .pause }
        let into = time - line.line.time
        if into < 0.25 { return .straight }
        let faces = shot(here.shot)?.angle?.favours, left = shot(before.shot)?.angle?.favours
        if faces == line.actor { return .soundFirst(speaker: line.actor) }
        return left == line.actor || faces != nil ? .pictureFirst(speaker: line.actor) : .straight
    }

    /// The parts of a sound that are left in the film, where it begins at a moment of the performance and lasts for some seconds.
    /// The source is measured from the beginning of the sound.
    func parts(of length: Double, from stage: Double) -> [(time: Double, source: ClosedRange<Double>)] {
        var before = 0.0
        return pieces.compactMap { piece in
            defer { before += piece.upperBound - piece.lowerBound }
            let from = max(piece.lowerBound, stage), to = min(piece.upperBound, stage + length)
            return to - from > 0.005 ? (before + from - piece.lowerBound, from - stage ... to - stage) : nil
        }
    }
}
