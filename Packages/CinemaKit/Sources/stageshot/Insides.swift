import CoreGraphics
import FilmScience
import Foundation
import simd
import StageBench
import StageEngine
import StageModel
import StudioCore

/// Every way to do a scene, side by side, as the film camera sees it. What the game says about each of them has to be seen here first.
enum Insides {
    /// stageshot inside FOLDER SCENE [--from x,y,z --to x,y,z --lens 35] [--about b] [--share 0.5] [--at SECONDS] [--only light,camera] [--print meadow] [--with light.side,camera.low] [--width 480]
    static func shoot(to folder: String, scene: String) throws {
        let bench = try StageBench(quality: .fine), inside = try bench.inside(scene)
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        guard let play = inside.work.performance else { return }
        let time = option("at").flatMap(Double.init) ?? play.duration * (option("share").flatMap(Double.init) ?? 0.5), call = try bench.call(inside.work)
        let poses = call.poses(inside.work.state, play, at: time), people = call.people(inside.work.state, poses), width = Int(option("width") ?? "") ?? 480
        let only = option("only").map { $0.split(separator: ",").map(String.init) }
        var base = Version(about: option("about"))
        if let print = option("print") { base[.print] = print }
        for one in (option("with") ?? "").split(separator: ",") { let parts = one.split(separator: ".").map(String.init); if parts.count == 2, let station = Variation.Station(rawValue: parts[0]) { base[station] = parts[1] } }
        print(String(format: "%@ at %.1f of %.1f s, about %@", scene, time, play.duration, inside.subject(base, at: time)))
        if CommandLine.arguments.contains("--people") { for (id, one) in people.sorted(by: { $0.key < $1.key }) { print("  ", id, one.eyes, "looks", one.facing, "chest", one.chest, "face", (poses[id]?.morphs ?? []).enumerated().filter { !($0.element.magnitude < 0.02) }.map { String(format: "%d:%.2f", $0.offset, $0.element) }.joined(separator: " ")) } }
        // --from x,y,z --to x,y,z [--lens 35]: one picture from anywhere, to look at somebody from the side.
        func place(_ name: String) -> SIMD3<Float>? { option(name).map { $0.split(separator: ",").compactMap { Float($0) } }.flatMap { $0.count == 3 ? SIMD3($0[0], $0[1], $0[2]) : nil } }
        if let from = place("from") {
            var setup = inside.setup(base, at: time, people: people)
            (setup.camera.position, setup.camera.focalLength, setup.camera.roll) = (from, option("lens").flatMap(Double.init) ?? 35, 0)
            let to = place("to") ?? people[inside.subject(base, at: time)]?.eyes ?? .zero
            setup.camera.aim(at: to)
            setup.camera.focusDistance = Double(simd_distance(from, to))
            setup.state.struck.formUnion(inside.struck(for: setup.camera))
            try write(bench.photograph(setup, people: people, poses: poses, time: time, width: width, hidesGear: true), to: "\(folder)/\(scene)-\(String(format: "%.1f", time)).jpg")
            return
        }
        for station in Variation.Station.allCases where station != .acting && only?.contains(station.rawValue) ?? true {
            for (i, variation) in inside.variations(station).enumerated() {
                var version = base
                version[station] = variation.way
                let clock = ContinuousClock.now
                var setup = inside.setup(version, at: time, people: people)
                let took = clock.duration(to: .now), about = inside.subject(version, at: time)
                // The iris follows the light at another hour, as it will in the game.
                for _ in 0 ..< 3 {
                    guard let wish = inside.wish(version) else { break }
                    let reading = StageReading(state: setup.state, people: people, meters: bench.meter(setup, poses, people))
                    guard let stops = Metric.faceStops(about).value(reading), abs(stops - wish) > 0.2 else { break }
                    setup = inside.setup(version, at: time, people: people, exposure: AutoCrew.expose(setup.state.camera.exposure, faceStops: stops, target: wish))
                }
                setup.state.struck.formUnion(inside.struck(for: setup.camera))
                setup.state.actors.removeAll { inside.hidden(version, at: time).contains($0.id) }
                let image = try bench.photograph(setup, people: people, poses: poses, time: time, width: width, hidesGear: true)
                let reading = StageReading(state: setup.state, people: people, meters: bench.renderer.meters), c = setup.camera
                print(String(format: "  %-16@ %@ %5.0f mm at %5.2f %5.2f %5.2f  face %5.1f  ratio %5.1f  %5.2f ms  ", variation.id as NSString, about, c.focalLength, c.position.x, c.position.y, c.position.z,
                             Metric.faceStops(about).value(reading) ?? .nan, Metric.contrast(about).value(reading) ?? .nan, Double(took.components.attoseconds) / 1e15)
                        + { let one = inside.impression(setup, version, people: people, about: about); return Impression.Needle.allCases.map { String(format: "%@ %.2f", String($0.rawValue.prefix(4)), one[$0]) }.joined(separator: " ") + "  " }()
                        + setup.state.lights.map { String(format: "%@ %.2f", $0.id, $0.dimmer) }.joined(separator: ", "))
                try write(image, to: "\(folder)/\(scene)-\(station.rawValue)-\(i)-\(variation.way).jpg")
            }
        }
    }

    /// stageshot wishes [SCENE …] [--pairs]: whether every wish can be met, and in how many ways.
    static func wishes(_ names: [String]) throws {
        let bench = try StageBench(quality: .balanced)
        for script in ScriptScene.onSet where names.isEmpty || names.contains(script.id) {
            let inside = try bench.inside(script.id), troupe = try bench.troupe(Array(Set(inside.film.actors.map(\.cast))))
            print(script.id)
            // --values: the needles of the film and of every single way, for each part.
            if CommandLine.arguments.contains("--values") {
                for part in inside.parts {
                    for station in [Variation.Station.light, .camera, .lens, .hour, .cuts] {
                        for (i, one) in inside.variations(station).enumerated() where i > 0 || station == .light {
                            for isWith in [true, false] where isWith || station == .cuts || i == 0 {
                                var version = Version(about: isWith ? part : nil)
                                version[station] = one.way
                                guard let felt = inside.feeling(version, about: part, played: troupe) else { print("    \(part) \(one.id) never seen"); continue }
                                print("    \(part)\(isWith ? "" : " (by the cuts)") \(one.id) " + Impression.Needle.allCases.map { String(format: "%@ %.2f", String($0.rawValue.prefix(4)), felt[$0]) }.joined(separator: " "))
                            }
                        }
                    }
                }
            }
            print("  asked: " + inside.questions(played: troupe).map(\.id).joined(separator: " "))
            for wish in InsideWish.of(script) {
                let found = inside.ways(to: wish, played: troupe, pairs: CommandLine.arguments.contains("--pairs"))
                func name(_ version: Version) -> String { version.isFilm ? "stay" : version.changed.map { "\($0.rawValue).\(version[$0])" }.joined(separator: "+") }
                let faults = (found.isMetByFilm ? "  MET BY THE FILM" : "") + (found.isMetByRecipe ? "" : "  RECIPE FAILS") + (found.single.count + found.double.count < 2 ? "  ONLY \(found.single.count + found.double.count)" : "")
                print("  \(wish.id)\(faults): \(found.single.map(name).joined(separator: " "))" + (found.double.isEmpty ? "" : " | \(found.double.count) pairs, such as \(found.double.prefix(4).map(name).joined(separator: " "))"))
            }
        }
    }

    /// stageshot heads [SCENE …]: whoever has their head or their chest in a wall while they play, in every scene there is.
    static func heads(_ names: [String]) throws {
        let bench = try StageBench(quality: .balanced)
        var floors: [String: Ground] = [:]
        for script in ScriptScene.onSet where names.isEmpty || names.contains(script.id) {
            let (call, work, play) = try bench.scene(script.id)
            if floors[script.set] == nil { floors[script.set] = try Ground(bench.content.built(script.set), cell: 0.04) }
            guard let floor = floors[script.set] else { continue }
            var worst: [String: (room: Float, time: Double, at: SIMD3<Float>)] = [:]
            for time in stride(from: 0.0, to: play.duration, by: 0.25) {
                for (id, body) in call.people(work.state, call.poses(work.state, play, at: time)) {
                    let head = body.eyes - body.facing * 0.08, room = floor.view(at: SIMD2(head.x, head.z))
                    if room < worst[id]?.room ?? .infinity { worst[id] = (room, time, head) }
                }
            }
            for (id, one) in worst.sorted(by: { $0.key < $1.key }) {
                print(String(format: "%@ %-12@ %-9@ %-8@ %5.2f m of room for the head at %5.1f s, %5.2f %5.2f %5.2f", one.room < 0.09 ? "IN A WALL" : "         ", script.id as NSString, script.set as NSString, id as NSString, one.room, one.time, one.at.x, one.at.y, one.at.z))
            }
        }
    }
}
