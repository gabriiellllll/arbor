import XCTest

final class LaunchUITests: XCTestCase {
    @MainActor
    func testLaunchShowsMainWindow() {
        // Like every UI test, on the fixture: no user data, and no server browsing, whose Local
        // Network prompt outlives the app and would cover the windows of later tests.
        let app = XCUIApplication()
        app.launchEnvironment["ARBOR_UI_TEST_FIXTURE"] = "1"
        app.launch()
        XCTAssertTrue(app.windows["main"].waitForExistence(timeout: 10))
    }
}
