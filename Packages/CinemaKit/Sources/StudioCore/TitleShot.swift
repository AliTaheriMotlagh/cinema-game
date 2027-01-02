import Foundation

/// The film that runs behind the first menu, and where on the glass it goes. Nobody reads over a face: the picture stands where the menu leaves
/// room, and what lies round it is the same set, so that the glass is full to its edges.
public enum TitleShot {
    /// The part of the glass that the picture has to fit into, from the upper left corner of the glass.
    /// - Parameters:
    ///   - top: How far down the words begin.
    ///   - width: How wide the words are at most.
    ///   - isMirrored: The words stand on the right, as in Persian.
    public static func room(in glass: CGSize, wordsFrom top: CGFloat, width: CGFloat, isMirrored: Bool) -> CGRect {
        // Standing in a hand: the picture is above the words, and its lower edge fades out behind the first of them.
        if glass.height > glass.width {
            let height = min(max(top, glass.height * 0.25) + glass.height * 0.05, glass.height)
            // A little way down, so that nobody in it has their head behind the buttons and the clock.
            return CGRect(x: 0, y: glass.height * 0.055, width: glass.width, height: height)
        }
        let isLow = width > glass.width * 0.6
        // A phone that lies has words all along its lower half. The heads of a picture are in its upper half, and there they stay in sight.
        let share = isLow ? 0.56 : 1 - width / glass.width, beside = glass.width * share
        return CGRect(x: isMirrored ? 0 : glass.width - beside, y: isLow ? -glass.height * 0.05 : 0, width: beside, height: glass.height * (isLow ? 0.78 : 1))
    }
}
