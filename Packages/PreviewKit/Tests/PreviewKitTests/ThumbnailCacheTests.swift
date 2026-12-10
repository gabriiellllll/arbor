import CoreGraphics
import ImageIO
@testable import PreviewKit
import UniformTypeIdentifiers
import XCTest

final class ThumbnailCacheTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("PreviewKitTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// A generator that draws a solid image and counts its calls.
    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        var count: Int {
            lock.withLock { value }
        }

        func generate(_: URL, _ size: CGSize, _ scale: CGFloat) throws -> CGImage {
            lock.withLock { value += 1 }
            return try XCTUnwrap(ThumbnailCacheTests.image(
                width: Int(size.width * scale),
                height: Int(size.height * scale)
            ))
        }
    }

    static func image(width: Int, height: Int) -> CGImage? {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        context?.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context?.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context?.makeImage()
    }

    private func file(_ name: String, _ text: String = "x") throws -> URL {
        let url = root.appendingPathComponent(name)
        try Data(text.utf8).write(to: url)
        return url
    }

    private func cache(_ counter: Counter) -> ThumbnailCache {
        ThumbnailCache(directory: root.appendingPathComponent("cache")) { try counter.generate($0, $1, $2) }
    }

    func testSecondRequestComesFromTheCache() async throws {
        let counter = Counter()
        let url = try file("a.txt")
        let first = await cache(counter).thumbnail(for: url, size: 64, scale: 2)
        XCTAssertEqual(first?.width, 128)
        // A new cache on the same directory: the thumbnail comes from disk.
        let second = await cache(counter).thumbnail(for: url, size: 64, scale: 2)
        XCTAssertEqual(second?.width, 128)
        XCTAssertEqual(counter.count, 1)
    }

    func testChangedFileOrSizeGetsANewThumbnail() async throws {
        let counter = Counter()
        let thumbnails = cache(counter)
        let url = try file("a.txt")
        _ = await thumbnails.thumbnail(for: url, size: 64, scale: 1)
        _ = await thumbnails.thumbnail(for: url, size: 128, scale: 1)
        try Data("longer content".utf8).write(to: url)
        _ = await thumbnails.thumbnail(for: url, size: 64, scale: 1)
        XCTAssertEqual(counter.count, 3)
    }

    func testFailedGenerationGivesNil() async throws {
        let thumbnails = ThumbnailCache(directory: root.appendingPathComponent("cache")) { _, _, _ in
            throw CocoaError(.fileReadUnknown)
        }
        let thumbnail = try await thumbnails.thumbnail(for: file("a.txt"), size: 64, scale: 1)
        XCTAssertNil(thumbnail)
    }

    func testTrimRemovesTheOldestFilesFirst() async throws {
        let counter = Counter()
        let thumbnails = cache(counter)
        for name in ["old", "middle", "new"] {
            _ = try await thumbnails.thumbnail(for: file(name), size: 32, scale: 1)
        }
        let folder = root.appendingPathComponent("cache")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])
        XCTAssertEqual(files.count, 3)
        let each = try XCTUnwrap(files.first?.resourceValues(forKeys: [.fileSizeKey]).fileSize)
        for (index, url) in files.enumerated() {
            let date = Date(timeIntervalSinceNow: -Double(1000 - index))
            try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
        }
        ThumbnailCache.trim(folder, toBytes: each * 2)
        let left = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        XCTAssertEqual(Set(left), Set(files.dropFirst().map(\.lastPathComponent)))
    }

    func testQuickLookMakesAThumbnailOfAnImage() async throws {
        let url = root.appendingPathComponent("red.png")
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ))
        try CGImageDestinationAddImage(destination, XCTUnwrap(Self.image(width: 400, height: 200)), nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))

        let thumbnail = await ThumbnailCache(directory: root.appendingPathComponent("cache"))
            .thumbnail(for: url, size: 100, scale: 1)
        let image = try XCTUnwrap(thumbnail)
        XCTAssertLessThanOrEqual(max(image.width, image.height), 100)
    }
}
