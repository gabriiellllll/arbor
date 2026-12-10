@testable import FileOpsKit
import XCTest

final class FolderMergeTests: XCTestCase {
    private var box: Sandbox!

    override func setUpWithError() throws {
        box = try Sandbox()
    }

    private func setDate(_ path: String, _ date: Date) throws {
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: box.url(path).path)
    }

    func testPlanSortsItemsIntoAddedIdenticalAndConflicts() throws {
        try box.file("in/Photos/new.jpg", "new")
        try box.file("in/Photos/same.jpg", "same")
        try box.file("in/Photos/edited.jpg", "edited later")
        try box.file("in/Photos/Trip/day1.jpg", "day1")
        try box.file("in/Photos/Only/x.jpg", "x")
        try box.file("out/Photos/same.jpg", "same")
        try box.file("out/Photos/edited.jpg", "first")
        try box.file("out/Photos/Trip/day2.jpg", "day2")
        try box.file("out/Photos/kept.jpg", "kept")

        let plan = FolderMerge.plan(merging: box.url("in/Photos"), into: box.url("out/Photos"))
        XCTAssertEqual(plan.added, ["new.jpg", "Only", "Trip/day1.jpg"])
        XCTAssertEqual(plan.identical, ["same.jpg"])
        XCTAssertEqual(plan.conflicts.map(\.path), ["edited.jpg"])
    }

    func testSameSizeDifferentContentIsAConflict() throws {
        try box.file("in/F/a.txt", "abc")
        try box.file("out/F/a.txt", "xyz")
        let plan = FolderMerge.plan(merging: box.url("in/F"), into: box.url("out/F"))
        XCTAssertEqual(plan.conflicts.map(\.path), ["a.txt"])
        XCTAssertEqual(plan.identical, [])
    }

    func testNewerFileWinsByDefault() throws {
        try box.file("in/F/old.txt", "incoming")
        try box.file("out/F/old.txt", "existing!")
        try box.file("in/F/fresh.txt", "incoming")
        try box.file("out/F/fresh.txt", "existing!")
        let past = Date(timeIntervalSinceNow: -3600)
        try setDate("in/F/old.txt", past)
        try setDate("out/F/fresh.txt", past)

        let plan = FolderMerge.plan(merging: box.url("in/F"), into: box.url("out/F"))
        let choices = Dictionary(uniqueKeysWithValues: plan.conflicts.map { ($0.path, $0.newerChoice) })
        XCTAssertEqual(choices, ["fresh.txt": .replace, "old.txt": .keepExisting])
    }

    func testFileAgainstFolderIsAConflict() throws {
        try box.file("in/F/thing", "file")
        try box.file("out/F/thing/inside.txt")
        let plan = FolderMerge.plan(merging: box.url("in/F"), into: box.url("out/F"))
        XCTAssertEqual(plan.conflicts.map(\.path), ["thing"])
        XCTAssertEqual(plan.added, [])
    }
}
