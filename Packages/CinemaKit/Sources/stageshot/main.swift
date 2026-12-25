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
    let url = URL(fileURLWithPath: path) as CFURL
    guard let file = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(file, image, nil)
    guard CGImageDestinationFinalize(file) else { throw CocoaError(.fileWriteUnknown) }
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

// stageshot film FOLDER [STORY...]: lets the crew make each film and photographs every cut.
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "film" {
    let folder = CommandLine.arguments[2], wanted = Set(CommandLine.arguments.dropFirst(3))
    let bench = try StageBench(quality: .fine)
    for story in Story.all where wanted.isEmpty || wanted.contains(story.id) {
        let film = try bench.film(story)
        for (i, scene) in film.scenes.enumerated() {
            let e = scene.state.camera.exposure
            print(scene.scene, String(format: "%.1f s, T%.1f EI%.0f ND%.0f", scene.length, e.tStop, e.exposureIndex, e.neutralDensity))
            for (k, cut) in scene.cuts.enumerated() {
                let shot = scene.shot(cut.shot)!
                print(String(format: "  %5.1f %@ face %.1f ratio %.1f", cut.time, shot.name, shot.faceStops ?? .nan, shot.contrast ?? .nan))
                let time = film.start(ofScene: i) + cut.time - scene.range.lowerBound + 0.9
                if let image = try bench.frame(film, at: time, width: 720) { try write(image, to: "\(folder)/film_\(scene.scene)_\(String(format: "%02d", k)).png") }
            }
        }
        let report = try bench.judge(film)
        print(story.title, report.score, report.stars, report.crafts.map { "\($0.name) \($0.score)" }.joined(separator: ", "))
        for r in report.reviews { print("  ", r.stars, r.paper, r.quote) }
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
