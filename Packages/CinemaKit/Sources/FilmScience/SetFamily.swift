public extension String {
    /// The set of the studio that a place resembles. Somebody's own location is called `alley~` and a key, so that it
    /// can sound like an alley and be walked in like one without anybody looking it up. A set in its studio is the set.
    var setFamily: String { String(prefix { $0 != "~" && $0 != "." }) }

    /// Whether somebody measured this set. The studio's own sets have no key.
    var isMeasuredSet: Bool { contains("~") }

    /// Whether there is no roof over it.
    var isOpenAirSet: Bool { ["alley", "desert", "yard", "roof", "florist", "premiere"].contains(setFamily) }
}
