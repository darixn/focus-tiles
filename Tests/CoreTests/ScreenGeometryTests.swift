import XCTest
@testable import Core

final class ScreenGeometryTests: XCTestCase {
    func testFlipPrimaryScreenWithMenuBar() {
        // 5120x1440 with a 25 pt menu bar: AppKit's visible frame starts at y 0.
        let visible = CGRect(x: 0, y: 0, width: 5120, height: 1415)
        XCTAssertEqual(ScreenGeometry.flip(visible, primaryHeight: 1440),
                       CGRect(x: 0, y: 25, width: 5120, height: 1415))
    }

    func testFlipScreenAboveAndBelowPrimary() {
        let above = CGRect(x: 0, y: 1440, width: 1920, height: 1080)
        XCTAssertEqual(ScreenGeometry.flip(above, primaryHeight: 1440).minY, -1080)
        let below = CGRect(x: 0, y: -900, width: 1440, height: 900)
        XCTAssertEqual(ScreenGeometry.flip(below, primaryHeight: 1440).minY, 1440)
    }

    func testFlipIsItsOwnInverse() {
        let rect = CGRect(x: -300, y: 77, width: 640, height: 480)
        let twice = ScreenGeometry.flip(ScreenGeometry.flip(rect, primaryHeight: 1440), primaryHeight: 1440)
        XCTAssertEqual(twice, rect)
    }

    func testRightThirdRestoresOnALaptop() {
        let wide = CGRect(x: 0, y: 25, width: 5100, height: 1415)
        let window = CGRect(x: 3400, y: 25, width: 1700, height: 1415)
        let fraction = ScreenGeometry.fraction(of: window, in: wide)
        XCTAssertEqual(fraction.x, 2.0 / 3.0, accuracy: 1e-9)
        XCTAssertEqual(fraction.width, 1.0 / 3.0, accuracy: 1e-9)

        let laptop = CGRect(x: 0, y: 38, width: 1512, height: 944)
        XCTAssertEqual(ScreenGeometry.rect(for: fraction, in: laptop),
                       CGRect(x: 1008, y: 38, width: 504, height: 944))
    }

    func testAdjacentThirdsMeet() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 700)
        let thirds = (0..<3).map {
            ScreenGeometry.rect(for: FractionRect(x: Double($0) / 3, y: 0, width: 1.0 / 3, height: 1), in: screen)
        }
        XCTAssertEqual(thirds[0].maxX, thirds[1].minX)
        XCTAssertEqual(thirds[1].maxX, thirds[2].minX)
        XCTAssertEqual(thirds[2].maxX, 1000)
    }

    func testOffscreenWindowIsPulledInside() {
        let screen = CGRect(x: 0, y: 25, width: 1000, height: 700)
        let fraction = ScreenGeometry.fraction(of: CGRect(x: 900, y: -50, width: 500, height: 900), in: screen)
        XCTAssertEqual(fraction, FractionRect(x: 0.5, y: 0, width: 0.5, height: 1))
    }

    func testKeepOnScreen() {
        let screen = CGRect(x: 0, y: 25, width: 1000, height: 700)
        XCTAssertEqual(ScreenGeometry.keepOnScreen(CGRect(x: 800, y: 500, width: 400, height: 300), in: screen),
                       CGRect(x: 600, y: 425, width: 400, height: 300))
        XCTAssertEqual(ScreenGeometry.keepOnScreen(CGRect(x: 500, y: 25, width: 1200, height: 700), in: screen).minX, 0)
    }

    func testDisplayIndex() {
        let frames = [CGRect(x: 0, y: 0, width: 1000, height: 800), CGRect(x: 1000, y: 0, width: 1000, height: 800)]
        XCTAssertEqual(ScreenGeometry.displayIndex(of: CGRect(x: 900, y: 0, width: 400, height: 400), among: frames), 1)
        XCTAssertEqual(ScreenGeometry.displayIndex(of: CGRect(x: 5000, y: 0, width: 100, height: 100), among: frames), 0)
    }
}
