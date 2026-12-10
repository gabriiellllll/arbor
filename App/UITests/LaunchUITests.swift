import XCTest

final class LaunchUITests: XCTestCase {
    @MainActor
    func testLaunchShowsMainWindow() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.windows["main"].waitForExistence(timeout: 10))

        // A real launch lists the SMB servers on the local network, so macOS asks for Local
        // Network access. Answer it: the prompt outlives the app and would cover later tests.
        let prompt = XCUIApplication(bundleIdentifier: "com.apple.UserNotificationCenter")
        let deny = prompt.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Don'")).firstMatch
        if deny.waitForExistence(timeout: 5) {
            deny.click()
        }
    }
}
