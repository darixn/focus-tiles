import Core
import Foundation
import os

enum AppInfo {
    /// The display name comes from the bundle, so renaming only touches scripts/config.sh.
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Window Layouts"
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    static let bundleID = Bundle.main.bundleIdentifier ?? "com.dlog.windowlayouts"
}

extension Logger {
    // Never log window titles.
    static func app(_ category: String) -> Logger {
        Logger(subsystem: AppInfo.bundleID, category: category)
    }
}

/// SwiftUI also has a `Layout`; a local alias makes ours win.
typealias Layout = Core.Layout
