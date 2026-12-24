import XCTest
@testable import Core

final class DesktopTests: XCTestCase {
    private func layout(_ name: String, _ apps: [String], hotkey: Hotkey? = nil) -> Layout {
        Layout(name: name, hotkey: hotkey, windows: apps.map {
            WindowSlot(bundleID: $0, appName: $0, order: 0, display: 0,
                       frame: FractionRect(x: 0, y: 0, width: 1, height: 1))
        })
    }

    func testHidesOnlyAppsFromOtherLayouts() {
        let comms = layout("Comms", ["chat", "mail", "browser"])
        let work = layout("Work", ["editor", "browser"])
        XCTAssertEqual(Visibility.bundleIDsToHide(selecting: work.id, in: [comms, work]), ["chat", "mail"])
        XCTAssertEqual(Visibility.bundleIDsToHide(selecting: comms.id, in: [comms, work]), ["editor"])
        XCTAssertEqual(Visibility.bundleIDsToHide(selecting: comms.id, in: [comms]), [])
        XCTAssertEqual(Visibility.bundleIDsToHide(selecting: UUID(), in: [comms, work]), [])
    }

    func testHotkeyNeedsCommandOrControl() {
        for modifiers in [[], ["shift"], ["option", "shift"], ["command", "command"], ["hyper"]] {
            let bad = layout("a", [], hotkey: Hotkey(keyCode: 18, modifiers: modifiers))
            XCTAssertThrowsError(try ProfileValidator.validate(Profile(layouts: [bad])), "\(modifiers)")
        }
        let good = layout("a", [], hotkey: Hotkey(keyCode: 18, modifiers: ["control", "option"]))
        XCTAssertNoThrow(try ProfileValidator.validate(Profile(layouts: [good])))
    }

    func testDuplicateHotkeysAreRejected() {
        let a = layout("a", [], hotkey: Hotkey(keyCode: 18, modifiers: ["control", "option"]))
        let b = layout("b", [], hotkey: Hotkey(keyCode: 18, modifiers: ["option", "control"]))
        XCTAssertThrowsError(try ProfileValidator.validate(Profile(layouts: [a, b])))
    }
}
