import XCTest
@testable import Core

final class EditingTests: XCTestCase {
    private func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> FractionRect {
        FractionRect(x: x, y: y, width: w, height: h)
    }

    func testResizeSnapsToNeighbourSoTilesDoNotOverlap() {
        let top = rect(0.75, 0, 0.25, 0.572)
        let lower = rect(0.75, 0.6, 0.25, 0.4)
        let snap = TileEditing.Snap(others: [top], x: 0.02, y: 0.04)
        let result = TileEditing.resize(lower, edges: .top, dx: 0, dy: -0.04, snap: snap)
        XCTAssertEqual(result.y, 0.572, accuracy: 1e-9)
        XCTAssertEqual(result.y + result.height, 1, accuracy: 1e-9)
        XCTAssertFalse(TileEditing.overlaps(top, result))
    }

    func testMoveStaysOnScreenAndSnapsToThirds() {
        let tile = rect(0.1, 0, 1.0 / 3, 1)
        let off = TileEditing.Snap(others: [], x: nil, y: nil)
        XCTAssertEqual(TileEditing.move(tile, dx: 5, dy: 5, snap: off).x, 2.0 / 3, accuracy: 1e-9)
        let on = TileEditing.Snap(others: [], x: 0.02, y: 0.02)
        XCTAssertEqual(TileEditing.move(tile, dx: 0.224, dy: 0, snap: on).x, 1.0 / 3, accuracy: 1e-9)
    }

    func testResizeKeepsAMinimumSize() {
        let off = TileEditing.Snap(others: [], x: nil, y: nil)
        let result = TileEditing.resize(rect(0, 0, 0.5, 0.5), edges: [.right, .bottom], dx: -2, dy: -2, snap: off)
        XCTAssertEqual(result.width, TileEditing.minimumSize, accuracy: 1e-9)
        XCTAssertEqual(result.height, TileEditing.minimumSize, accuracy: 1e-9)
    }

    func testEveryPresetProducesAValidFrame() {
        for preset in Preset.allCases {
            XCTAssertTrue(ProfileValidator.isValidFrame(preset.apply(to: rect(0.7, 0.2, 0.3, 0.3))), preset.rawValue)
        }
    }

    func testMergeNeverOverwrites() throws {
        let hotkey = Hotkey(keyCode: 18, modifiers: ["control", "option"])
        let mine = Layout(name: "Comms", hotkey: hotkey, windows: [])
        let theirs = Layout(id: mine.id, name: "comms", hotkey: hotkey, windows: [])
        let result = ProfileMerge.adding([theirs], to: [mine])
        XCTAssertEqual(result.layouts.first, mine)
        XCTAssertEqual(result.layouts.map(\.name), ["Comms", "comms (2)"])
        XCTAssertNil(result.layouts[1].hotkey)
        XCTAssertEqual(result.droppedHotkeys, ["comms (2)"])
        XCTAssertNoThrow(try ProfileValidator.validate(Profile(layouts: result.layouts)))
    }

    func testLongNamesStayValidWhenRenamed() {
        let name = String(repeating: "a", count: ProfileValidator.maxNameLength)
        let renamed = ProfileMerge.uniqueName(name, among: [name])
        XCTAssertNotEqual(renamed, name)
        XCTAssertTrue(ProfileValidator.isValidName(renamed))
    }
}
