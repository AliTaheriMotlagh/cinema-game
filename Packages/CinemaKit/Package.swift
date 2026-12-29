// swift-tools-version: 6.2
import PackageDescription

/// CinemaKit holds everything that is not user interface.
///
///     Wording       the sentences of the game in English and Persian
///     FilmScience   optics, exposure, photometry, colour, composition: pure maths
///     StageModel    what is on the set: camera, lights, actors, performances: pure data
///     StageEngine   Metal renderer that photographs a StageModel scene
///     SoundLab      synthesis, mixing, loudness and speech timing
///     SystemCalls   what Swift cannot do itself: catch the exceptions of the sound system, and count the memory
///     StudioCore    the game: roles, lessons, scoring, film projects
///     StageBench    photographs lessons and scenes on a Mac, for tests and look development
///     stageshot     command-line tool that renders stills on a Mac, for look development and tests
let package = Package(
    name: "CinemaKit",
    platforms: [.iOS(.v17), .macOS(.v14), .tvOS(.v17), .visionOS(.v1)],
    products: [
        .library(name: "Wording", targets: ["Wording"]),
        .library(name: "FilmScience", targets: ["FilmScience"]),
        .library(name: "StageModel", targets: ["StageModel"]),
        .library(name: "StageEngine", targets: ["StageEngine"]),
        .library(name: "SoundLab", targets: ["SoundLab"]),
        .library(name: "SystemCalls", targets: ["SystemCalls"]),
        .library(name: "StudioCore", targets: ["StudioCore"]),
        .executable(name: "stageshot", targets: ["stageshot"]),
    ],
    targets: [
        .target(name: "Wording", resources: [.process("Resources")]),
        .target(name: "FilmScience", dependencies: ["Wording"]),
        .target(name: "StageModel", dependencies: ["FilmScience", "Wording"]),
        .target(name: "StageShared"),
        .target(
            name: "StageEngine",
            dependencies: ["FilmScience", "StageModel", "StageShared"],
            resources: [.copy("Shaders")]
        ),
        .target(name: "SoundLab", dependencies: ["FilmScience"]),
        .target(name: "SystemCalls", linkerSettings: [.linkedFramework("AVFAudio")]),
        .target(name: "StudioCore", dependencies: ["FilmScience", "StageModel", "SoundLab", "Wording"]),
        .target(name: "StageBench", dependencies: ["SoundLab", "StageEngine", "StudioCore"]),
        .executableTarget(name: "stageshot", dependencies: ["SoundLab", "StageBench", "StageEngine", "StudioCore"]),
        .testTarget(name: "WordingTests", dependencies: ["Wording"]),
        .testTarget(name: "FilmScienceTests", dependencies: ["FilmScience"]),
        .testTarget(name: "StageModelTests", dependencies: ["StageModel"]),
        .testTarget(name: "StageEngineTests", dependencies: ["StageBench", "StageEngine", "StudioCore"]),
        .testTarget(name: "SoundLabTests", dependencies: ["SoundLab"], exclude: ["speech.json"]),
        .testTarget(name: "StudioCoreTests", dependencies: ["SoundLab", "StageBench", "StageModel", "StudioCore", "Wording"]),
    ],
    swiftLanguageModes: [.v6]
)
