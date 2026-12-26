import CoreGraphics
import CoreText
import Foundation
import Metal

/// What stands on the small display of an instrument: a stop, a charge, two bars, a time code. Only figures, so it is right in every language.
enum Readout {
    private static let side = 256

    static func texture(on device: MTLDevice) -> MTLTexture? {
        let description = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: side, height: side, mipmapped: true)
        description.usage = .shaderRead
        #if os(macOS)
        description.storageMode = device.hasUnifiedMemory ? .shared : .managed
        #endif
        guard let texture = device.makeTexture(descriptor: description) else { return nil }
        // Every size is drawn by itself: a display across the room keeps its bars.
        for level in 0 ..< texture.mipmapLevelCount {
            let size = max(side >> level, 1)
            guard let context = CGContext(
                data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            context.scaleBy(x: CGFloat(size) / CGFloat(side), y: CGFloat(size) / CGFloat(side))
            draw(in: context)
            guard let data = context.data else { return nil }
            texture.replace(region: MTLRegionMake2D(0, 0, size, size), mipmapLevel: level, withBytes: data, bytesPerRow: size * 4)
        }
        return texture
    }

    private static func draw(in context: CGContext) {
        func fill(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ rect: CGRect) {
            context.setFillColor(CGColor(srgbRed: r, green: g, blue: b, alpha: 1))
            context.fill(rect)
        }
        func write(_ text: String, _ size: CGFloat, at point: CGPoint, _ grey: CGFloat = 0.95) {
            let font = CTFontCreateUIFontForLanguage(.userFixedPitch, size, nil) ?? CTFontCreateWithName("Menlo-Bold" as CFString, size, nil)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(srgbRed: grey, green: grey, blue: grey, alpha: 1),
            ]))
            context.textPosition = point
            CTLineDraw(line, context)
        }
        fill(0.035, 0.045, 0.06, CGRect(x: 0, y: 0, width: 256, height: 256))
        // The upper half, which a low display shows alone.
        write("2.8", 104, at: CGPoint(x: 14, y: 158))
        for i in 0 ..< 4 { fill(0.3, i < 3 ? 0.85 : 0.2, i < 3 ? 0.45 : 0.25, CGRect(x: 214, y: 146 + 23 * i, width: 26, height: 17)) }
        // The lower half: two bars like those of a recorder, and the time code.
        for (row, lit) in [16, 13].enumerated() {
            for i in 0 ..< 20 {
                let isLit = i < lit, isHot = i > 16, isWarm = i > 12
                fill(isLit ? (isWarm ? 0.95 : 0.2) : 0.1, isLit ? (isHot ? 0.2 : 0.8) : 0.12, isLit ? 0.25 : 0.14, CGRect(x: 14 + 11.5 * CGFloat(i), y: 92 - 24 * CGFloat(row), width: 8.5, height: 16))
            }
        }
        write("10:24:08:12", 34, at: CGPoint(x: 14, y: 22), 0.75)
    }
}
