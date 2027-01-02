import Foundation
import StudioCore
import Wording

/// What the command line asked for. Only tests and screenshots use this.
///
///     -freshStart          a new player, whose files are thrown away
///     -vault NAME          a player of its own whose files stay, for tests that start the game twice
///     -openCareer          the crew list
///     -openClassics        the shelf of famous films
///     -openRole ID         one job
///     -openLesson ID       a lesson, and -walkOn to skip its brief
///     -openShift ROLE      a day in one job
///     -openHouse           the rental house
///     -openMenu CAMERA     the menu of s35, lf, hybrid or fast
///     -openFloor SCENE     the set of a scene to walk about on, and -walkOn to skip the call sheet
///     -openInside SCENE    walks into a scene of a real film, from its call sheet
///     -bot TASK            a machine plays that task on the set, such as set.act
///     -haste 3             the day on the set goes by three times as fast
///     -tape YES            everything that is heard is also written to a file, for measuring it
///     -openSets            the board with every set to walk about on
///     -openVoices          the dubbing room
///     -openVoice GAME      ear, word, lean, play or dub
///     -openItem ID         one thing in it, or -openBuild ID to put it together
///     -openRental GAME     a round of truck, missing or name
///     -openFilms           the list of films
///     -openFilm STORY      a new film, with -openJob JOB, -openDub or -openPremiere to go on from there
///     -openCameras         the camera test of that film
///     -ownPlan             the plan of the film that the game brings along as an example
///     -draftExport         exports small and fast
///     -language fa         speaks Persian, or en for English, whatever the device and the player say
///     -tour                walks through every kind of screen, and -fullTour through every lesson too
///     -cuttingTour         the title, the dubbing room, the board of a film, every page of the cutting room and the lessons about sound
///     -dayTour             plays the shooting days by itself
///     -ownTour             makes a film from an empty page to the plan for the real set
///     -houseTour           walks along the shelves of the rental house
///     -floorTour           plays a scene on the walkable set
///     -insideTour          walks about in scenes of real films and changes them
///     -titleTour          the first screen with every film behind it
///     -quietTour           turns the music of the first screen off and on again, and measures what is heard
///     -lying YES           any of these tours with the phone on its side, and with -standing YES upright
///     -heat 2              behaves as on a hot device: 0 is cool, 1 fair, 2 serious, 3 critical
///     -hush YES            plays every sound without a speaker, for tests at night
///     -log                 prints the frame rate, the recorded voices the loudness of mixes, and words that Persian lacks
///
/// macOS reads the command line in pairs and takes what is left over for a file to open, and then no window comes. So on
/// a Mac a switch in front of another one gets a value: -freshStart YES -openLesson op.closeup.
struct LaunchPlan {
    var startsFresh = false, opensEye = false, opensCareer = false, opensHouse = false, opensFilms = false, opensPremiere = false, skipsBrief = false, exportsDraft = false, logs = false, opensOwnPlan = false, opensCameras = false, isHushed = false, lies: Bool?, isTaped = false, opensDub = false, opensClassics = false
    var role: String?, lesson: String?, shift: String?, film: String?, cuts: String?, crossroads: String?, item: String?, assembly: String?
    var rental: RentalGame?
    var voice: VoiceGame?
    var menu: String?
    var floor: String?
    var inside: String?
    var bot: String?
    var haste: Float = 1
    var heat: ProcessInfo.ThermalState?
    var opensSets = false
    var opensVoices = false
    var tour: Tour.Kind?
    var job: FilmProject.Job?
    var vault: String?
    var language: Language?

    static let current = LaunchPlan(ProcessInfo.processInfo.arguments)

    init(_ arguments: [String]) {
        func value(_ flag: String) -> String? { arguments.firstIndex(of: flag).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil } }
        startsFresh = arguments.contains("-freshStart")
        opensCareer = arguments.contains("-openCareer")
        opensClassics = arguments.contains("-openClassics")
        opensEye = arguments.contains("-openEye")
        opensFilms = arguments.contains("-openFilms")
        opensPremiere = arguments.contains("-openPremiere")
        opensDub = arguments.contains("-openDub")
        skipsBrief = arguments.contains("-walkOn")
        exportsDraft = arguments.contains("-draftExport")
        opensCameras = arguments.contains("-openCameras")
        opensOwnPlan = arguments.contains("-ownPlan")
        isHushed = arguments.contains("-hush")
        isTaped = arguments.contains("-tape")
        lies = arguments.contains("-lying") ? true : arguments.contains("-standing") ? false : nil
        tour = Tour.Kind.allCases.first { arguments.contains("-" + $0.rawValue) }
        logs = tour != nil || arguments.contains("-log")
        opensHouse = arguments.contains("-openHouse")
        item = value("-openItem")
        assembly = value("-openBuild")
        rental = value("-openRental").flatMap(RentalGame.init)
        voice = value("-openVoice").flatMap(VoiceGame.init)
        menu = value("-openMenu")
        floor = value("-openFloor")
        inside = value("-openInside")
        bot = value("-bot")
        haste = value("-haste").flatMap(Float.init).map { min(8, max(0.25, $0)) } ?? 1
        heat = value("-heat").flatMap(Int.init).flatMap(ProcessInfo.ThermalState.init)
        opensSets = arguments.contains("-openSets")
        opensVoices = arguments.contains("-openVoices")
        role = value("-openRole")
        vault = value("-vault")
        lesson = value("-openLesson")
        shift = value("-openShift")
        film = value("-openFilm")
        cuts = value("-openCuts")
        crossroads = value("-openCrossroads")
        language = value("-language").flatMap(Language.init)
        job = value("-openJob").flatMap(FilmProject.Job.init)
    }

    /// Prints a line for whoever runs the tests.
    static func log(_ text: @autoclosure () -> String) { if current.logs { FileHandle.standardOutput.write(Data((text() + "\n").utf8)) } }

    /// Prints every English word that a player of the Persian game gets to see.
    static func watchWords() { if current.logs { Wording.whenMissing { FileHandle.standardOutput.write(Data("unsaid \($0)\n".utf8)) } } }

    var goesSomewhere: Bool { opensOwnPlan || opensCareer || opensClassics || opensEye || opensFilms || opensHouse || item != nil || assembly != nil || rental != nil || voice != nil || menu != nil || floor != nil || inside != nil || opensSets || opensVoices || role != nil || lesson != nil || shift != nil || film != nil || cuts != nil || crossroads != nil }
}
