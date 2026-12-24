import XCTest
@testable import Core

final class WindowMatcherTests: XCTestCase {
    private let left = CGRect(x: 0, y: 0, width: 500, height: 800)
    private let right = CGRect(x: 500, y: 0, width: 500, height: 800)

    func testPositionBeatsListOrder() {
        let result = WindowMatcher.match(
            targets: [.init(order: 0, frame: left), .init(order: 1, frame: right)],
            candidates: [.init(order: 0, frame: right), .init(order: 1, frame: left)])
        XCTAssertEqual(result, [1, 0])
    }

    func testFewerWindowsThanSlots() {
        let result = WindowMatcher.match(
            targets: [.init(order: 0, frame: left), .init(order: 1, frame: right)],
            candidates: [.init(order: 0, frame: right)])
        XCTAssertEqual(result, [nil, 0])
    }

    func testExtraWindowsAreLeftAlone() {
        let result = WindowMatcher.match(
            targets: [.init(order: 0, frame: right)],
            candidates: [.init(order: 0, frame: left), .init(order: 1, frame: right)])
        XCTAssertEqual(result, [1])
    }

    func testManyWindowsStillMatchEveryTarget() {
        let windows = (0..<20).map { WindowMatcher.Candidate(order: $0, frame: left) }
        let result = WindowMatcher.match(
            targets: [.init(order: 0, frame: left), .init(order: 1, frame: left)], candidates: windows)
        XCTAssertEqual(result, [0, 1])
    }
}
