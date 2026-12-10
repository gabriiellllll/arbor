@testable import Arbor
import XCTest

@MainActor
final class GalleryModelTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("GalleryTests-\(UUID().uuidString)")
        for folder in ["A/Pictures.png", "B"] {
            try FileManager.default.createDirectory(
                at: root.appendingPathComponent(folder),
                withIntermediateDirectories: true
            )
        }
        for file in ["A/b10.jpg", "A/b2.png", "A/notes.txt", "A/.hidden.png", "B/c.heic"] {
            try Data().write(to: root.appendingPathComponent(file))
        }
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testListsTheVisibleImagesOfTheFolderInNameOrder() {
        let names = GalleryModel.images(in: root.appendingPathComponent("A")).map(\.lastPathComponent)
        XCTAssertEqual(names, ["b2.png", "b10.jpg"], "no folders, text files or hidden files")
    }

    func testPinnedFolderStaysWhileTheActiveFolderChanges() {
        let gallery = GalleryModel()
        gallery.activeFolder = root.appendingPathComponent("A")
        XCTAssertEqual(gallery.images.count, 2)
        gallery.togglePin()
        gallery.activeFolder = root.appendingPathComponent("B")
        XCTAssertEqual(gallery.shownFolder?.lastPathComponent, "A")
        XCTAssertEqual(gallery.images.count, 2)
        gallery.togglePin()
        XCTAssertEqual(gallery.images.map(\.lastPathComponent), ["c.heic"], "unpinned: back to the active folder")
    }
}
