// Renders stills of the set on a Mac, for judging pictures without a phone.
//   swift run -c release stageshot SHOT OUT.png [--width 1600] [--samples 1] [--view graded|log|falseColour]
import CoreGraphics
import FilmScience
import Foundation
import ImageIO
import Metal
import StageBench
import StageEngine
import StageModel
import StudioCore
import UniformTypeIdentifiers

func option(_ name: String) -> String? {
    guard let i = CommandLine.arguments.firstIndex(of: "--\(name)"), i + 1 < CommandLine.arguments.count else { return nil }
    return CommandLine.arguments[i + 1]
}

func write(_ image: CGImage, to path: String) throws {
    let url = URL(fileURLWithPath: path) as CFURL, type: UTType = path.hasSuffix(".jpg") ? .jpeg : .png
    guard let file = CGImageDestinationCreateWithURL(url, type.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
    guard CGImageDestinationFinalize(file) else { throw CocoaError(.fileWriteUnknown) }
}

if CommandLine.arguments.dropFirst().first == "read" { Voices.read(); exit(0) }
if CommandLine.arguments.dropFirst().first == "shelf" { Shelf.write(); exit(0) }
if CommandLine.arguments.count >= 4, CommandLine.arguments[1] == "say" { try Voices.say(CommandLine.arguments[3], to: CommandLine.arguments[2]); exit(0) }

if CommandLine.arguments.count >= 2, CommandLine.arguments[1] == "ear" { Voices.ear(); exit(0) }
if CommandLine.arguments.count >= 2, CommandLine.arguments[1] == "lean" { Voices.lean(); exit(0) }
if CommandLine.arguments.count >= 2, CommandLine.arguments[1] == "manner" { Voices.manner(); exit(0) }
if CommandLine.arguments.count >= 2, CommandLine.arguments[1] == "follow" { try Voices.follow(); exit(0) }
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "act" { try await Voices.act(to: CommandLine.arguments[2]); exit(0) }
if CommandLine.arguments.count >= 4, CommandLine.arguments[1] == "voices" { try Voices.many(CommandLine.arguments[2], to: CommandLine.arguments[3]); exit(0) }

if CommandLine.arguments.count >= 4, CommandLine.arguments[1] == "place" { try Places.shoot(CommandLine.arguments[2], to: CommandLine.arguments[3]); exit(0) }
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "store" { try Places.store(to: CommandLine.arguments[2]); exit(0) }
if CommandLine.arguments.count >= 4, CommandLine.arguments[1] == "ground" { try Walks.ground(CommandLine.arguments[2], to: CommandLine.arguments[3]); exit(0) }
if CommandLine.arguments.count >= 4, CommandLine.arguments[1] == "look" { try Walks.look(CommandLine.arguments[2], to: CommandLine.arguments[3]); exit(0) }
if CommandLine.arguments.count >= 4, CommandLine.arguments[1] == "walk" { try Walks.walk(CommandLine.arguments[2], to: CommandLine.arguments[3]); exit(0) }
if CommandLine.arguments.count >= 4, CommandLine.arguments[1] == "hall" { try Walks.hall(CommandLine.arguments[2], to: CommandLine.arguments[3]); exit(0) }
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "crew" { try Walks.crew(to: CommandLine.arguments[2]); exit(0) }
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "motions" { try Walks.motions(to: CommandLine.arguments[2]); exit(0) }
if CommandLine.arguments.count >= 4, CommandLine.arguments[1] == "floor" { try Walks.floor(CommandLine.arguments[2], to: CommandLine.arguments[3]); exit(0) }

if CommandLine.arguments.count >= 2, CommandLine.arguments[1] == "wishes" { try Insides.wishes(CommandLine.arguments.dropFirst(2).filter { !$0.hasPrefix("--") }); exit(0) }
if CommandLine.arguments.count >= 2, CommandLine.arguments[1] == "heads" { try Insides.heads(Array(CommandLine.arguments.dropFirst(2))); exit(0) }
if CommandLine.arguments.count >= 4, CommandLine.arguments[1] == "inside" { try Insides.shoot(to: CommandLine.arguments[2], scene: CommandLine.arguments[3]); exit(0) }
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "eyes" { try Days.eyes(to: CommandLine.arguments[2]); exit(0) }
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "scenes" { try Days.scenes(to: CommandLine.arguments[2]); exit(0) }
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "plan" { try Plans.draw(CommandLine.arguments[2]); exit(0) }
if CommandLine.arguments.count >= 2, CommandLine.arguments[1] == "sizes" { Plans.sizes(); exit(0) }
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "cost" { try Days.cost(CommandLine.arguments[2]); exit(0) }
if CommandLine.arguments.count >= 4, CommandLine.arguments[1] == "day" { try Days.play(CommandLine.arguments[2], to: CommandLine.arguments[3]); exit(0) }

// stageshot title OUT.jpg [--mirrored yes] [--drift 1]: what stands behind the first menu, in the shape of a phone.
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "title" {
    let bench = try StageBench(quality: .fine), isMirrored = option("mirrored") != nil
    let manifest = try bench.content.manifest("office")
    var setup = TitleShot.setup(manifest, isMirrored: isMirrored)
    let poses = try bench.poses(setup.state.actors), people = try bench.people(setup.state.actors, poses: poses)
    AutoCrew.light(&setup.state, people: people, manifest: manifest, mood: .night)
    setup.camera = TitleShot.camera(setup.camera, isMirrored: isMirrored, drift: Float(option("drift") ?? "") ?? 0)
    setup.camera.aspect = .wide
    try write(bench.photograph(setup, people: people, poses: poses, width: Int(option("width") ?? "") ?? 1200, samples: 4, hidesGear: true), to: CommandLine.arguments[2])
    exit(0)
}

// stageshot lessons FOLDER [ID...]: photographs lessons before and after their solution and prints every goal.
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "lessons" {
    let folder = CommandLine.arguments[2], wanted = Set(CommandLine.arguments.dropFirst(3))
    let bench = try StageBench(quality: .fine)
    for lesson in Curriculum.all where wanted.isEmpty || wanted.contains(lesson.id) {
        guard case let .stage(stage) = lesson.activity else { continue }
        for solved in [false, true] {
            let report = try bench.rehearse(stage, solved: solved, width: 720)
            try write(report.image, to: "\(folder)/\(lesson.id)\(solved ? "_solved" : "_start").png")
            let flag = solved ? (report.isWon ? "ok  " : "FAIL") : (report.isWon ? "FAIL already won" : "open")
            print(flag, lesson.id, solved ? "solved" : "start", report.results.map { "\($0.result.isMet ? "+" : "-")\($0.goal.label): \($0.goal.metric.value(report.reading).map { String(format: "%.2f", $0) } ?? "nil")" }.joined(separator: " | "))
        }
    }
    exit(0)
}

// stageshot stills FOLDER [ID...]: develops every picture that belongs to a question, and the instants a photographer waits for.
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "stills" {
    let folder = CommandLine.arguments[2], wanted = Set(CommandLine.arguments.dropFirst(3))
    let bench = try StageBench(quality: .fine)
    for lesson in Curriculum.all where wanted.isEmpty || wanted.contains(lesson.id) {
        switch lesson.activity {
        case let .spot(spot):
            for (r, round) in spot.rounds.enumerated() {
                for (i, still) in round.stills.enumerated() { try write(bench.photograph(still, width: 640), to: "\(folder)/\(lesson.id)_\(r + 1)\(i + (round.first == nil ? 1 : 0)).png") }
            }
        case let .cue(cue) where ["hold", "shutter"].contains(cue.sound):
            for angle in cue.sound == "hold" ? [AutoCrew.Angle.closeA, .closeB] : [.closeA] {
                for moment in try bench.moments(cue, from: angle, width: 640) {
                    print(lesson.id, String(format: "%.2f s", moment.time))
                    try write(moment.image, to: "\(folder)/\(lesson.id)_\(angle.rawValue)_\(String(format: "%04.1f", moment.time)).png")
                }
            }
        default: continue
        }
    }
    exit(0)
}

// stageshot takes FOLDER [ID...]: plays the lessons that need a steady hand and photographs every second, and the walk
// that needs feet on every footfall.
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "takes" {
    let folder = CommandLine.arguments[2], wanted = Set(CommandLine.arguments.dropFirst(3))
    let bench = try StageBench(quality: .fine)
    for lesson in Curriculum.all where wanted.isEmpty || wanted.contains(lesson.id) {
        let moments: [StageBench.Moment]
        switch lesson.activity {
        case let .follow(follow): moments = try bench.take(follow, at: Array(stride(from: 0.05, to: 30, by: 1)), width: 640)
        case let .cue(cue): moments = try bench.walk(cue, width: 640)
        default: continue
        }
        for moment in moments {
            print(lesson.id, String(format: "%.1f s, presence %.3f", moment.time, moment.presence))
            try write(moment.image, to: "\(folder)/\(lesson.id)_\(String(format: "%04.1f", moment.time)).png")
        }
    }
    exit(0)
}

// stageshot film FOLDER [STORY...] [--look meadow]: lets the crew make each film and photographs every cut.
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "film" {
    let folder = CommandLine.arguments[2], wanted = Set(CommandLine.arguments.dropFirst(3).prefix { !$0.hasPrefix("--") })
    let bench = try StageBench(quality: .fine), rule = option("rule").flatMap(Rule.init)
    for story in Story.all where wanted.isEmpty || wanted.contains(story.id) {
        var film = try bench.film(story, rule: rule)
        // --look amber,moon: the same pictures on other prints. The last one stays.
        let looks = (option("look") ?? "").split(separator: ",").map(String.init)
        for look in looks.dropLast() {
            film.grade.look = look
            for (i, scene) in film.scenes.enumerated() {
                for (k, cut) in scene.cuts.enumerated() {
                    if let image = try bench.frame(film, at: film.start(ofScene: i) + cut.time - scene.range.lowerBound + 0.9, width: Int(option("width") ?? "") ?? 720) { try write(image, to: "\(folder)/film_\(scene.scene)_\(String(format: "%02d", k))_\(look).png") }
                }
            }
        }
        if let look = looks.last { film.grade.look = look }
        for (i, scene) in film.scenes.enumerated() {
            let e = scene.state.camera.exposure
            print(scene.scene, String(format: "%.1f s, T%.1f EI%.0f ND%.0f", scene.length, e.tStop, e.exposureIndex, e.neutralDensity))
            for (k, cut) in scene.cuts.enumerated() {
                let shot = scene.shot(cut.shot)!
                print(String(format: "  %5.1f %@ face %.1f ratio %.1f", cut.time, shot.name, shot.faceStops ?? .nan, shot.contrast ?? .nan))
                let time = film.start(ofScene: i) + cut.time - scene.range.lowerBound + 0.9
                if option("every") == nil, let image = try bench.frame(film, at: time, width: Int(option("width") ?? "") ?? 720) { try write(image, to: "\(folder)/film_\(scene.scene)_\(String(format: "%02d", k)).png") }
            }
        }
        // --every 1.5: a picture every so many seconds, named by the time on the stage.
        if let every = option("every").flatMap(Double.init) {
            for t in stride(from: 0.5, to: film.picturesLength, by: every) {
                guard case let .scene(index, stage, _, _) = film.moment(at: FilmProject.titleLength + t), film.card(at: FilmProject.titleLength + t) == nil, let image = try bench.frame(film, at: FilmProject.titleLength + t, width: Int(option("width") ?? "") ?? 480) else { continue }
                try write(image, to: "\(folder)/\(film.scenes[index].scene)_\(String(format: "%05.1f", stage)).jpg")
            }
        }
        let report = try bench.judge(film)
        print(story.title, report.score, report.stars, report.crafts.map { "\($0.name) \($0.score)" }.joined(separator: ", "))
        for r in report.reviews { print("  ", r.stars, r.paper, r.quote) }
    }
    exit(0)
}

// stageshot gear FOLDER [ITEM or ITEM/MODEL...] [--spread 1] [--turn 30] [--pitch 12] [--pick PART] [--writing "a|b"]: equipment on the turntable, whole
// and taken apart.
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "gear", CommandLine.arguments[2] == "list" {
    for (item, models) in EquipmentModel.shelves {
        for model in models {
            guard let made = EquipmentModel.find(item, model) else { print("no", item, model); continue }
            print("\(item)/\(model)", String(format: "%.2f m", made.high.y - made.low.y), made.parts.map(\.id).joined(separator: " "), "|", made.actions.map(\.id).joined(separator: " "))
        }
    }
    exit(0)
}
// stageshot catalogue FOLDER: one photograph of every model for the shelves of the rental house, <item>-<model>.jpg.
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "catalogue", let device = MTLCreateSystemDefaultDevice() {
    let folder = CommandLine.arguments[2], width = Int(option("width") ?? "") ?? 560
    let renderer = try StageRenderer(content: StageContent(device: device, folder: StageContent.locate()), quality: .master)
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    for (item, models) in EquipmentModel.shelves {
        for model in models {
            guard let room = Showroom(item, model) else { print("no", item, model); continue }
            var frame = StageFrame(state: room.state(aspect: .academy), poses: [:], time: 1)
            frame.exhibits = [room.exhibit]
            frame.hidesGear = true
            frame.isCut = true
            // Twice as large and then halved: fine edges stay fine.
            let height = Int((Double(width) / FrameAspect.academy.rawValue / 2).rounded()) * 2, large = try renderer.still(frame, width: width * 2, height: height * 2, samples: 1)
            guard let small = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { continue }
            small.interpolationQuality = .high
            small.draw(large, in: CGRect(x: 0, y: 0, width: width, height: height))
            if let image = small.makeImage() { try write(image, to: "\(folder)/\(item)-\(model).jpg") }
        }
    }
    exit(0)
}
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "gear", let device = MTLCreateSystemDefaultDevice() {
    let folder = CommandLine.arguments[2], wanted = Set(CommandLine.arguments.dropFirst(3).prefix { !$0.hasPrefix("--") })
    let renderer = try StageRenderer(content: StageContent(device: device, folder: StageContent.locate()), quality: .master)
    let spreads: [Float] = option("spread").flatMap(Float.init).map { [$0] } ?? [0, 1], width = Int(option("width") ?? "") ?? 960
    for (item, models) in EquipmentModel.shelves + (wanted.isEmpty ? [] : EquipmentModel.unlisted) {
        for model in models where wanted.isEmpty ? model == models[0] : wanted.contains(item) || wanted.contains("\(item)/\(model)") {
            for spread in spreads {
                guard var room = Showroom(item, model + (option("writing").map { "|" + $0 } ?? "")) else { print("no", item, model); continue }
                room.set(turn: (Float(option("turn") ?? "") ?? 0) * .pi / 180, spread: spread)
                for (id, _) in room.actions { if let amount = option(id).flatMap(Float.init) { room.exhibit.moves[id] = amount } }
                if option("on") != nil { room.light(1) }
                room.pitch = (Float(option("pitch") ?? "") ?? 12) * .pi / 180
                room.exhibit.picked = option("pick")
                var frame = StageFrame(state: room.state(), poses: [:], time: 1)
                frame.exhibits = [room.exhibit]
                frame.hidesGear = true
                frame.isCut = true
                let image = try renderer.still(frame, width: width, height: width * 9 / 16, samples: Int(option("samples") ?? "") ?? 1)
                try write(image, to: "\(folder)/\(item)-\(model)-\(spread > 0.5 ? "apart" : "whole").png")
            }
        }
    }
    exit(0)
}

guard CommandLine.arguments.count >= 3, let device = MTLCreateSystemDefaultDevice() else {
    print("usage: stageshot SHOT OUT.png [--width N] [--samples N] [--view NAME]\nshots: \(Shot.all.keys.sorted().joined(separator: ", ")), head.ACTOR")
    exit(2)
}
let content = StageContent(device: device, folder: StageContent.locate())
let name = CommandLine.arguments[1]
let folder = content.folder
let heightOfActor = { (id: String) -> Float? in
    (try? Data(contentsOf: folder.appending(path: "actors/\(id).json"))).flatMap { try? JSONDecoder().decode(ActorManifest.self, from: $0) }.map(\.height)
}
guard let shot = Shot.all[name]?() ?? Shot.headshot(name, height: heightOfActor) else {
    print("unknown shot; choose from \(Shot.all.keys.sorted().joined(separator: ", ")) or head.ACTOR")
    exit(2)
}

let renderer = try StageRenderer(content: content, quality: .master)
let troupe = try Troupe(content: content.folder, cast: shot.state.actors.map(\.cast))
let performance = shot.performance ?? .waiting(shot.state.actors, isFemale: { Shot.women.contains($0) })
let poses = troupe.poses(shot.state.actors, performance: performance, time: shot.time)
var frame = StageFrame(state: shot.state, poses: poses, time: shot.time)
frame.grade = shot.grade
frame.viewer = shot.viewer
if let name = option("view"), let view = Monitor.View.allCases.first(where: { name == "\($0)" }) { frame.monitor.view = view }
if let actor = shot.state.actors.first, let pose = poses[actor.id], let rig = troupe.rigs[actor.cast] {
    let face = rig.landmarks(pose)
    frame.meters = [MeterRequest(id: "face", position: face.nose + face.facing * 0.03, normal: face.facing)]
}
let width = Int(option("width") ?? "") ?? 1600
let aspect = (frame.viewer ?? shot.state.camera).aspect.rawValue
let image = try renderer.still(frame, width: width, height: Int((Double(width) / aspect / 2).rounded()) * 2, samples: Int(option("samples") ?? "") ?? 1)
try write(image, to: CommandLine.arguments[2])
for (id, m) in renderer.meters.sorted(by: { $0.key < $1.key }) {
    let stops = Exposure.stopsFromMiddleGrey(m.lux / .pi * Exposure.middleGrey * shot.state.camera.exposure.luminanceScale)
    print(id, String(format: "%.1f lux, grey card %+.2f stops", m.lux, stops), m.perLight.mapValues { ($0 * 10).rounded() / 10 })
}
print(String(format: "gpu %.1f ms", renderer.gpuTime * 1000))
