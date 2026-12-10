import AppKit
import PreviewKit

/// The app's thumbnail cache, in the user's Caches folder.
enum Thumbnails {
    static let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent(Bundle.main.bundleIdentifier ?? "Arbor")
        .appendingPathComponent("Thumbnails")
    static let cache = ThumbnailCache(directory: directory)

    /// Keeps the cache under 500 MB, dropping the thumbnails written longest ago.
    static func trimInBackground() {
        Task.detached(priority: .background) { ThumbnailCache.trim(directory, toBytes: 500_000_000) }
    }

    /// The thumbnail of a file as an image `size` points wide at most, or nil (folders included).
    static func image(for url: URL, size: CGFloat, scale: CGFloat) async -> NSImage? {
        guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == false,
              let image = await cache.thumbnail(for: url, size: size, scale: scale) else { return nil }
        return NSImage(
            cgImage: image,
            size: NSSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
        )
    }
}
