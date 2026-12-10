import XCTest

/// Merging same-name folders: Beta/Inner is pasted into Alpha, which has its own Inner.
final class MergeUITests: XCTestCase {
    private var app: XCUIApplication!

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["ARBOR_UI_TEST_FIXTURE"] = "1"
        app.launchArguments += ["-canvasLayout", "treeRight", "-canvasBackground", "dots"]
        app.launch()
        XCTAssertTrue(app.groups["panel.Root"].waitForExistence(timeout: 10))
        // Zoom out to 50 % so the panels fit on CI screens.
        for _ in 0 ..< 4 {
            app.typeKey("-", modifierFlags: .command)
        }
        let zoom = app.staticTexts["zoomLevel"]
        XCTAssertTrue(zoom.waitForExistence(timeout: 5))
        let halfSize = NSPredicate(format: "value CONTAINS '50'")
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: halfSize, evaluatedWith: zoom)], timeout: 5), .completed)
    }

    @MainActor
    private func row(_ name: String, in panel: String) -> XCUIElement {
        app.tables["list.\(panel)"].staticTexts[name]
    }

    /// The `beta.txt` rows shown by the open Inner panels (Beta's and, once opened, Alpha's).
    @MainActor
    private func waitForBetaFiles(_ count: Int) -> XCTWaiter.Result {
        let rows = app.tables.matching(identifier: "list.Inner").staticTexts
            .matching(NSPredicate(format: "value == 'beta.txt'"))
        let expected = expectation(for: NSPredicate(format: "count == \(count)"), evaluatedWith: rows)
        return XCTWaiter.wait(for: [expected], timeout: 5)
    }

    @MainActor
    func testPastingAFolderOntoItsNamesakeMergesThenUndo() {
        // Both branches open at once, so the canvas never has to scroll back to Root.
        XCTAssertTrue(row("Alpha", in: "Root").waitForExistence(timeout: 10))
        row("Alpha", in: "Root").click()
        XCUIElement.perform(withKeyModifiers: .command) { row("Beta", in: "Root").click() }
        XCTAssertTrue(row("Inner", in: "Beta").waitForExistence(timeout: 5))
        row("Inner", in: "Beta").click()
        app.typeKey("c", modifierFlags: .command)

        XCTAssertTrue(row("OnlyA", in: "Alpha").waitForExistence(timeout: 5))
        row("OnlyA", in: "Alpha").click()
        app.typeKey("v", modifierFlags: .command)

        // Scoped to the alert: the Touch Bar shows the same buttons.
        let merge = app.sheets.firstMatch.buttons["Merge…"]
        XCTAssertTrue(merge.waitForExistence(timeout: 5), "the conflict offers to merge folders")
        merge.click()
        let report = app.sheets.firstMatch
        XCTAssertTrue(report.staticTexts["Merge “Inner”"].waitForExistence(timeout: 5))
        let attachment = XCTAttachment(screenshot: app.windows["main"].screenshot())
        attachment.name = "merge report"
        attachment.lifetime = .keepAlways
        add(attachment)
        report.buttons["Merge"].click()

        row("Inner", in: "Alpha").click()
        XCTAssertEqual(waitForBetaFiles(2), .completed, "beta.txt is merged into Alpha/Inner")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertEqual(waitForBetaFiles(1), .completed, "undo removes the merged file")
    }
}
