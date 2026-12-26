/// Where a film is while it plays. It follows the sound card gently, and it waits when the picture hangs: whoever has to
/// clap on a moment, or to hold focus through it, must have seen it coming.
public struct FilmClock: Sendable {
    /// Two looks further apart than this, and the picture stood still. The film then goes on this much later and no more.
    public static let patience = 0.4

    public private(set) var time = 0.0
    /// What the wall clock said when the film's time was zero.
    private var zero = 0.0
    private var looked = 0.0
    /// When the sound was last sent back because it ran ahead.
    private var recalled = -Double.infinity

    public init() {}

    public mutating func start(at time: Double, wall: Double) {
        self.time = time
        zero = wall - time
        looked = wall
    }

    /// Looks at the clock. `heard` is the moment that the sound card says it is playing, if it plays at all.
    /// True when the picture hung or the sound ran away from it: then the sound has to begin again at `time`.
    public mutating func look(wall: Double, heard: Double?) -> Bool {
        let gap = wall - looked
        looked = wall
        if gap > Self.patience {
            time += Self.patience
            zero = wall - time
            return true
        }
        var now = wall - zero
        if let heard {
            let off = heard - now
            if off > Self.patience {
                // Sent back once a second at most, so that a confused sound card can never hold up the film.
                if wall - recalled > 1 {
                    recalled = wall
                    time = max(0, now)
                    return true
                }
            } else {
                // The sound card reports in blocks, so follow it gently and jump only when far out.
                zero -= abs(off) > 0.12 ? off : off * 0.08
                now = wall - zero
            }
        }
        time = max(0, now)
        return false
    }
}
