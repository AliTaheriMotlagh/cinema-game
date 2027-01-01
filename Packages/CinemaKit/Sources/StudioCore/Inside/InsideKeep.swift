import FilmScience
import Foundation
import simd
import StageModel

/// What somebody takes home who has changed a scene while they walked about in it.
public struct Keepsake: Hashable, Sendable {
    public var version: Version
    /// How far the iris was open when they saw it like this. Nil where nobody had to touch it.
    public var exposure: ExposureSettings?

    public init(version: Version, exposure: ExposureSettings? = nil) { (self.version, self.exposure) = (version, exposure) }
}

public extension Version {
    /// The jobs of a film that somebody has done who made it like this.
    var jobs: Set<FilmProject.Job> {
        let all: [(Variation.Station, FilmProject.Job)] = [(.light, .lighting), (.hour, .lighting), (.camera, .camera), (.lens, .camera), (.move, .camera), (.acting, .direction), (.cuts, .editing), (.print, .colour)]
        return Set(all.filter { self[$0.0] != Self.film }.map(\.1)).union(about == nil ? [] : [.editing])
    }
}

public extension InsideScene {
    /// What the names of the shots begin with that belong to somebody’s own version.
    static let mine = "mine."

    /// Whom a picture is about, and which picture of the film or which angle it goes out from. Two moments with the same view come out of one camera.
    private struct View: Hashable {
        var about: String
        var source: String
    }

    /// The scene as somebody has made it in here, ready to be put into a film: their lamps, their hour, a camera for each of their pictures, and their
    /// cuts. Each camera runs from the first word to the last, as on any set, so whoever wants to can cut it again. The angles of the film stay beside them.
    func kept(_ mine: Keepsake, troupe: Troupe) -> SceneWork {
        var out = work
        guard let play = work.performance else { return out }
        let version = settled(mine.version)
        if version[.light] != Version.film || version[.hour] != Version.film {
            let lit = setup(version, at: play.duration / 2, people: home, exposure: mine.exposure).state
            // At home nobody holds the lamp any more, so it gets a stand.
            let lamps = lit.lights.map { lamp in
                var lamp = lamp
                if lamp.id == Self.held { lamp.id = Self.key + Variation.hand }
                return lamp
            }
            (out.state.lights, out.state.atmosphere, out.state.practicals, out.isLitByPlayer) = (lamps, lit.atmosphere, lit.practicals, true)
            out.expose(lit.camera.exposure, whiteBalance: lit.camera.whiteBalance)
        }
        if version[.acting] != Version.film, let other = self.play(version) { (out.performance, out.intensity) = (other, work.intensity * (Self.levels[version[.acting]] ?? 1)) }
        guard version.about != nil || [.camera, .lens, .move, .cuts].contains(where: { version[$0] != Version.film }) else { return out }
        let step = 0.1, count = Int((play.duration / step).rounded(.up)) + 1, stock = out.state.camera, list = views(version)
        let everybody = (0 ... count).map { people(troupe, at: Double($0) * step) }
        var shots: [Shot] = [], cuts: [Cut] = []
        let pieces = version[.move] == Version.film ? [] : pieces(version)
        for view in list.map(\.view).reduce(into: [View](), { if !$0.contains($1) { $0.append($1) } }) {
            let mine = list.indices.filter { list[$0].view == view }, at = list[mine[0]].at, aims = everybody.enumerated().map { camera(version, at: Double($0) * step, cut: at, people: $1, stock: stock) }
            let parts = mine.map { Int(list[$0].from / step) ..< Int(($0 + 1 < list.count ? list[$0 + 1].from : play.duration) / step) + 1 }
            let spans = mine.map { list[$0].from ... max(list[$0].from, $0 + 1 < list.count ? list[$0 + 1].from : work.range.upperBound) }
            // Whoever looks out of somebody’s eyes goes where these eyes go. Every other camera stands on its legs, and then it does what it is asked to do there.
            for legs in version[.camera] == "eyes" ? [follow(aims, parts)] : stand(aims, on: view.about, everybody, parts, isOver: version[.camera] == "shoulder") {
                let one = roll(legs, version, parts, spans, pieces, each: step, everybody)
                let shot = Shot(id: "\(Self.mine)\(shots.count + 1)", name: name(version, view), angle: angle(version, view), take: Self.shoot(one, each: step, for: play.duration) { camera, time in shaken(camera, version, at: time, in: pieces.last { $0.lowerBound <= time }) }, isPlayers: true)
                shots.append(shot)
                // Where the picture came from somebody else, the cut is where it was on the set, and not a few frames earlier.
                cuts += one.cuts.map { from in Cut(time: mine.first { Int(list[$0].from / step) == from }.map { list[$0].from } ?? Double(from) * step, shot: shot.id) }
            }
        }
        cuts.sort { $0.time < $1.time }
        (out.shots, out.cuts) = (shots + out.shots, cuts)
        return out
    }

    /// What there is to be seen one after the other, and from when on, to a hundredth of a second. On the set the picture runs over to whoever begins to
    /// speak, and in a film that is a cut. `at` is a moment at which it is there for certain.
    private func views(_ version: Version) -> [(from: Double, at: Double, view: View)] {
        func view(_ time: Double) -> View { View(about: subject(version, at: time), source: source(version, at: time)) }
        let (first, last) = (work.range.lowerBound, work.range.upperBound)
        var out = [(from: first, at: first + 0.02, view: view(first + 0.02))]
        for time in stride(from: first + 0.1, to: last - 0.05, by: 0.1) where view(time) != out[out.count - 1].view {
            var (low, high) = (time - 0.1, time)
            while high - low > 0.01 {
                let middle = (low + high) / 2
                if view(middle) == out[out.count - 1].view { low = middle } else { high = middle }
            }
            out.append((high, time, view(time)))
        }
        // A word in between is no reason to go there and back.
        let isBlink = version[.camera] != Version.film || version[.cuts] != Version.film
        var long: [(from: Double, at: Double, view: View)] = []
        for (i, one) in out.enumerated() where i == 0 || !isBlink || (i + 1 < out.count ? out[i + 1].from : last) - one.from > 0.6 { if long.last?.view != one.view { long.append(one) } }
        return long
    }

    /// Out of which picture of the film a picture is made. Whoever has brought a stand of their own needs none.
    private func source(_ version: Version, at time: Double) -> String {
        guard version[.camera] == Version.film else { return "" }
        return switch version[.cuts] {
        case "never", "speaker", "listener": ""
        case "fast": Self.angle(at: time).rawValue
        default: work.cut(at: time)?.shot ?? ""
        }
    }

    private func angle(_ version: Version, _ view: View) -> AutoCrew.Angle? {
        let isB = view.about == "b"
        switch version[.camera] {
        case "far": return .master
        case "shoulder": return isB ? .overB : .overA
        case Version.film:
            if version[.cuts] == "never" { return .master }
            if version[.cuts] == "fast" { return AutoCrew.Angle(rawValue: view.source) }
            if version.about == nil, let shot = work.shot(view.source) { return shot.angle }
        default: break
        }
        return isB ? .closeB : .closeA
    }

    private func name(_ version: Version, _ view: View) -> String {
        for station in [Variation.Station.camera, .lens] where version[station] != Version.film { if let way = variation(station, version[station]) { return way.name } }
        return (version.about == nil ? work.shot(view.source)?.name : nil) ?? angle(version, view)?.name ?? "Your own angle"
    }

    /// One camera and what it does: where it is wanted ten times a second, where it is all at once somewhere else, and when the film goes over to it.
    private struct Way {
        var wanted: [CameraState] = []
        var jumps: Set<Int> = []
        var cuts: [Int] = []
    }

    /// A place where a camera stands from some moment on, and where in its picture the face belongs.
    private struct Post: Equatable {
        var from: Int
        var camera: CameraState
        var eyes: SIMD2<Double>
        /// The film comes over from another camera.
        var isCut: Bool
    }

    /// A camera that is always where it is wanted. When that is suddenly somewhere else, it waits until it has lasted.
    private func follow(_ aims: [CameraState], _ parts: [Range<Int>]) -> Way {
        var out = Way(cuts: parts.map(\.lowerBound)), away = 0
        for (i, next) in aims.enumerated() {
            guard let last = out.wanted.last else { out.wanted.append(next); continue }
            away = simd_distance(next.position, last.position) > 0.35 ? away + 1 : 0
            if away > 8 { (_, away) = (out.jumps.insert(i), 0) }
            var now = away == 0 ? next : last
            if away > 0 { (now.yaw, now.pitch) = (next.yaw, next.pitch) }
            out.wanted.append(now)
        }
        return out
    }

    /// Cameras on legs. Each looks for the place from which it sees somebody well for the longest time, and only its head turns. Where they go too far away or
    /// behind something, it rolls on, as slowly as somebody pushes a dolly, and where nobody can roll the film cuts to another one. `parts` is when the film
    /// shows this view.
    private func stand(_ aims: [CameraState], on part: String, _ everybody: [People], _ parts: [Range<Int>], isOver: Bool) -> [Way] {
        /// Somebody or something is in the way, or one sees nothing but hair.
        func isBad(_ camera: CameraState, _ i: Int) -> Bool {
            guard let face = everybody[i][part] else { return false }
            let to = camera.position - face.eyes, way = simd_normalize(SIMD3(to.x, 0, to.z)), other = isOver ? nil : everybody[i].first { $0.key != part }?.value
            return props.block(camera.position, face.eyes) || !passes(camera.position, face.eyes) || hides(other, from: camera.position, face.eyes) > 2 || simd_dot(way, simd_normalize(SIMD3(face.facing.x, 0, face.facing.z))) < -0.1
        }
        func size(_ camera: CameraState, _ i: Int) -> Double { everybody[i][part].map { camera.focalLength / max(0.1, Double(simd_distance(camera.position, $0.eyes))) } ?? 1 }
        func works(_ camera: CameraState, _ i: Int) -> Bool {
            if simd_distance(camera.position, aims[i].position) < 0.05 { return true }
            return (0.62 ... 1.6).contains(size(camera, i) / size(aims[i], i)) && (!isBad(camera, i) || isBad(aims[i], i))
        }
        /// For how many moments from here on it can stay there. Somebody may walk through the picture.
        func lasts(_ camera: CameraState, _ from: Int, _ to: Int) -> Int {
            var fails = 0
            for i in stride(from: from, to: to, by: 2) {
                fails = works(camera, i) ? 0 : fails + 1
                if fails > (to - from < 20 ? 1 : 3) { return max(0, i - from - fails * 2 + 2) }
            }
            return to - from
        }
        func eyes(_ camera: CameraState, _ i: Int) -> SIMD2<Double> { everybody[i][part].flatMap { CameraGeometry(camera).project($0.eyes)?.frame }.map { simd_clamp($0, SIMD2(0.12, 0.12), SIMD2(0.88, 0.8)) } ?? SIMD2(0.5, 0.4) }
        var ways: [[Post]] = []
        for piece in parts {
            let end = min(piece.upperBound, aims.count), first = min(piece.lowerBound, end - 1)
            var i = first, now = 0
            while i < end {
                var best = (camera: aims[i], at: i, lasts: 0)
                for k in stride(from: i, to: min(end, i + 80), by: 4) where k == i || simd_distance(aims[k].position, best.camera.position) > 0.15 {
                    let long = lasts(aims[k], i, end)
                    if long > best.lasts { best = (aims[k], k, long) }
                    if long == end - i { break }
                }
                var post = Post(from: i, camera: best.camera, eyes: eyes(best.camera, best.at), isCut: true)
                if i > first, let last = ways[now].last, simd_distance(last.camera.position, post.camera.position) < 2.6, !props.block(last.camera.position, post.camera.position) {
                    post.isCut = false
                    ways[now].append(post)
                } else if let old = ways.firstIndex(where: { way in (i == first || way != ways[now]) && way.contains { simd_distance($0.camera.position, post.camera.position) < 0.6 } }) {
                    now = old
                    ways[now].append(post)
                } else {
                    now = ways.count
                    ways.append([post])
                }
                i += max(12, best.lasts)
            }
        }
        return ways.map { ride($0, aims, on: part, everybody) }
    }

    /// What one camera does that stands at these places one after the other.
    private func ride(_ posts: [Post], _ aims: [CameraState], on part: String, _ everybody: [People]) -> Way {
        var out = Way(cuts: posts.filter(\.isCut).map(\.from)), now = 0
        for i in aims.indices {
            // Between two pieces of the film nobody sees it, and it goes to where it is wanted next.
            while now + 1 < posts.count, posts[now + 1].from <= i {
                now += 1
                if posts[now].isCut { out.jumps.insert(i) }
            }
            var camera = posts[now].camera, wish = posts[now].eyes
            func roll(from a: Post, to b: Post, _ share: Float) {
                let k = Float(Ease.smoother(Double(share)))
                camera.position = simd_mix(a.camera.position, b.camera.position, SIMD3(repeating: k))
                camera.focalLength = a.camera.focalLength + (b.camera.focalLength - a.camera.focalLength) * Double(k)
                wish = simd_mix(a.eyes, b.eyes, SIMD2(repeating: Double(k)))
            }
            // Seven moments before it has to be there it begins to roll, and as many later it stands.
            if !posts[now].isCut, i - posts[now].from < 7 { roll(from: posts[now - 1], to: posts[now], Float(i - posts[now].from + 7) / 14) } else if now + 1 < posts.count, !posts[now + 1].isCut, posts[now + 1].from - i < 7 { roll(from: posts[now], to: posts[now + 1], Float(7 - (posts[now + 1].from - i)) / 14) }
            if simd_distance(camera.position, aims[i].position) < 0.05, abs(camera.focalLength / aims[i].focalLength - 1) < 0.03 { camera = aims[i] } else if let face = everybody[i][part] {
                let tilt = camera.roll
                Operator.compose(&camera, on: face.eyes, at: wish)
                camera.roll = tilt
                camera.focusDistance = Operator.focusDistance(camera, to: face.eyes)
            }
            out.wanted.append(camera)
        }
        return out
    }

    /// The same camera with the move that somebody wants, for as long as the film shows it. `spans` is from when until when that is, and `pieces` are the
    /// pictures as one saw them on the set: when somebody else begins to speak in a wide one, the camera goes on with what it does.
    private func roll(_ way: Way, _ version: Version, _ parts: [Range<Int>], _ spans: [ClosedRange<Double>], _ pieces: [ClosedRange<Double>], each step: Double, _ everybody: [People]) -> Way {
        guard Self.rails.contains(version[.move]) else { return way }
        var out = way
        for (part, span) in zip(parts, spans) {
            var last: ClosedRange<Double>?
            for i in part where way.wanted.indices.contains(i) && everybody.indices.contains(i) {
                let time = min(max(Double(i) * step, span.lowerBound + 0.005), max(span.lowerBound + 0.005, span.upperBound - 0.005))
                guard let piece = pieces.last(where: { $0.lowerBound <= time }) else { continue }
                if piece != last { out.jumps.insert(i) }
                last = piece
                let marks = everybody[min(everybody.count - 1, Int(piece.lowerBound / step) + 1)]
                out.wanted[i] = rolled(way.wanted[i], version, at: time, in: piece, people: everybody[i], marks: marks)
            }
            out.jumps.insert(part.upperBound)
        }
        return out
    }

    /// Hands take a moment for everything.
    private static func shoot(_ way: Way, each step: Double, for duration: Double, by hand: (CameraState, Double) -> CameraState) -> CameraTake {
        let wanted = way.wanted
        guard var now = wanted.first else { return CameraTake(base: CameraState()) }
        now.support = .sticks
        var take = CameraTake(base: now), spin = SIMD2<Float>.zero, last = 0
        let dt = Float(1 / CameraTake.sampleRate)
        for i in 0 ... Int((duration * CameraTake.sampleRate).rounded(.up)) {
            let at = Double(i) / CameraTake.sampleRate / step, a = min(wanted.count - 1, Int(at + 1e-6)), b = min(wanted.count - 1, a + 1)
            var aim = way.jumps.contains(b) ? wanted[a] : InsideGame.glide(wanted[a], to: wanted[b], Float(at) - Float(a))
            aim.support = .sticks
            if a != last, way.jumps.contains(a) { (now, spin) = (aim, .zero) }
            last = a
            let gap = SIMD2(Walker.difference(now.yaw, aim.yaw), aim.pitch - now.pitch), force: SIMD2<Float> = gap * 60 - spin * 15
            spin += force * dt
            (aim.yaw, aim.pitch) = (now.yaw + spin.x * dt, now.pitch + spin.y * dt)
            aim.focusDistance = now.focusDistance + (aim.focusDistance - now.focusDistance) * 0.2
            now = aim
            take.record(hand(now, Double(i) / CameraTake.sampleRate))
        }
        return take
    }
}

public extension FilmProject {
    /// A film that begins with a version somebody has made on the set. It has a name of its own, and the other scenes wait for the crew.
    init(_ mine: Keepsake, _ work: SceneWork, story: Story, title: String, manifests: (String) -> SetManifest?) {
        self.init(story: story, title: title, manifests: manifests)
        guard let i = scenes.firstIndex(where: { $0.script.id == work.script.id }) else { return }
        if let tongue = work.tongue { speak(tongue) }
        for (part, member) in work.state.actors.filter({ !$0.isExtra }).map({ (work.script.character($0.id), $0.cast) }) { recast(part, as: member) }
        scenes[i] = work
        done.formUnion(mine.version.jobs)
        if let print = story.prints.first(where: { $0.id == mine.version[.print] }) { project(print) }
    }
}
