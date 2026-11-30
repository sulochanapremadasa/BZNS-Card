//
//  CardImageStore.swift
//  BZNS Card
//

import UIKit
import ImageIO

/// Stores card images as protected JPEG files in Application Support and
/// serves downsampled thumbnails from an in-memory cache.
nonisolated final class CardImageStore: @unchecked Sendable {
    static let shared = CardImageStore()

    private let directory: URL
    private let thumbnailCache = NSCache<NSString, UIImage>()

    private init() {
        directory = URL.applicationSupportDirectory.appending(path: "Cards", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        thumbnailCache.countLimit = 200
    }

    enum StoreError: Error { case encodingFailed }

    func url(for fileName: String) -> URL {
        directory.appending(path: fileName)
    }

    /// Writes the image and returns its new file name.
    func save(_ image: UIImage) throws -> String {
        let fileName = UUID().uuidString + ".jpg"
        guard let data = image.jpegData(compressionQuality: 0.9) else { throw StoreError.encodingFailed }
        try data.write(to: url(for: fileName), options: [.atomic, .completeFileProtection])
        return fileName
    }

    func delete(_ fileName: String?) {
        guard let fileName, !fileName.isEmpty else { return }
        try? FileManager.default.removeItem(at: url(for: fileName))
        thumbnailCache.removeObject(forKey: fileName as NSString)
    }

    func fullImage(named fileName: String) -> UIImage? {
        UIImage(contentsOfFile: url(for: fileName).path)
    }

    /// Decodes a downsampled image straight from disk (never the full bitmap).
    func thumbnail(named fileName: String, maxPixelSize: Int = 900) -> UIImage? {
        let key = "\(fileName)#\(maxPixelSize)" as NSString
        if let cached = thumbnailCache.object(forKey: key) { return cached }

        guard let source = CGImageSourceCreateWithURL(url(for: fileName) as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let image = UIImage(cgImage: cgImage)
        thumbnailCache.setObject(image, forKey: key)
        return image
    }

    @concurrent func loadThumbnail(named fileName: String, maxPixelSize: Int = 900) async -> UIImage? {
        thumbnail(named: fileName, maxPixelSize: maxPixelSize)
    }

    @concurrent func loadFullImage(named fileName: String) async -> UIImage? {
        fullImage(named: fileName)
    }
}

nonisolated extension UIImage {
    /// Redraws the image so its pixel data is upright (`imageOrientation == .up`).
    func normalizedUp(maxDimension: CGFloat? = nil) -> UIImage {
        var targetSize = size
        if let maxDimension, max(size.width, size.height) > maxDimension {
            let scale = maxDimension / max(size.width, size.height)
            targetSize = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        } else if imageOrientation == .up, cgImage != nil {
            return self
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    /// Rotates the image by 90° clockwise.
    func rotatedClockwise() -> UIImage {
        let upright = normalizedUp()
        let newSize = CGSize(width: upright.size.height, height: upright.size.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = upright.scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: newSize, format: format).image { context in
            let cg = context.cgContext
            cg.translateBy(x: newSize.width / 2, y: newSize.height / 2)
            cg.rotate(by: .pi / 2)
            upright.draw(in: CGRect(
                x: -upright.size.width / 2, y: -upright.size.height / 2,
                width: upright.size.width, height: upright.size.height
            ))
        }
    }

    var isPortraitShaped: Bool { size.height > size.width }
}
