import FilmScience
import Foundation
import simd
import StageModel
import StudioCore
import Testing
import Wording

/// A film that somebody brought along, from the first word to the list of what will go wrong.
struct OwnFilmTests {
    private static let folder = URL(filePath: #filePath).resolvingSymlinksInPath().deletingLastPathComponent().appending(path: "../../../../Content/sets").standardized

    private static func store(_ set: String) throws -> BuiltSet {
        try BuiltSet(
            manifest: JSONDecoder().decode(SetManifest.self, from: Data(contentsOf: folder.appending(path: "\(set).json"))), data: Data(contentsOf: folder.appending(path: "\(set).bin"), options: .mappedIfSafe)
        )
    }

    private static func manifest(_ set: String, _ places: [Location] = []) -> SetManifest? {
        if let place = places.first(where: { $0.id == set }) { return try? SetBuilder.build(place, store: store).manifest }
        return try? store(set).manifest
    }

    /// Two scenes, one of them in a real flat.
    private static func script() -> Story {
        var story = Story.blank(title: "Kitchen")
        story.logline = "A cook tells the truth for one evening."
        story.parts = ["a": "Nour, the cook", "b": "Amir"]
        let flat = Location.room(named: "Nour's kitchen")
        story.keep(flat)
        story.scenes[0].move(to: manifest(flat.id, [flat])!)
        story.scenes[0].place = "Kitchen"
        story.scenes[0].beats = [.init(part: "a", kind: .line("You knew it was salt."), emotion: .determined), .init(part: "b", kind: .line("I knew it was dinner."), emotion: .amused), .init(part: "a", kind: .walk("window"), emotion: .sad)]
        var street = story.nextScene()
        street.move(to: manifest("alley")!)
        street.hour = 23
        street.mood = .night
        street.beats = [.init(part: "b", kind: .line("Come back in."), emotion: .determined)]
        story.scenes.append(street)
        return story
    }

    @Test func `A blank script can be staged at once`() {
        let story = Story.blank(title: "Untitled")
        #expect(story.isOwn && story.scenes.count == 1 && story.scenes[0].isBlank)
        let film = FilmProject(story: story) { Self.manifest($0) }
        #expect(film.isOwn && film.scenes.count == 1 && film.scenes[0].state.actors.count == 2)
    }

    @Test func `The example can be filmed as it is, in both languages`() throws {
        for language in [Language.english, .persian] {
            try Wording.$rehearsed.withValue(language) {
                let story = Story.example(), places = story.locations ?? [], flat = try #require(places.first)
                #expect(!story.isEmpty && Story.blank(title: "").isEmpty && places.count == 1)
                let film = FilmProject(story: story) { Self.manifest($0, places) }
                for scene in film.scenes {
                    let manifest = try #require(Self.manifest(scene.state.set, places)), marks = Set(manifest.marks.map(\.id))
                    #expect(marks.isSuperset(of: scene.script.marks.values))
                    for beat in scene.script.beats { if case let .walk(mark) = beat.kind { #expect(marks.contains(mark)) } }
                }
                // The evening sun comes in through the window.
                #expect(try flat.sunlit(through: #require(flat.openings.first { !$0.isDoor })).contains { $0.contains(17) })
                #expect(story.isPersian == (language == .persian))
            }
        }
    }

    @Test func `Rewriting a line keeps the light, and moving a scene starts it again`() throws {
        var story = Self.script()
        let places = story.locations ?? []
        var film = FilmProject(story: story) { Self.manifest($0, places) }
        #expect(film.scenes.map(\.state.set) == story.scenes.map(\.set))
        film.scenes[0].state.lights = [FilmLight(id: "mine", name: "Mine", fixture: "book", position: SIMD3(0, 2, 1), target: .zero, kelvin: 3200)]
        film.scenes[0].isLitByPlayer = true
        story.scenes[0].beats[0].kind = .line("You knew it was sugar.")
        film.rewrite(story) { Self.manifest($0, places) }
        #expect(film.scenes[0].state.lights.map(\.id) == ["mine"])
        #expect(film.scenes[0].script.beats[0].kind == .line("You knew it was sugar."))
        try story.scenes[0].move(to: #require(Self.manifest("office")))
        film.rewrite(story) { Self.manifest($0, places) }
        #expect(film.scenes[0].state.set == "office" && film.scenes[0].state.lights.isEmpty)
    }

    @Test func `Moving a mark on the floor plan moves the actor, and the lamps stay`() throws {
        var story = Self.script()
        var film = FilmProject(story: story) { [places = story.locations ?? []] in Self.manifest($0, places) }
        film.scenes[0].state.lights = [FilmLight(id: "mine", name: "Mine", fixture: "book", position: SIMD3(0, 2, 1), target: .zero, kelvin: 3200)]
        film.scenes[0].isLitByPlayer = true
        var flat = try #require(story.locations?.first)
        let mark = try #require(story.scenes[0].marks["a"]), k = try #require(flat.marks.firstIndex { $0.id == mark })
        flat.marks[k].position = SIMD3(1.2, 0, 1.1)
        // Concrete sounds different, so the name of the set changes, and the scene follows it.
        flat.ground = .concrete
        story.keep(flat)
        #expect(story.scenes[0].set == flat.id && story.scenes[0].set.setFamily == "stage")
        film.rewrite(story) { [places = story.locations ?? []] in Self.manifest($0, places) }
        #expect(film.scenes[0].state.set == flat.id)
        #expect(try simd_distance(#require(film.scenes[0].state.actor("a")).position, SIMD3(1.2, 0, 1.1)) < 0.01)
        #expect(film.scenes[0].state.lights.map(\.id) == ["mine"])
    }

    @Test func `A measured room is filmed by the light of its windows`() throws {
        var flat = Location.room(named: "Flat"), page = Story.blank(title: "Light").scenes[0]
        func camera() throws -> CameraState {
            let manifest = try #require(Self.manifest(flat.id, [flat]))
            page.set = flat.id
            return AutoCrew.stock(for: page, manifest: manifest)
        }
        page.hour = 11
        page.mood = .day
        let small = try camera()
        flat.openings[0].width = 2.8
        flat.openings[0].height = 2
        let big = try camera()
        #expect(big.exposure.neutralDensity > small.exposure.neutralDensity)
        page.mood = .warm
        #expect(try camera().whiteBalance > big.whiteBalance)
        // At night, or without a window, it is the lamps that count.
        page.hour = 22
        #expect(try camera().whiteBalance < 4000)
        flat.pieces.append(.init(prop: "clock", x: 1, z: 1))
        #expect(flat.id.setFamily == "living")
        #expect(try camera().whiteBalance < 4000 && camera().exposure.neutralDensity == 0)
        page.hour = 11
        flat.openings.removeAll { !$0.isDoor }
        #expect(try camera().whiteBalance < 4000)
    }

    @Test func `On the set everybody goes by the name they have in the story`() throws {
        let story = Self.script(), film = FilmProject(story: story) { Self.manifest($0, story.locations ?? []) }
        #expect(film.names(in: film.scenes[0]) == ["a": "Nour", "b": "Amir"])
    }

    @Test func `Dropping a location sends its scenes to the stage`() throws {
        var story = Self.script()
        let flat = try #require(story.locations?.first)
        try story.drop(flat, for: #require(Self.manifest("stage")))
        #expect(story.locations?.isEmpty == true && story.scenes[0].set == "stage")
        #expect(Set(story.scenes[0].marks.values).isSubset(of: ["a", "b", "c", "deep"]))
    }

    @Test func `People come and go without leaving loose ends`() {
        var story = Self.script()
        story.addPerson()
        #expect(story.parts.count == 3 && Set((story.faces ?? [:]).values).count == 3)
        story.scenes[1].cast("a", as: "c", on: ["lamp", "mouth"])
        story.removePerson("a")
        for page in story.scenes { #expect(page.people.allSatisfy { story.parts[$0] != nil }) }
        story.removePerson("b")
        story.removePerson("c")
        #expect(story.parts.count == 1)
        for page in story.scenes {
            #expect(page.marks.count == 1 && page.eyes == "a" && !page.beats.isEmpty)
            #expect(page.beats.allSatisfy { $0.part == "a" })
        }
    }

    @Test func `An own film survives a night on the shelf`() throws {
        var story = Self.script()
        story.kit = Kit()
        story.kit?.lenses = [35, 50]
        let places = story.locations ?? []
        let film = FilmProject(story: story) { Self.manifest($0, places) }
        let back = try JSONDecoder().decode(FilmProject.self, from: JSONEncoder().encode(film))
        #expect(back.own == film.own && back.scenes == film.scenes)
    }

    // MARK: The sun

    @Test func `The sun comes in where it can`() throws {
        var flat = Location.room(named: "Flat")
        flat.openings = [.init(isDoor: false, wall: .back)]
        // Look south through the back window, and the sun is there at noon. Look north, and in Tehran it never is in winter.
        flat.day = 355
        flat.facing = 180
        #expect(flat.sunlit().contains { $0.contains(12) })
        flat.facing = 0
        #expect(flat.sunlit().isEmpty)
        // East in the morning, west in the evening.
        flat.facing = 90
        #expect(flat.sunlit().contains { $0.contains(9) } && !flat.sunlit().contains { $0.contains(15) })
        flat.facing = 270
        #expect(!flat.sunlit().contains { $0.contains(9) } && flat.sunlit().contains { $0.contains(15) })
        let winter = try #require(flat.daylight)
        flat.day = 172
        let summer = try #require(flat.daylight)
        #expect(winter.upperBound - winter.lowerBound < 10.2 && summer.upperBound - summer.lowerBound > 14)
    }

    // MARK: The kit

    @Test func `A lens that is not in the bag is replaced by the nearest one that is`() {
        var kit = Kit()
        #expect(kit.substitute(for: 85) == nil)
        kit.lenses = [24, 35, 50]
        #expect(kit.substitute(for: 85) == 50 && kit.substitute(for: 50) == nil && kit.substitute(for: 27) == 24)
    }

    @Test func `Few hands take longer`() {
        #expect(Kit.pace(crew: nil, needed: 10) == 1 && Kit.pace(crew: 12, needed: 10) == 1)
        #expect(Kit.pace(crew: 4, needed: 10) > 1.5 && Kit.pace(crew: 1, needed: 10) == 2.2)
    }
}
