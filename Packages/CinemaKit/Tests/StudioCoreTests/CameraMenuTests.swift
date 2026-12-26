import StudioCore
import Testing

@Suite("Camera menus") struct CameraMenuTests {
    /// Everything that somebody with much time could try, one goal after the other.
    private func solve(_ task: MenuTask, _ setup: CameraSetup) -> CameraSetup? {
        var known: Set<CameraSetup> = [setup], front = [setup]
        for _ in 0 ... task.goals.count + 1 {
            if let done = front.first(where: task.isDone) { return done }
            var next: [CameraSetup] = []
            for setup in front {
                for setting in Set(task.goals.map(\.setting) + [.rate, .size, .codec]) where setup.menu.settings.contains(setting) {
                    for pick in setup.menu.values(setting).indices {
                        var tried = setup
                        tried.set(setting, pick)
                        if known.insert(tried).inserted { next.append(tried) }
                    }
                }
                if next.count > 60000 { break }
            }
            front = next.sorted { a, b in task.goals.count { $0.isMet(a) } > task.goals.count { $0.isMet(b) } }.prefix(400).map(\.self)
        }
        return front.first(where: task.isDone)
    }

    @Test(arguments: CameraMenu.all) func `Every task can be done with the lines this camera has, and is not done already`(menu: CameraMenu) {
        let tasks = MenuTask.all(for: menu)
        #expect(tasks.count >= 5, "\(menu.id) has only \(tasks.count)")
        for task in tasks {
            let start = task.setup(menu)
            #expect(!task.isDone(start), "\(task.id) on \(menu.id) is done before it begins")
            #expect(solve(task, start) != nil, "\(task.id) on \(menu.id) cannot be done")
        }
        #expect(Set(menu.settings).count == menu.settings.count)
        for setting in menu.settings { #expect(menu.values(setting).count >= 2) }
    }

    @Test(arguments: CameraMenu.all) func `The camera gives way where it has to, and says so`(menu: CameraMenu) {
        var setup = CameraSetup(menu)
        #expect(setup.rate == 24 && setup.project == 24 && setup.gaveWay == nil && setup.changes == 0)
        setup.set(.rate, menu.values(.rate).count - 1)
        #expect(setup.slowness >= 4)
        let small = setup.width
        setup.set(.size, 0)
        #expect(setup.gaveWay == .rate && setup.width > small && setup.rate < 2000)
        setup.set(.rate, 0)
        setup.set(.project, 1)
        #expect(setup.rate == 25 && setup.project == 25)
    }

    @Test func `Fifty hertz stand still at 172.8 degrees`() {
        var setup = CameraSetup(.named("s35"))
        #expect(setup.flicker(mains: 50) > 0.02)
        setup.set(.shutter, 3)
        #expect(setup.angle == 172.8 && setup.flicker(mains: 50) < 0.001)
    }

    @Test func `Everything has its price on the card`() {
        var setup = CameraSetup(.named("s35"))
        let usual = setup.minutes
        #expect((20 ... 120).contains(usual), "\(usual) minutes")
        setup.set(.codec, 0)
        #expect(setup.minutes < usual)
        setup.set(.codec, 2)
        #expect(setup.minutes > usual * 3)
    }

    @Test func `A day has five tasks, and clean work counts`() {
        for menu in CameraMenu.all {
            for seed in 0 ..< 20 { #expect(Set(MenuTask.day(menu, seed: seed)).count == 5) }
            #expect(MenuTask.day(menu, seed: 4) == MenuTask.day(menu, seed: 4))
        }
        #expect(MenuTask.score(misses: 0, helps: 0, changes: 3, goals: 2) == 100)
        #expect(MenuTask.score(misses: 2, helps: 1, changes: 3, goals: 2) < Scoring.pass)
        #expect(MenuTask.score(misses: 9, helps: 9, changes: 99, goals: 1) == 0)
    }
}
