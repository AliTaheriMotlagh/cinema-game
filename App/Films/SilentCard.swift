import CoreText
import StudioCore
import SwiftUI
import Wording

/// A card of a silent film: white letters on black, over the whole picture, for as long as it stood there in the cinema. On
/// the screen and in the exported file it is set with the same numbers.
nonisolated enum CardLayout {
    /// Width of the text, as a share of the height of the picture. It has to fit into the old, nearly square frame.
    static let width = 1.14

    /// Letters get smaller when there is more to read.
    static func size(_ words: String) -> CGFloat { min(82, max(46, 82 * (44 / CGFloat(max(words.count, 1))).squareRoot())) }
}

struct SilentCard: View {
    var card: TitleCard
    /// A 1080th of the height of the picture.
    var unit: CGFloat

    var body: some View {
        ZStack {
            // A little wider than the picture, so that no line of it is left at the edge.
            Color.black.padding(-1)
            VStack(spacing: 40 * unit) {
                Text(card.words).font(Font(Typeface.card(card.language, CardLayout.size(card.words) * unit)))
                    .environment(\.layoutDirection, card.language.isRightToLeft ? .rightToLeft : .leftToRight)
                if let meaning = card.meaning { Text(meaning).font(.card(.label, 38 * unit)).opacity(0.72) }
            }
            .multilineTextAlignment(.center).foregroundStyle(.white).frame(width: CardLayout.width * 1080 * unit)
        }
    }
}

extension TitleCards {
    /// The same card in a video frame.
    func draw(_ card: TitleCard, on context: CGContext) {
        let unit = CGFloat(height) / 1080, wide = CardLayout.width * 1080 * unit
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        func set(_ text: String, _ font: CTFont, _ language: Language, _ alpha: CGFloat) -> (CTFramesetter, CGSize) {
            var align = CTTextAlignment.center, way = language.isRightToLeft ? CTWritingDirection.rightToLeft : .leftToRight
            let style = withUnsafePointer(to: &align) { align in
                withUnsafePointer(to: &way) { way in
                    CTParagraphStyleCreate([
                        CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: align),
                        CTParagraphStyleSetting(spec: .baseWritingDirection, valueSize: MemoryLayout<CTWritingDirection>.size, value: way),
                    ], 2)
                }
            }
            let string = CFAttributedStringCreate(nil, text as CFString, [
                kCTFontAttributeName: font, kCTParagraphStyleAttributeName: style, kCTForegroundColorAttributeName: CGColor(red: 1, green: 1, blue: 1, alpha: alpha),
            ] as CFDictionary)!
            let setter = CTFramesetterCreateWithAttributedString(string)
            return (setter, CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(), nil, CGSize(width: wide, height: .greatestFiniteMagnitude), nil))
        }
        var blocks = [set(card.words, Typeface.card(card.language, CardLayout.size(card.words) * unit), card.language, 1)]
        if let meaning = card.meaning { blocks.append(set(meaning, Typeface.label.fixed(38 * unit), Wording.language, 0.72)) }
        let gap = 40 * unit, tall = blocks.map { $0.1.height.rounded(.up) + 2 }.reduce(0, +) + gap * CGFloat(blocks.count - 1)
        var top = (CGFloat(height) + tall) / 2
        for (setter, size) in blocks {
            let h = size.height.rounded(.up) + 2
            let path = CGPath(rect: CGRect(x: (CGFloat(width) - wide) / 2, y: top - h, width: wide, height: h), transform: nil)
            CTFrameDraw(CTFramesetterCreateFrame(setter, CFRange(), path, nil), context)
            top -= h + gap
        }
    }
}
