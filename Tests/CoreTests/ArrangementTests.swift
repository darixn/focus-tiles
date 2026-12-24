import XCTest
@testable import Core

final class ArrangementTests: XCTestCase {
    private func slot(_ id: String, display: Int = 0) -> WindowSlot {
        WindowSlot(bundleID: id, appName: id, order: 0, display: display,
                   frame: FractionRect(x: 0, y: 0, width: 1, height: 1))
    }

    func testSetupArrangementWinsAndOtherSetupsFallBack() throws {
        var layout = Layout(name: "Main", windows: [slot("a"), slot("b")])
        layout.setArrangement([slot("a")], for: "1512x982")
        XCTAssertEqual(layout.windows(for: "1512x982").map(\.bundleID), ["a"])
        XCTAssertEqual(layout.windows(for: "5120x1440").map(\.bundleID), ["a", "b"])
        XCTAssertEqual(Visibility.bundleIDsToHide(selecting: layout.id, in: [layout], setup: "1512x982"), ["b"])

        let data = try ProfileValidator.encode(Profile(layouts: [layout]))
        XCTAssertEqual(try ProfileValidator.decode(data).layouts, [layout])

        layout.setArrangement(nil, for: "1512x982")
        XCTAssertNil(layout.arrangements)
    }

    func testVersionOneStillLoadsButCannotCarryArrangements() throws {
        func json(_ extra: String) -> Data {
            Data("""
            {"schemaVersion": 1, "layouts": [
              {"id": "6F1C0E5A-1111-2222-3333-444455556666", "name": "Main", "windows": []\(extra)}]}
            """.utf8)
        }
        XCTAssertEqual(try ProfileValidator.decode(json("")).schemaVersion, 2)
        XCTAssertThrowsError(try ProfileValidator.decode(json(", \"arrangements\": []")))
    }

    func testBadArrangementsAreRejected() {
        for setup in ["", "laptop", "1512x982+", "../x", "1x1\n2x2"] {
            let layout = Layout(name: "m", windows: [], arrangements: [Arrangement(setup: setup, windows: [])])
            XCTAssertThrowsError(try ProfileValidator.validate(Profile(layouts: [layout])), setup)
        }
        let twice = Arrangement(setup: "1x1", windows: [])
        XCTAssertThrowsError(try ProfileValidator.validate(
            Profile(layouts: [Layout(name: "m", windows: [], arrangements: [twice, twice])])))
        let badWindow = Arrangement(setup: "1x1", windows: [slot("../sh")])
        XCTAssertThrowsError(try ProfileValidator.validate(
            Profile(layouts: [Layout(name: "m", windows: [], arrangements: [badWindow])])))
    }
}
