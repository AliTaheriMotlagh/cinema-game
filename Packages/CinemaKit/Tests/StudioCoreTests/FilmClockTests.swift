import StudioCore
import Testing

@Suite("The clock of a film that plays")
struct FilmClockTests {
    /// Looks sixty times a second from one wall time to another, with a sound card that runs at its own speed.
    private func play(_ clock: inout FilmClock, from start: Double, seconds: Double, sound: (Double) -> Double?) -> Int {
        var recalls = 0
        for i in 1 ... Int(seconds * 60) {
            let passed = Double(i) / 60
            if clock.look(wall: start + passed, heard: sound(passed)) { recalls += 1 }
        }
        return recalls
    }

    @Test("Follows a sound card that is a little slow, without a jump")
    func follows() {
        var clock = FilmClock(), last = 0.0
        clock.start(at: 0, wall: 50)
        for i in 1 ... 1200 {
            let passed = Double(i) / 60
            let hung = clock.look(wall: 50 + passed, heard: passed * 0.998)
            #expect(!hung)
            #expect(abs(clock.time - last - 1.0 / 60) < 0.004)
            last = clock.time
        }
        #expect(abs(clock.time - 20 * 0.998) < 0.02)
    }

    @Test("A picture that hangs for ten seconds does not swallow the scene")
    func hangs() {
        var clock = FilmClock()
        clock.start(at: 0, wall: 100)
        let first = clock.look(wall: 100.02, heard: 0.02)
        // The sound went on alone. It has to come back.
        let second = clock.look(wall: 110, heard: 10)
        #expect(!first && second)
        #expect(clock.time <= 0.02 + FilmClock.patience)
        let resumed = clock.time
        clock.start(at: resumed, wall: 110.1)
        let recalls = play(&clock, from: 110.1, seconds: 2) { resumed + $0 }
        #expect(recalls == 0)
        #expect(abs(clock.time - resumed - 2) < 0.02)
    }

    @Test("Even a picture every second brings the film to its end")
    func crawls() {
        var clock = FilmClock(), wall = 0.0
        clock.start(at: 0, wall: 0)
        while clock.time < 12, wall < 60 { wall += 1; _ = clock.look(wall: wall, heard: nil) }
        #expect(clock.time >= 12)
    }

    @Test("A sound that starts ahead of the picture is sent back, and a confused sound card cannot hold the film")
    func runsAway() {
        var clock = FilmClock()
        clock.start(at: 3, wall: 7)
        let isRecalled = clock.look(wall: 7.01, heard: 9)
        #expect(isRecalled)
        #expect(clock.time < 3.05)
        clock.start(at: clock.time, wall: 7.02)
        // It never does what it is told. The film goes on by the wall clock.
        let recalls = play(&clock, from: 7.02, seconds: 5) { 20 + $0 }
        #expect(recalls <= 5)
        #expect(clock.time > 7.8)
    }

    @Test("A sound that comes late is waited for")
    func late() {
        var clock = FilmClock()
        clock.start(at: 0, wall: 0)
        // Wireless headphones: nothing is heard for a quarter of a second.
        let recalls = play(&clock, from: 0, seconds: 3) { max(0, $0 - 0.25) }
        #expect(recalls == 0)
        #expect(abs(clock.time - 2.75) < 0.03)
    }
}
