import CoreGraphics
import Foundation
import ImageIO
import UIKit

/// Parts of Activision's own pictures. The app asks their publisher for the whole picture and shows the part the data
/// names; nothing of it is in the app or its data.
@MainActor
final class PictureStore {
    static let shared = PictureStore()

    /// The cut-out parts, ready to show.
    private let parts: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 60_000_000
        return cache
    }()
    /// One picture often holds eight camos: it is loaded and decoded once for all of them.
    private var sheets: [URL: Task<CGImage, Error>] = [:]

    func cached(_ picture: Picture, width: Int) -> UIImage? { parts.object(forKey: key(picture, width)) }

    /// `width` in pixels, so that a small row does not hold a large picture.
    func load(_ picture: Picture, width: Int) async throws -> UIImage {
        if let image = cached(picture, width: width) { return image }
        guard let url = Net.loadable(picture.url), picture.crop.count == 4 else { throw URLError(.badURL) }
        let sheet = sheets[url] ?? Task {
            let body = try await Net.data(from: url, limit: 12_000_000)
            return try await Task.detached(priority: .userInitiated) { try Self.decode(body) }.value
        }
        sheets[url] = sheet
        // The decoded sheet takes 8 MB: it stays only while its parts are being cut out.
        defer { sheets[url] = nil }
        let crop = CGRect(x: picture.crop[0], y: picture.crop[1], width: picture.crop[2], height: picture.crop[3])
        let whole = try await sheet.value
        let image = try await Task.detached(priority: .userInitiated) { try Self.cut(whole, to: crop, width: width) }.value
        parts.setObject(image, forKey: key(picture, width), cost: Int(image.size.width * image.size.height) * 4)
        return image
    }

    private func key(_ picture: Picture, _ width: Int) -> NSString { "\(picture.url) \(picture.crop) \(width)" as NSString }

    nonisolated private static func decode(_ body: Data) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(body as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { throw URLError(.cannotDecodeContentData) }
        return image
    }

    nonisolated private static func cut(_ image: CGImage, to crop: CGRect, width: Int) throws -> UIImage {
        // A crop that reaches past the edge is cut there; one that lies outside of it is a mistake in the data.
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        guard let part = image.cropping(to: crop.intersection(bounds)), part.width > 0, part.height > 0 else { throw URLError(.cannotDecodeContentData) }
        guard part.width > width else { return UIImage(cgImage: part) }
        let size = CGSize(width: width, height: max(1, part.height * width / part.width))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in UIImage(cgImage: part).draw(in: CGRect(origin: .zero, size: size)) }
    }
}
