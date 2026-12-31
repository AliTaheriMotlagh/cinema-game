import CoreText
import SwiftUI
import Wording

/// The faces the game is set in. English borrows them from the system: Futura for credits, DIN for gear, Courier for
/// scripts. Persian brings its own: Lalezar, drawn after the lettering of Iranian film posters, and Vazirmatn for
/// everything that has to be read.
nonisolated enum Typeface {
    case title, titleBold, prose, gear, label, script, scriptBold

    private static let futura = pick("Futura-Medium"), futuraBold = pick("Futura-Bold")
    private static let condensed = pick("DINCondensed-Bold"), alternate = pick("DINAlternate-Bold")
    private static let courier = pick("CourierNewPSMT", "Courier"), courierBold = pick("CourierNewPS-BoldMT", "Courier-Bold")

    private static func pick(_ names: String...) -> String? { names.first { PlatformFont(name: $0, size: 12) != nil } }

    /// Puts the Persian faces, which travel with the game, beside the ones of the system.
    static func register() {
        let files = ["Lalezar-Regular", "Vazirmatn-UI-Regular", "Vazirmatn-UI-SemiBold", "Vazirmatn-UI-Bold"].compactMap { Bundle.main.url(forResource: $0, withExtension: "ttf") }
        CTFontManagerRegisterFontURLs(files as CFArray, .process, true, nil)
    }

    /// What the cards of a silent film are set in: Persian as somebody wrote it by hand on glass, Latin in letters of the twenties.
    static func card(_ language: Language, _ size: CGFloat) -> CTFont {
        let face = language == .persian ? pick("NotoNastaliqUrdu", "Lalezar-Regular") : pick("Futura-Medium", "HelveticaNeue-Medium")
        return CTFontCreateWithName((face ?? "Helvetica-Bold") as CFString, size, nil)
    }

    /// The name of the face, or nil where a platform does not ship one.
    var name: String? {
        if Wording.language == .persian {
            return switch self {
            case .title, .titleBold: "Lalezar-Regular"
            case .gear: "Vazirmatn-UI-Bold"
            case .prose, .label, .scriptBold: "Vazirmatn-UI-SemiBold"
            case .script: "Vazirmatn-UI-Regular"
            }
        }
        return switch self {
        case .title, .prose: Self.futura
        case .titleBold: Self.futuraBold
        case .gear: Self.condensed
        case .label: Self.alternate
        case .script: Self.courier
        case .scriptBold: Self.courierBold
        }
    }

    /// Condensed Latin is small for its size. The Persian faces are drawn larger, and are set a little smaller to match.
    var measure: CGFloat {
        guard Wording.language == .persian else { return 1 }
        return switch self {
        case .title, .titleBold: 1.06
        case .gear: 0.78
        case .prose: 0.94
        case .label: 0.92
        case .script, .scriptBold: 0.94
        }
    }

    /// Letters may stand apart in Latin. In Persian they hold hands.
    static func tracking(_ width: CGFloat) -> CGFloat { Wording.language.isRightToLeft ? 0 : width }

    /// For drawing outside of a screen: posters, credits and film files.
    func fixed(_ size: CGFloat) -> CTFont { CTFontCreateWithName((name ?? "Helvetica-Bold") as CFString, size * measure, nil) }
}

extension Font {
    private static func face(_ face: Typeface, _ size: CGFloat, relativeTo style: TextStyle, or standIn: Font) -> Font {
        face.name.map { .custom($0, size: px(size) * face.measure, relativeTo: style) } ?? standIn
    }

    /// Credits and headings.
    static func title(_ size: CGFloat, heavy: Bool = false) -> Font {
        face(heavy ? .titleBold : .title, size, relativeTo: .title, or: .system(size: px(size), weight: heavy ? .bold : .medium))
    }

    /// Whole sentences that have to be read, however large. Lalezar is for a few words on a poster, and tires the eye in
    /// a paragraph.
    static func prose(_ size: CGFloat) -> Font { face(.prose, size, relativeTo: .title, or: .system(size: px(size), weight: .medium)) }

    /// Anything a crew would read off equipment.
    static func gear(_ size: CGFloat) -> Font { face(.gear, size, relativeTo: .body, or: .system(size: px(size * 0.92), weight: .bold).width(.condensed)) }
    static func label(_ size: CGFloat) -> Font { face(.label, size, relativeTo: .body, or: .system(size: px(size * 0.95), weight: .semibold)) }
    /// Script pages.
    static func script(_ size: CGFloat, bold: Bool = false) -> Font {
        face(bold ? .scriptBold : .script, size, relativeTo: .body, or: .system(size: px(size * 0.95), weight: bold ? .bold : .regular, design: .monospaced))
    }

    /// Lettering that belongs to a picture, sized by the picture and not by the reader.
    static func card(_ face: Typeface, _ size: CGFloat) -> Font { Font(face.fixed(size)) }

    /// Symbols, sized like the text beside them.
    static func symbol(_ size: CGFloat, _ weight: Weight = .regular) -> Font { .system(size: px(size), weight: weight) }
}
