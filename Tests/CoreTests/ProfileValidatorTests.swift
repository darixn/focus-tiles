import XCTest
@testable import Core

final class ProfileValidatorTests: XCTestCase {
    private func json(version: String = "1", extraRoot: String = "", bundleID: String = "com.example.app",
                      x: String = "0.5", width: String = "0.5", extraWindow: String = "",
                      name: String = "Comms") -> Data {
        Data("""
        {"schemaVersion": \(version), \(extraRoot)
         "layouts": [{"id": "6F1C0E5A-1111-2222-3333-444455556666", "name": "\(name)", "hotkey": null,
           "windows": [{"bundleID": "\(bundleID)", "appName": "Example", "order": 0, "display": 0, \(extraWindow)
             "frame": {"x": \(x), "y": 0, "width": \(width), "height": 1}}]}]}
        """.utf8)
    }

    func testValidProfileRoundTrips() throws {
        let profile = try ProfileValidator.decode(json())
        XCTAssertEqual(profile.layouts.first?.name, "Comms")
        XCTAssertEqual(try ProfileValidator.decode(ProfileValidator.encode(profile)), profile)
    }

    func testRejections() {
        let bad: [String: Data] = [
            "newer version": json(version: "3"),
            "boolean version": json(version: "true"),
            "unknown root key": json(extraRoot: "\"extra\": 1,"),
            "path in a window": json(extraWindow: "\"path\": \"/tmp/x\","),
            "bundle ID with a path": json(bundleID: "../bin/sh"),
            "negative x": json(x: "-0.1"),
            "past the right edge": json(x: "0.8"),
            "zero width": json(width: "0"),
            "huge number": json(x: "1e400"),
            "string number": json(x: "\"0.5\""),
            "blank name": json(name: "  "),
            "control character in name": json(name: "a\\u0007"),
            "not JSON": Data("nope".utf8),
            "array root": Data("[]".utf8),
            "oversized": Data(repeating: 0x20, count: ProfileValidator.maxBytes + 1),
        ]
        for (label, data) in bad {
            XCTAssertThrowsError(try ProfileValidator.decode(data), label)
        }
    }

    func testEncodeRefusesInvalidProfile() {
        let slot = WindowSlot(bundleID: "a.b", appName: "A", order: 0, display: 0,
                              frame: FractionRect(x: .nan, y: 0, width: 1, height: 1))
        XCTAssertThrowsError(try ProfileValidator.encode(Profile(layouts: [Layout(name: "x", windows: [slot])])))
    }

    func testDuplicateLayoutIDs() {
        let layout = Layout(name: "x", windows: [])
        XCTAssertThrowsError(try ProfileValidator.validate(Profile(layouts: [layout, layout])))
    }
}
