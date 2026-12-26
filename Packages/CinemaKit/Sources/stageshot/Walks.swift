import CoreGraphics
import CoreText
import FilmScience
import Foundation
import Metal
import simd
import StageEngine
import StageModel
import StudioCore

/// Looks at sets the way somebody sees them who walks about on them.
enum Walks {
    /// stageshot ground SET OUT.png: the floor plan that the game works out, brighter where there is more room.
    static func ground(_ id: String, to path: String) throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let content = StageContent(device: device, folder: StageContent.locate())
        let set = try content.built(id), began = Date(), ground = Ground(set)
        print(String(format: "%@ %.0f ms, %d by %d cells", id, Date().timeIntervalSince(began) * 1000, ground.width, ground.depth))
        let zoom = 4, w = ground.width * zoom, h = ground.depth * zoom
        guard let sheet = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return }
        for z in 0 ..< ground.depth {
            for x in 0 ..< ground.width {
                let p = ground.origin + (SIMD2(Float(x), Float(z)) + 0.5) * ground.cell, room = ground.room(at: p), view = ground.view(at: p)
                let free = CGFloat(min(max(room / 1.2, 0), 1))
                let colour = room < 0 ? (view < 0 ? CGColor(srgbRed: 0.5, green: 0.1, blue: 0.05, alpha: 1) : CGColor(srgbRed: 0.45, green: 0.3, blue: 0.1, alpha: 1))
                    : room < Ground.shoulder ? CGColor(srgbRed: 0.2, green: 0.2, blue: 0.24, alpha: 1) : CGColor(srgbRed: 0.2, green: 0.35 + 0.6 * free, blue: 0.3, alpha: 1)
                sheet.setFillColor(colour)
                sheet.fill(CGRect(x: x * zoom, y: h - (z + 1) * zoom, width: zoom, height: zoom))
            }
        }
        func dot(_ p: SIMD2<Float>, _ size: CGFloat, _ colour: CGColor) {
            let q = (p - ground.origin) / ground.cell * Float(zoom)
            sheet.setFillColor(colour)
            sheet.fillEllipse(in: CGRect(x: CGFloat(q.x) - size / 2, y: CGFloat(h) - CGFloat(q.y) - size / 2, width: size, height: size))
        }
        let marks = set.manifest.marks
        for mark in marks { dot(SIMD2(mark.position.x, mark.position.z), 14, CGColor(srgbRed: 1, green: 0.8, blue: 0.2, alpha: 1)) }
        for (a, b) in zip(marks, marks.dropFirst()) {
            let began = Date(), way = ground.path(from: SIMD2(a.position.x, a.position.z), to: SIMD2(b.position.x, b.position.z))
            print(a.id, "→", b.id, way.map { $0.map { String(format: "%.1f %.1f", $0.x, $0.y) }.joined(separator: ", ") } ?? "no way", String(format: "%.1f ms", Date().timeIntervalSince(began) * 1000))
            for p in way ?? [] { dot(p, 8, CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)) }
        }
        if let image = sheet.makeImage() { try write(image, to: path) }
    }

    /// stageshot look SET FOLDER: the set from its middle in four directions, at eye level, with a lamp and a camera on it.
    static func look(_ id: String, to folder: String) throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let content = StageContent(device: device, folder: StageContent.locate()), renderer = try StageRenderer(content: content, quality: .fine)
        let manifest = try content.manifest(id), ground = try Ground(content.built(id))
        var state = StageState(set: id, camera: CameraState(position: SIMD3(0, 1.5, manifest.high.z - 1.2), focalLength: 35))
        state.atmosphere = Atmosphere(hour: option("hour").flatMap(Double.init) ?? 15)
        state.lights = [FilmLight(id: "key", name: "Key", fixture: "softbox", position: SIMD3(-1.6, 2.2, 2.4), target: SIMD3(0, 1.6, 0), dimmer: 0.4, kelvin: 4300)]
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let spots: [(String, SIMD2<Float>)] = [("middle", SIMD2(0, 0.6)), ("back", SIMD2(manifest.low.x + 1, manifest.high.z - 0.8)), ("front", SIMD2(manifest.high.x - 1, manifest.low.z + 1.2))]
        for (name, wish) in spots {
            let at = ground.nearest(wish)
            for (k, turn) in [Float(0), .pi / 2, .pi, -.pi / 2].enumerated() {
                var eye = CameraState(position: SIMD3(at.x, 1.7 + ground.height(at: at), at.y), focalLength: 18, exposure: ExposureSettings(tStop: 5.6), aspect: .wide)
                eye.yaw = turn
                eye.pitch = -0.08
                eye.focusDistance = 4
                var frame = StageFrame(state: state, poses: [:], time: 1)
                frame.viewer = eye
                try write(renderer.still(frame, width: 640, height: 346, warmUp: 24), to: "\(folder)/\(id)-\(name)-\(k).jpg")
            }
        }
    }
}

extension Walks {
    /// stageshot walk SET OUT.jpg [--who theo] [--manner cool]: somebody walks, runs, turns and sits, seen from behind the shoulder.
    static func walk(_ id: String, to path: String) throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let content = StageContent(device: device, folder: StageContent.locate()), renderer = try StageRenderer(content: content, quality: .fine)
        let manifest = try content.manifest(id), ground = try Ground(content.built(id)), who = option("who") ?? "theo"
        let troupe = try Troupe(content: StageContent.locate(), cast: [who]), member = CastMember.named(who)
        var state = StageState(set: id, camera: CameraState(position: SIMD3(0, 1.5, manifest.high.z - 1.2), focalLength: 35))
        state.atmosphere = Atmosphere(hour: option("hour").flatMap(Double.init) ?? 15)
        state.lights = [FilmLight(id: "key", name: "Key", fixture: "softbox", position: SIMD3(-1.6, 2.2, 2.4), target: SIMD3(0, 1.6, 0), dimmer: 0.4, kelvin: 4300)]
        let start = ground.nearest(SIMD2(0, manifest.high.z - 2.2))
        state.actors = [ActorState(id: "a", cast: who, position: SIMD3(start.x, 0, start.y), facing: .pi)]
        var walker = Walker(at: state.actors[0].position, facing: .pi, isFemale: member.isFemale), eye = Companion(behind: .pi)
        walker.manner = option("manner")
        var track = ActorTrack(start: walker.position, facing: .pi, posture: .stand, isFemale: member.isFemale)
        track.clips = [.init(time: 0, clip: Emotion.neutral.clip(.idle, female: member.isFemale, variant: 0), offset: 0)]
        let dt: Float = 1.0 / 60, columns = 6, rows = 6, w = 426, h = 240, seconds = 15.0
        guard let sheet = CGContext(data: nil, width: columns * w, height: rows * h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return }
        var shot = 0, time = 0.0, steps = 0
        while time < seconds {
            var wish = Walker.Wish()
            switch time {
            case 0.5 ..< 3: wish.go = eye.way(SIMD2(0, 1))
            case 3 ..< 4.2: wish.go = eye.way(SIMD2(1, 0.3))
            case 4.2 ..< 6.4: (wish.go, wish.isRunning) = (eye.way(SIMD2(0, -1)), true)
            case 7.2 ..< 8.6: wish.face = walker.isBusy ? nil : 0
            case 8.6 ..< 9.6: wish.go = eye.way(SIMD2(0, 0.4))
            default: break
            }
            if time > 10.2, walker.posture == .standing, !walker.isBusy, time < 11 {
                let ahead = SIMD3(sin(walker.facing), 0, cos(walker.facing))
                walker.sit(on: walker.position - ahead * 0.45, facing: walker.facing, at: time, troupe: troupe, into: &track)
            }
            if time > 13.4 { walker.standUp(at: time, troupe: troupe, into: &track) }
            steps += walker.step(wish, at: time, dt: dt, ground: ground, troupe: troupe, into: &track)
            eye.follow(walker.position + SIMD3(0, walker.posture == .sitting ? 1.15 : 1.5, 0), velocity: walker.velocity, dt: dt, ground: ground, ceiling: manifest.high.y - 0.2)
            if shot < columns * rows, time >= Double(shot) * seconds / Double(columns * rows) {
                let performance = Performance(duration: 1000, tracks: ["a": track])
                var frame = StageFrame(state: state, poses: troupe.poses(state.actors, performance: performance, time: time), time: time)
                frame.viewer = eye.camera
                frame.isCut = shot == 0
                let image = try renderer.still(frame, width: w, height: h, warmUp: shot == 0 ? 24 : 3)
                sheet.draw(image, in: CGRect(x: shot % columns * w, y: (rows - 1 - shot / columns) * h, width: w, height: h))
                shot += 1
            }
            time += Double(dt)
        }
        try print(steps, "steps,", track.path?.count ?? 0, "moments, clips", track.clips.map(\.clip), "bytes", JSONEncoder().encode(track).count)
        if let image = sheet.makeImage() { try write(image, to: path) }
    }
}

extension Walks {
    /// stageshot hall SET FOLDER [--hour N]: the studio round a set, with the work lights on and with the red lamp burning.
    static func hall(_ id: String, to folder: String) throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let content = StageContent(device: device, folder: StageContent.locate()), began = Date(), set = try content.built(id + HallBuilder.suffix), manifest = set.manifest
        print(String(format: "%@ built in %.0f ms, %d triangles, %d pieces, %.1f MB", manifest.id, Date().timeIntervalSince(began) * 1000, manifest.indexCount / 3, manifest.instances.count, Double(set.data.count) / 1e6))
        guard let hall = manifest.hall else { return }
        let renderer = try StageRenderer(content: content, quality: .fine)
        var state = StageState(set: manifest.id, camera: CameraState(position: SIMD3(0.4, 1.5, hall.roomHigh.z + 1), focalLength: 35), struck: ["wild wall"])
        state.camera.aim(at: SIMD3(0, 1.3, -1))
        state.atmosphere = Atmosphere(hour: option("hour").flatMap(Double.init) ?? 21, haze: 0.2)
        state.lights = [
            FilmLight(id: "key", name: "Key", fixture: "softbox", position: SIMD3(-1.6, 2.2, 2.4), target: SIMD3(0, 1.4, 0), dimmer: 0.4, kelvin: 4300),
            FilmLight(id: "back", name: "Back", fixture: "fresnel650", position: SIMD3(2.4, 2.4, -1.9), target: SIMD3(0, 1.4, 0), dimmer: 0.5, kelvin: 3200),
        ]
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let h = hall.high, l = hall.low, r = hall.roomHigh
        let views: [(String, SIMD3<Float>, SIMD3<Float>)] = [
            ("front", SIMD3(1.2, 1.7, h.z - 1.2), SIMD3(-0.3, 1.5, 0)), ("corner", SIMD3(h.x - 1.5, 1.8, r.z + 5.6), SIMD3(-1, 1.4, 0)), ("side", SIMD3(h.x - 0.6, 1.7, r.z + 0.4), SIMD3(r.x, 1.5, -2.4)),
            ("behind", SIMD3(r.x + 1.2, 1.7, hall.roomLow.z - 2.4), SIMD3(-1, 1.4, hall.roomLow.z - 0.4)), ("door", SIMD3(0.4, 1.7, 0.5), SIMD3(0, 2.3, h.z)), ("wall", SIMD3(1.5, 1.7, r.z + 1.2), SIMD3(l.x, 1.5, r.z + 4)),
        ]
        for rolling in [false, true] {
            for name in hall.work { state.practicals[name] = PracticalSetting(isOn: !rolling) }
            state.practicals[hall.red] = PracticalSetting(isOn: rolling)
            for (name, from, to) in views {
                var eye = CameraState(position: from, focalLength: 19, exposure: ExposureSettings(tStop: 5.6), aspect: .wide)
                eye.aim(at: to)
                eye.focusDistance = 4
                var frame = StageFrame(state: state, poses: [:], time: 1)
                frame.viewer = eye
                frame.darkest = option("darkest").flatMap(Float.init) ?? 0.12
                try write(renderer.still(frame, width: 960, height: 520, warmUp: 60), to: "\(folder)/\(id)-\(rolling ? "rolling" : "work")-\(name).jpg")
            }
        }
    }
}

extension Walks {
    /// stageshot crew FOLDER [--hour N]: everybody who works here, one after another in the light of the hall, and all of them at work.
    static func crew(to folder: String) throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let content = StageContent(device: device, folder: StageContent.locate()), renderer = try StageRenderer(content: content, quality: .fine)
        let manifest = try content.manifest("office" + HallBuilder.suffix)
        guard let hall = manifest.hall else { return }
        let people: [(String, Bool, String)] = [
            ("frank", false, "m_idle_look_around_01"), ("nora", true, "f_idle_breathe_03"), ("viktor", false, "m_idle_breathe_03"), ("leo", false, "m_headphones_idle"),
            ("anna", true, "f_documents_idle"), ("helen", true, "f_idle_breathe_03"), ("bruno", false, "m_idle_breathe_03"), ("mina", true, "f_idle_look_around_01"),
        ]
        let troupe = try Troupe(content: StageContent.locate(), cast: people.map(\.0))
        var state = StageState(set: manifest.id, camera: CameraState(position: SIMD3(-3.4, 1.5, hall.roomHigh.z + 1), focalLength: 35), struck: ["wild wall"])
        state.atmosphere = Atmosphere(hour: 21, haze: 0.2)
        state.lights = [FilmLight(id: "key", name: "Key", fixture: "softbox", position: SIMD3(-2.6, 2.6, hall.roomHigh.z + 2.0), target: SIMD3(0, 1.5, hall.roomHigh.z + 4.4), dimmer: 0.5, kelvin: 4300)]
        for name in hall.work { state.practicals[name] = PracticalSetting(isOn: true) }
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        var frame = StageFrame(state: state, poses: [:], time: 1.4)
        var tracks: [String: ActorTrack] = [:]
        for (i, (id, isFemale, clip)) in people.enumerated() {
            let at = SIMD3(Float(i) * 0.86 - 3.0, 0, hall.roomHigh.z + 4.4)
            frame.crew.append(ActorState(id: id, cast: id, position: at, facing: .pi))
            var track = ActorTrack(start: at, facing: .pi, posture: .stand, isFemale: isFemale)
            track.clips = [.init(time: 0, clip: clip, offset: 1)]
            track.moods = [.init(time: 0, emotion: .neutral, strength: 1)]
            tracks[id] = track
        }
        frame.poses = troupe.poses(frame.crew, performance: Performance(duration: 10, tracks: tracks), time: 1.4)
        frame.darkest = 0.12
        func shoot(_ name: String, from: SIMD3<Float>, to: SIMD3<Float>, lens: Double, width: Int, height: Int) throws {
            var eye = CameraState(position: from, focalLength: lens, exposure: ExposureSettings(tStop: 8), aspect: .wide)
            eye.aim(at: to)
            eye.focusDistance = Double(simd_distance(from, to))
            frame.viewer = eye
            try write(renderer.still(frame, width: width, height: height, warmUp: 40), to: "\(folder)/\(name).jpg")
        }
        try shoot("all", from: SIMD3(0, 1.6, hall.roomHigh.z - 0.4), to: SIMD3(0, 1.0, hall.roomHigh.z + 4.4), lens: 24, width: 1400, height: 760)
        for (id, actor) in zip(people.map(\.0), frame.crew) {
            let p = actor.position + SIMD3(0, 1.62, 0)
            try shoot(id, from: p + SIMD3(0.12, 0.02, -1.3), to: p, lens: 50, width: 640, height: 480)
        }
    }
}

extension Walks {
    /// stageshot motions OUT-FOLDER [--only WORD]: every motion at three moments, so that somebody can choose from them.
    static func motions(to folder: String) throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let content = StageContent(device: device, folder: StageContent.locate()), renderer = try StageRenderer(content: content, quality: .light)
        let troupe = try Troupe(content: StageContent.locate(), cast: ["viktor", "mina"]), only = option("only")
        let names = troupe.library.clips.keys.filter { only == nil || $0.contains(only!) }.sorted()
        var state = StageState(set: "stage", camera: CameraState(position: SIMD3(0, 1.1, 3.4), focalLength: 35))
        state.atmosphere = Atmosphere(hour: 15)
        state.lights = [FilmLight(id: "key", name: "Key", fixture: "softbox", position: SIMD3(-1.6, 2.4, 2.4), target: SIMD3(0, 1.2, 0), dimmer: 0.5, kelvin: 5000)]
        let w = 150, h = 210, columns = 5, rows = 5, phases = 3
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        for page in 0 ... (names.count - 1) / (columns * rows) {
            guard let sheet = CGContext(data: nil, width: columns * phases * w, height: rows * (h + 22), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return }
            for (i, name) in names.dropFirst(page * columns * rows).prefix(columns * rows).enumerated() {
                let isFemale = name.hasPrefix("f_"), who = isFemale ? "mina" : "viktor"
                state.actors = [ActorState(id: "a", cast: who, position: .zero, facing: 0.35)]
                for k in 0 ..< phases {
                    let time = troupe.library.duration(name) * (0.2 + 0.3 * Double(k))
                    var track = ActorTrack(start: .zero, facing: 0.35, posture: .stand, isFemale: isFemale)
                    track.clips = [.init(time: 0, clip: name, offset: 0)]
                    var frame = StageFrame(state: state, poses: troupe.poses(state.actors, performance: Performance(duration: 100, tracks: ["a": track]), time: time), time: time)
                    var eye = CameraState(position: SIMD3(0, 1.0, 3.3), focalLength: 40, exposure: ExposureSettings(tStop: 5.6), aspect: .wide)
                    eye.aim(at: SIMD3(0, 0.95, 0))
                    eye.focusDistance = 3.3
                    frame.viewer = eye
                    frame.isCut = true
                    let picture = try renderer.still(frame, width: w, height: h, warmUp: page == 0 && i == 0 && k == 0 ? 30 : 2)
                    sheet.draw(picture, in: CGRect(x: (i % columns * phases + k) * w, y: (rows - 1 - i / columns) * (h + 22), width: w, height: h))
                }
                write(String(format: "%@ %.1fs", name, troupe.library.duration(name)), at: CGPoint(x: i % columns * phases * w + 4, y: (rows - 1 - i / columns) * (h + 22) + h + 6), on: sheet)
            }
            if let image = sheet.makeImage() { try write(image, to: "\(folder)/motions-\(page).jpg") }
        }
    }
}

/// A word on a contact sheet.
private func write(_ text: String, at place: CGPoint, on sheet: CGContext) {
    let font = CTFontCreateWithName("Menlo" as CFString, 13, nil)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font, NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(srgbRed: 1, green: 0.9, blue: 0.5, alpha: 1),
    ]))
    sheet.textPosition = place
    CTLineDraw(line, sheet)
}

extension Walks {
    /// stageshot floor SET FOLDER [--hour N]: everybody at work on a set: the plan from above, and pictures from where somebody stands.
    static func floor(_ id: String, to folder: String) throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let content = StageContent(device: device, folder: StageContent.locate()), renderer = try StageRenderer(content: content, quality: .fine)
        let name = try FloorPlan.set(id, manifest: content.manifest(id)), manifest = try content.manifest(name), plan = FloorPlan(manifest), struck = FloorPlan.struck(manifest)
        let ground = try Ground(content.built(name), struck: struck, standing: plan.footprints), troupe = try Troupe(content: StageContent.locate(), cast: CrewMember.all.map(\.id) + ["theo"])
        var floor = SetFloor(ground: ground, troupe: troupe)
        for member in CrewMember.all {
            guard let post = plan.posts[member.id] else { continue }
            floor.add(member.id, cast: member.id, isFemale: member.isFemale, at: post.place, facing: post.facing, habits: member.habits, manner: member.manner)
            if simd_distance(post.place, ground.nearest(post.place)) > 0.05 { print(id, member.id, "stands in something, moved by", simd_distance(post.place, ground.nearest(post.place))) }
        }
        floor.add("player", cast: "theo", isFemale: false, at: plan.door.place, facing: plan.door.facing)
        for (name, post) in [("door", plan.door), ("village", plan.village), ("mirror", plan.mirror), ("corner", plan.corner)] {
            if simd_distance(post.place, ground.nearest(post.place)) > 0.05 { print(id, name, "is in something, moved by", simd_distance(post.place, ground.nearest(post.place))) }
            if ground.path(from: plan.door.place, to: post.place) == nil { print(id, "no way to", name) }
        }
        for post in plan.posts where ground.path(from: plan.door.place, to: post.value.place) == nil { print(id, "no way to", post.key) }
        for seat in plan.seats { print(id, seat.id, "front room", ground.room(at: seat.front), ground.path(from: plan.door.place, to: seat.front) == nil ? "no way" : "") }
        for mark in manifest.marks where ground.path(from: plan.door.place, to: SIMD2(mark.position.x, mark.position.z)) == nil { print(id, "no way to mark", mark.id) }

        var state = StageState(set: name, camera: CameraState(position: plan.camera, focalLength: 35), struck: struck)
        state.camera.aim(at: SIMD3(0, 1.3, -1))
        state.atmosphere = Atmosphere(hour: option("hour").flatMap(Double.init) ?? (manifest.isExterior ? 16 : 21), haze: 0.15)
        state.lights = [FilmLight(id: "key", name: "Key", fixture: "softbox", position: SIMD3(-1.6, 2.2, 2.0), target: SIMD3(0, 1.4, 0), dimmer: 0.4, kelvin: 4300)]
        for lamp in manifest.hall?.work ?? [] { state.practicals[lamp] = PracticalSetting(isOn: true) }
        for i in 0 ..< 180 { _ = floor.step(1.0 / 60, player: "player", lead: i > 30 ? .init(go: SIMD2(0, -1)) : .init()) }
        func picture(_ from: SIMD3<Float>, _ to: SIMD3<Float>, lens: Double, _ label: String) throws {
            var frame = StageFrame(state: state, poses: troupe.poses(floor.people.map(\.state), performance: floor.performance, time: floor.time), time: floor.time)
            frame.crew = floor.people.map(\.state)
            frame.dressing = plan.equipment
            frame.darkest = manifest.hall == nil ? 4 : 0.12
            var eye = CameraState(position: from, focalLength: lens, exposure: ExposureSettings(tStop: 5.6), aspect: .wide)
            eye.aim(at: to)
            eye.focusDistance = 5
            frame.viewer = eye
            try write(renderer.still(frame, width: 1280, height: 692, warmUp: 50), to: "\(folder)/\(id)-\(label).jpg")
        }
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let d = plan.door.place, m = plan.village.place, c = plan.corner.place
        try picture(SIMD3(d.x + 0.4, 1.8, d.y + 0.1), SIMD3(0.3, 1.2, plan.camera.z - 1), lens: 21, "door")
        try picture(SIMD3(m.x + 0.6, 1.75, m.y + 1.6), SIMD3(m.x - 1.2, 1.2, plan.camera.z - 1), lens: 24, "village")
        try picture(SIMD3(-2.4, 1.7, plan.camera.z - 1.6), SIMD3(c.x, 1.1, c.y), lens: 20, "back")
        try picture(SIMD3(0.4, manifest.isExterior ? 8 : 5.4, plan.camera.z + 6), SIMD3(0.4, 0.4, plan.camera.z + 0.6), lens: 20, "above")
        let began = Date()
        for _ in 0 ..< 600 { _ = floor.step(1.0 / 60, player: "player", lead: .init()) }
        print(String(format: "%@ one moment of the floor takes %.2f ms", id, Date().timeIntervalSince(began) / 600 * 1000))
        let posing = Date()
        for _ in 0 ..< 60 { _ = troupe.poses(floor.people.map(\.state), performance: floor.performance, time: floor.time) }
        print(String(format: "%@ nine poses take %.2f ms", id, Date().timeIntervalSince(posing) / 60 * 1000))
    }
}
