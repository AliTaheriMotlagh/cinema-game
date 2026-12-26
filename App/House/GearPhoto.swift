import ImageIO
import StageEngine
import StageModel
import StudioCore
import SwiftUI

/// A photograph from the catalogue of the rental house. All of them travel with the game, so a shelf is there at once.
struct GearPhoto: View {
    var item: String
    var model: String
    @State private var picture: CGImage?

    var body: some View {
        Color.clear.aspectRatio(FrameAspect.academy.rawValue, contentMode: .fit)
            .overlay { if let picture { Image(decorative: picture, scale: 1).resizable().scaledToFill().transition(.opacity) } }
            .background(Color(white: 0.055)).clipped()
            .task(id: "\(item)/\(model)") {
                let new = await Self.album.photo(item, model)
                withAnimation(.easeOut(duration: 0.18)) { picture = new }
            }
    }

    private static let album = Album()

    /// Opens the files away from the interface and keeps the last of them.
    private actor Album {
        private let folder = StageContent.locate().appending(path: "gear")
        private var kept: [String: CGImage] = [:]

        func photo(_ item: String, _ model: String) -> CGImage? {
            let name = model.isEmpty ? item : "\(item)-\(model)"
            if let picture = kept[name] { return picture }
            guard let source = CGImageSourceCreateWithURL(folder.appending(path: "\(name).jpg") as CFURL, nil),
                  let picture = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { return nil }
            if kept.count > 120 { kept.removeAll() }
            kept[name] = picture
            return picture
        }
    }
}
