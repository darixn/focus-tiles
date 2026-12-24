import XCTest
@testable import Core

final class SnappingTests: XCTestCase {
    private let wide = CGRect(x: 0, y: 30, width: 3000, height: 1200)
    private let window = CGRect(x: 100, y: 100, width: 800, height: 600)

    func testThirdsAndRepeatedHalves() {
        XCTAssertEqual(SnapAction.lastThird.frame(current: window, visible: wide),
                       CGRect(x: 2000, y: 30, width: 1000, height: 1200))
        let widths = (0..<4).map { SnapAction.leftHalf.frame(current: window, visible: wide, step: $0)!.width }
        XCTAssertEqual(widths, [1500, 2000, 1000, 1500])
    }

    func testThirdsStackOnAPortraitScreen() {
        let tall = CGRect(x: 0, y: 0, width: 1000, height: 1500)
        XCTAssertEqual(SnapAction.firstThird.frame(current: window, visible: tall),
                       CGRect(x: 0, y: 0, width: 1000, height: 500))
    }

    func testGapsAreEvenBetweenNeighbours() {
        let a = SnapAction.leftHalf.frame(current: window, visible: wide, gap: 10)!
        let b = SnapAction.rightHalf.frame(current: window, visible: wide, gap: 10)!
        XCTAssertEqual(a.minX, 10)
        XCTAssertEqual(b.minX - a.maxX, 10)
        XCTAssertEqual(wide.maxX - b.maxX, 10)
    }

    func testEveryGeometricActionStaysOnScreen() {
        let notGeometry: Set<SnapAction> = [.nextDisplay, .previousDisplay, .restore]
        for action in SnapAction.allCases {
            let frame = action.frame(current: window, visible: wide)
            if notGeometry.contains(action) {
                XCTAssertNil(frame, action.rawValue)
            } else {
                XCTAssertTrue(wide.insetBy(dx: -1, dy: -1).contains(frame!), action.rawValue)
            }
        }
    }

    func testDragZones() {
        let screen = CGRect(x: 0, y: 0, width: 3000, height: 1200)
        func zone(_ x: CGFloat, _ y: CGFloat, _ previous: SnapAction? = nil) -> SnapAction? {
            SnapZones.action(at: CGPoint(x: x, y: y), screen: screen, previous: previous)
        }
        XCTAssertEqual(zone(0, 600), .leftHalf)
        XCTAssertEqual(zone(2999, 100), .topHalf)
        XCTAssertEqual(zone(2999, 0), .topRight)
        XCTAssertEqual(zone(1500, 0), .maximize)
        XCTAssertEqual(zone(2500, 1199), .lastThird)
        XCTAssertEqual(zone(1500, 1199, .lastThird), .lastTwoThirds)
        XCTAssertEqual(zone(1500, 1199), .centerThird)
        XCTAssertNil(zone(1500, 600))
    }
}
