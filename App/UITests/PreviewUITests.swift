import XCTest

/// Thumbnails, the inspector's gallery and Quick Look, on Beta's two images.
final class PreviewUITests: XCTestCase {
    private var app: XCUIApplication!

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["ARBOR_UI_TEST_FIXTURE"] = "1"
        app.launchArguments += ["-canvasLayout", "treeRight", "-canvasBackground", "dots"]
        app.launch()
        XCTAssertTrue(app.groups["panel.Root"].waitForExistence(timeout: 10))
    }

    @MainActor
    private func row(_ name: String, in panel: String) -> XCUIElement {
        app.tables["list.\(panel)"].staticTexts[name]
    }

    @MainActor
    private func quickLookWindow(_ name: String) -> XCUIElement {
        app.windows.matching(NSPredicate(format: "title CONTAINS %@", name)).firstMatch
    }

    @MainActor
    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testGalleryQuickLookAndThumbnails() {
        XCTAssertTrue(row("Beta", in: "Root").waitForExistence(timeout: 10))
        row("Beta", in: "Root").click()
        XCTAssertTrue(row("sunset.png", in: "Beta").waitForExistence(timeout: 5))
        row("sunset.png", in: "Beta").click()

        let tree = app.descendants(matching: .any)["gallery.tree.png"]
        XCTAssertTrue(tree.waitForExistence(timeout: 5), "the gallery shows the active folder's images")
        let windows = app.windows.count
        app.typeKey(" ", modifierFlags: [])
        let opened = quickLookWindow("sunset.png").waitForExistence(timeout: 5)
        if !opened {
            // Leaves evidence in the CI log: which windows are there, and their titles.
            print("windows before Space: \(windows)\n\(app.debugDescription)")
        }
        XCTAssertTrue(opened, "Space opens Quick Look")
        attachScreenshot("quick look")
        app.typeKey(" ", modifierFlags: [])
        let closed = NSPredicate(format: "exists == false")
        XCTAssertEqual(
            XCTWaiter.wait(for: [expectation(for: closed, evaluatedWith: quickLookWindow("sunset.png"))], timeout: 5),
            .completed, "Space closes it"
        )

        tree.click()
        app.typeKey("y", modifierFlags: .command)
        XCTAssertTrue(quickLookWindow("tree.png").waitForExistence(timeout: 5), "a gallery click selects the image")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])

        app.groups["panel.Beta"].segmentedControls.firstMatch.buttons.element(boundBy: 1).click()
        attachScreenshot("thumbnails and gallery")
    }
}
