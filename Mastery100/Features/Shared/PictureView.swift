import SwiftUI

/// A whole weapon, never cut off. Its dark background melts into the page. Its place is there before the picture is, so nothing moves.
struct WeaponPicture: View {
    let picture: Picture?
    var maxHeight: CGFloat = 170

    var body: some View {
        if let picture, picture.crop.count == 4, picture.crop[3] > 0 {
            PictureView(picture: picture, width: 430)
                .brightness(0.04)
                .contrast(1.18)
                .blendMode(.screen)
                .aspectRatio(CGFloat(picture.crop[2]) / CGFloat(picture.crop[3]), contentMode: .fit)
                .background { Color.page }
                .compositingGroup()
                .mask(fade(.vertical))
                .mask(fade(.horizontal))
                .frame(maxWidth: .infinity, maxHeight: maxHeight)
        }
    }

    private func fade(_ axis: Axis) -> some View {
        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12), .init(color: .black, location: 0.88), .init(color: .clear, location: 1)], startPoint: axis == .vertical ? .top : .leading, endPoint: axis == .vertical ? .bottom : .trailing)
    }
}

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
                // The place may have shown another weapon a moment ago.
                image = nil
                let loaded = try? await PictureStore.shared.load(picture, width: pixels)
                if !Task.isCancelled { withAnimation(.easeIn(duration: 0.2)) { image = loaded } }
            }
    }
}
