@testable import CanvasKit
import XCTest

final class SpaceGestureTests: XCTestCase {
    func testPressAndReleaseWithoutPanningIsATap() {
        var gesture = SpaceGesture()
        gesture.keyDown(at: CGPoint(x: 10, y: 20))
        gesture.keyDown(at: CGPoint(x: 10, y: 20)) // key repeat while held
        XCTAssertTrue(gesture.keyUp(at: CGPoint(x: 10, y: 20)))
    }

    func testPanningWhileHeldIsNotATap() {
        var gesture = SpaceGesture()
        gesture.keyDown(at: .zero)
        XCTAssertFalse(gesture.keyUp(at: CGPoint(x: 0, y: 40)))
    }

    func testReleaseWithoutPressIsNotATap() {
        var gesture = SpaceGesture()
        XCTAssertFalse(gesture.keyUp(at: .zero))
        gesture.keyDown(at: .zero)
        XCTAssertTrue(gesture.keyUp(at: .zero))
        XCTAssertFalse(gesture.keyUp(at: .zero), "each press taps once")
    }
}
