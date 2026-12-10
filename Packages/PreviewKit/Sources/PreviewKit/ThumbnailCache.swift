import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import QuickLookThumbnailing
import UniformTypeIdentifiers

/// File thumbnails from Quick Look, kept on disk as PNG files named after the file's path,
/// size, modification date and the thumbnail size, so a changed file gets a new thumbnail.
public actor ThumbnailCache {
    /// Makes a thumbnail of a file, `size` in points, at `scale` pixels per point.
    public typealias Generator = @Sendable (URL, CGSize, CGFloat) async throws -> CGImage

    private let directory: URL
    private let generate: Generator
    private let memory = NSCache<NSString, CGImage>()

    public init(directory: URL, generate: @escaping Generator = ThumbnailCache.quickLook) {
        self.directory = directory
        self.generate = generate
        memory.countLimit = 500
    }

    // ponytail: two requests for the same file at once both generate it; dedupe in-flight work if it shows.
    /// The thumbnail of `url` fitting a `size`-point square, or nil when Quick Look has none
    /// (the file's icon then stands in).
    public func thumbnail(for url: URL, size: CGFloat, scale: CGFloat) async -> CGImage? {
        guard let key = Self.key(url, size: size, scale: scale) else { return nil }
        if let image = memory.object(forKey: key as NSString) {
            return image
        }
        let file = directory.appendingPathComponent(key + ".png")
        if let source = CGImageSourceCreateWithURL(file as CFURL, nil),
           let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        {
            memory.setObject(image, forKey: key as NSString)
            return image
        }
        guard let image = try? await generate(url, CGSize(width: size, height: size), scale) else { return nil }
        memory.setObject(image, forKey: key as NSString)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(destination, image, nil)
            CGImageDestinationFinalize(destination)
        }
        return image
    }

    /// Quick Look's own thumbnail of a file (not its icon).
    public static func quickLook(_ url: URL, _ size: CGSize, _ scale: CGFloat) async throws -> CGImage {
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: size,
            scale: scale,
            representationTypes: .thumbnail
        )
        return try await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage
    }

    /// Deletes the least recently written thumbnails until `folder` holds at most `bytes`.
    public static func trim(_ folder: URL, toBytes bytes: Int) {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
        let values = Dictionary(uniqueKeysWithValues: files.map { ($0, try? $0.resourceValues(forKeys: Set(keys))) })
        let oldestFirst = files.sorted {
            (values[$0]??.contentModificationDate ?? .distantPast) <
                (values[$1]??.contentModificationDate ?? .distantPast)
        }
        var total = files.reduce(0) { $0 + (values[$1]??.fileSize ?? 0) }
        for file in oldestFirst where total > bytes {
            try? FileManager.default.removeItem(at: file)
            total -= values[file]??.fileSize ?? 0
        }
    }

    private static func key(_ url: URL, size: CGFloat, scale: CGFloat) -> String? {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        var url = url
        url.removeAllCachedResourceValues() // a URL keeps the values it read first
        guard let values = try? url.resourceValues(forKeys: keys) else { return nil }
        let modified = values.contentModificationDate?.timeIntervalSinceReferenceDate ?? 0
        let text = "\(url.path)|\(values.fileSize ?? 0)|\(modified)|\(Int(size * scale))"
        return SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
