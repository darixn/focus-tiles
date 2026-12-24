import Core
import Foundation
import os

/// The only code that touches the profile file.
struct LayoutStore {
    let url: URL
    private let log = Logger.app("store")

    init() {
        url = URL.applicationSupportDirectory
            .appending(path: AppInfo.bundleID, directoryHint: .isDirectory)
            .appending(path: "profile.json")
    }

    struct LoadResult {
        var profile: Profile
        var warning: String?
        /// False when saving could destroy a file we failed to read.
        var canSave: Bool
    }

    func load() -> LoadResult {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return LoadResult(profile: Profile(), warning: nil, canSave: true)
        }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            log.error("Could not read the profile: \(error.localizedDescription, privacy: .public)")
            return LoadResult(profile: Profile(), warning: "The layouts file can't be read. Saving is off.",
                              canSave: false)
        }
        do {
            let profile = try ProfileValidator.decode(data)
            keepVersionOneCopy(data)
            return LoadResult(profile: profile, warning: nil, canSave: true)
        } catch {
            log.error("Invalid profile: \(String(describing: error), privacy: .public)")
            // Keep the rejected file under another name instead of overwriting it.
            let backup = url.deletingLastPathComponent()
                .appending(path: "profile.rejected-\(Int(Date().timeIntervalSince1970)).json")
            do {
                try FileManager.default.moveItem(at: url, to: backup)
                return LoadResult(profile: Profile(),
                                  warning: "The layouts file was invalid. It was kept as \(backup.lastPathComponent).",
                                  canSave: true)
            } catch {
                return LoadResult(profile: Profile(), warning: "The layouts file is invalid. Saving is off.",
                                  canSave: false)
            }
        }
    }

    /// The next save writes the newer format, so keep the old file for an older build.
    private func keepVersionOneCopy(_ data: Data) {
        let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let copy = url.deletingLastPathComponent().appending(path: "profile.v1.json")
        guard root?["schemaVersion"] as? Int == 1, !FileManager.default.fileExists(atPath: copy.path) else { return }
        try? data.write(to: copy, options: .atomic)
    }

    /// Reads a file someone sent. Stops at the size limit instead of loading all of it.
    static func readUntrusted(_ url: URL) throws -> Profile {
        guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw ValidationError("That is not a regular file.")
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: ProfileValidator.maxBytes + 1) ?? Data()
        return try ProfileValidator.decode(data)
    }

    /// Keeps a copy of the current file before something replaces all of it.
    func backUp() throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let backup = url.deletingLastPathComponent().appending(path: "profile.before-import.json")
        try? FileManager.default.removeItem(at: backup)
        try FileManager.default.copyItem(at: url, to: backup)
    }

    func save(_ profile: Profile) throws {
        let data = try ProfileValidator.encode(profile)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
