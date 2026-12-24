import AppIntents
import Foundation

// Lets a macOS Focus choose a layout: System Settings > Focus > (a Focus) > Focus Filters.
//
// Keep this file self-contained (no other types from the app). scripts/build.sh compiles it
// on its own to extract the metadata macOS reads to list the filter.

/// Hands a request to the app, holding it if the app is still starting.
@MainActor
enum FocusRequest {
    static var handler: ((UUID) -> Void)? {
        didSet {
            if let pending { handler?(pending) }
            pending = nil
        }
    }
    private static var pending: UUID?

    static func send(_ id: UUID) {
        if let handler { handler(id) } else { pending = id }
    }
}

struct FocusLayout: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Layout"
    static var defaultQuery = FocusLayoutQuery()

    var id: String
    var name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct FocusLayoutQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [FocusLayout] {
        saved().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [FocusLayout] {
        saved()
    }

    /// Reads only ids and names. The app's storage layer does all writing.
    private func saved() -> [FocusLayout] {
        struct File: Decodable {
            struct Item: Decodable { let id: String; let name: String }
            let layouts: [Item]
        }
        let url = URL.applicationSupportDirectory
            .appending(path: Bundle.main.bundleIdentifier ?? "com.dlog.windowlayouts")
            .appending(path: "profile.json")
        guard let data = try? Data(contentsOf: url), data.count <= 1_000_000,
              let file = try? JSONDecoder().decode(File.self, from: data) else { return [] }
        return file.layouts.map { FocusLayout(id: $0.id, name: $0.name) }
    }
}

struct LayoutFocusFilter: SetFocusFilterIntent {
    static var title: LocalizedStringResource = "Switch window layout"
    static var description: IntentDescription? = IntentDescription("Applies a layout when this Focus turns on.")

    @Parameter(title: "Layout")
    var layout: FocusLayout?

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(layout?.name ?? "No layout")")
    }

    /// Also runs when the Focus turns off, with no layout, which changes nothing.
    func perform() async throws -> some IntentResult {
        if let id = layout.flatMap({ UUID(uuidString: $0.id) }) {
            await FocusRequest.send(id)
        }
        return .result()
    }
}
