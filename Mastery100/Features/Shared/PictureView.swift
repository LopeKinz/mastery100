import SwiftUI

/// Part of an official picture. Without a connection, or while it loads, the place stays quiet: nothing jumps.
struct PictureView: View {
    let picture: Picture?
    /// In points; decides how large the part is decoded.
    var width: CGFloat = 400
    @State private var image: UIImage?
    @Environment(\.displayScale) private var scale

    var body: some View {
        Color.surface.opacity(image == nil ? 0.5 : 0)
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFill() } }
            .clipped()
            .accessibilityHidden(true)
            .task(id: picture) {
                guard let picture else { image = nil; return }
                let pixels = Int(width * scale)
                if let known = PictureStore.shared.cached(picture, width: pixels) { image = known; return }
                let loaded = try? await PictureStore.shared.load(picture, width: pixels)
                if !Task.isCancelled { withAnimation(.easeIn(duration: 0.2)) { image = loaded } }
            }
    }
}
