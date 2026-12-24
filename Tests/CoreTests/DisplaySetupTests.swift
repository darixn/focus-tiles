import XCTest
@testable import Core

final class DisplaySetupTests: XCTestCase {
    func testKeyIgnoresOrderAndTellsSetupsApart() {
        let wide = CGSize(width: 5120, height: 1440), laptop = CGSize(width: 1512, height: 982)
        XCTAssertEqual(DisplaySetup.key(for: [wide, laptop]), DisplaySetup.key(for: [laptop, wide]))
        XCTAssertNotEqual(DisplaySetup.key(for: [laptop]), DisplaySetup.key(for: [wide, laptop]))
        XCTAssertEqual(DisplaySetup.label(for: DisplaySetup.key(for: [wide, laptop])), "1512 × 982 and 5120 × 1440")
    }
}
