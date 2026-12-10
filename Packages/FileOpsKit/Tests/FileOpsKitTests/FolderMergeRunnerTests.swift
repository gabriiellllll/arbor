@testable import FileOpsKit
import XCTest

final class FolderMergeRunnerTests: XCTestCase {
    private var box: Sandbox!

    override func setUpWithError() throws {
        box = try Sandbox()
        try box.file("in/Photos/new.jpg", "new")
        try box.file("in/Photos/same.jpg", "same")
        try box.file("in/Photos/a.jpg", "incoming a")
        try box.file("in/Photos/b.jpg", "incoming b")
        try box.file("in/Photos/c.jpg", "incoming c")
        try box.file("in/Photos/Trip/day1.jpg", "day1")
        try box.file("out/Photos/same.jpg", "same")
        try box.file("out/Photos/a.jpg", "existing a")
        try box.file("out/Photos/b.jpg", "existing b")
        try box.file("out/Photos/c.jpg", "existing c")
        try box.file("out/Photos/Trip/day2.jpg", "day2")
    }

    private let choices: [String: MergeChoice] = ["a.jpg": .replace, "b.jpg": .keepExisting, "c.jpg": .keepBoth]

    private func names(_ folder: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: box.url(folder).path).sorted()
    }

    func testCopyMergeFollowsTheChoicesAndUndoRestoresTheDestination() throws {
        let operation = FileOperation(kind: .copy(into: box.url("out")), sources: [box.url("in/Photos")])
        let result = box.run(operation, decision: .merge(choices))
        XCTAssertEqual(result.outcome, .finished)
        XCTAssertEqual(try names("out/Photos"), ["Trip", "a.jpg", "b.jpg", "c 2.jpg", "c.jpg", "new.jpg", "same.jpg"])
        XCTAssertEqual(try names("out/Photos/Trip"), ["day1.jpg", "day2.jpg"])
        XCTAssertEqual(box.read("out/Photos/a.jpg"), "incoming a")
        XCTAssertEqual(box.read("out/Photos/b.jpg"), "existing b")
        XCTAssertEqual(box.read("out/Photos/c 2.jpg"), "incoming c")
        XCTAssertEqual(try names("in/Photos").count, 6, "copying leaves the source as it was")

        XCTAssertEqual(try box.run(XCTUnwrap(FileOperation.undoing(result))).outcome, .finished)
        XCTAssertEqual(try names("out/Photos"), ["Trip", "a.jpg", "b.jpg", "c.jpg", "same.jpg"])
        XCTAssertEqual(box.read("out/Photos/a.jpg"), "existing a")
        XCTAssertEqual(try names("out/Photos/Trip"), ["day2.jpg"])
    }

    func testMoveMergeEmptiesAndTrashesTheSourceThenUndoPutsEverythingBack() throws {
        let all: [String: MergeChoice] = ["a.jpg": .replace, "b.jpg": .replace, "c.jpg": .keepBoth]
        let operation = FileOperation(kind: .move(into: box.url("out")), sources: [box.url("in/Photos")])
        let result = box.run(operation, decision: .merge(all))
        XCTAssertEqual(result.outcome, .finished)
        XCTAssertFalse(box.exists("in/Photos"), "the emptied source folder goes to the trash")
        XCTAssertEqual(box.read("out/Photos/b.jpg"), "incoming b")
        XCTAssertEqual(box.read("out/Photos/Trip/day1.jpg"), "day1")

        XCTAssertEqual(try box.run(XCTUnwrap(FileOperation.undoing(result))).outcome, .finished)
        XCTAssertEqual(try names("in/Photos"), ["Trip", "a.jpg", "b.jpg", "c.jpg", "new.jpg", "same.jpg"])
        XCTAssertEqual(box.read("in/Photos/b.jpg"), "incoming b")
        XCTAssertEqual(try names("out/Photos"), ["Trip", "a.jpg", "b.jpg", "c.jpg", "same.jpg"])
        XCTAssertEqual(box.read("out/Photos/b.jpg"), "existing b")
    }

    func testMoveMergeKeepsTheSourceWhenItemsStay() throws {
        let operation = FileOperation(kind: .move(into: box.url("out")), sources: [box.url("in/Photos")])
        let result = box.run(operation, decision: .merge(choices))
        XCTAssertEqual(result.outcome, .finished)
        XCTAssertEqual(try names("in/Photos"), ["Trip", "b.jpg"], "kept-existing items stay; identical ones go")
        XCTAssertEqual(result.skipped, [box.url("in/Photos/b.jpg")])
    }
}
