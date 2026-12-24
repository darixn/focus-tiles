import Core
import SwiftUI

struct EditorView: View {
    private struct Tile: Identifiable {
        let id = UUID()
        var slot: WindowSlot
    }

    /// A screen shape to preview against. Positions are fractions, so only the shape differs.
    struct Shape: Hashable {
        var name: String
        var size: CGSize
    }

    private let shapes: [Shape]
    private let connected: Int
    private let save: ([WindowSlot]) -> Void
    private let cancel: () -> Void

    @State private var tiles: [Tile]
    @State private var selection: UUID?
    @State private var carried: UUID?
    @State private var display = 0
    @State private var shape: Shape
    /// The selected tile's frame when the current drag began.
    @State private var dragStart: FractionRect?

    init(windows: [WindowSlot], screens: [CGRect],
         save: @escaping ([WindowSlot]) -> Void, cancel: @escaping () -> Void) {
        var shapes = screens.enumerated().map {
            Shape(name: "Display \($0.offset + 1) (\(Int($0.element.width)) × \(Int($0.element.height)))",
                  size: $0.element.size)
        }
        shapes.append(Shape(name: "Laptop panel", size: CGSize(width: 1512, height: 944)))
        self.shapes = shapes
        self.connected = screens.count
        self.save = save
        self.cancel = cancel
        _tiles = State(initialValue: windows.map { Tile(slot: $0) })
        _shape = State(initialValue: shapes[0])
    }

    /// Connected monitors, plus any the saved windows refer to.
    private var displays: [Int] {
        Array(0..<max(connected, (tiles.map(\.slot.display).max() ?? 0) + 1))
    }
    private var visible: [Tile] { tiles.filter { $0.slot.display == display } }
    private var selected: Int? { tiles.firstIndex { $0.id == selection } }

    private var hasOverlap: Bool {
        visible.enumerated().contains { index, tile in
            visible.dropFirst(index + 1).contains { TileEditing.overlaps(tile.slot.frame, $0.slot.frame) }
        }
    }

    private var canvas: CGSize {
        let scale = min(960 / shape.size.width, 420 / shape.size.height)
        return CGSize(width: (shape.size.width * scale).rounded(), height: (shape.size.height * scale).rounded())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker("Preview on", selection: $shape) {
                    ForEach(shapes, id: \.self) { Text($0.name).tag($0) }
                }
                .frame(width: 340)
                if displays.count > 1 {
                    Picker("Tiles for", selection: $display) {
                        ForEach(displays, id: \.self) { Text("Display \($0 + 1)").tag($0) }
                    }
                    .frame(width: 200)
                }
                Spacer()
                addMenu
            }

            canvasView.frame(maxWidth: .infinity)

            HStack {
                Menu("Presets") {
                    ForEach(Preset.allCases, id: \.self) { preset in
                        Button(preset.rawValue) {
                            if let i = selected { tiles[i].slot.frame = preset.apply(to: tiles[i].slot.frame) }
                        }
                    }
                }
                .frame(width: 120)
                .disabled(selected == nil)
                if displays.count > 1 {
                    Menu("Move to") {
                        ForEach(displays.filter { $0 != display }, id: \.self) { other in
                            Button("Display \(other + 1)") {
                                if let i = selected {
                                    tiles[i].slot.display = other
                                    display = other
                                    // Keeps it selected when the display change below runs.
                                    carried = tiles[i].id
                                }
                            }
                        }
                    }
                    .frame(width: 110)
                    .disabled(selected == nil)
                }
                Button("Remove") {
                    tiles.removeAll { $0.id == selection }
                    selection = nil
                }
                .keyboardShortcut(.delete, modifiers: [])
                .disabled(selected == nil)
                Text(hasOverlap ? "Some tiles overlap." : "Hold ⌘ while dragging to turn off snapping.")
                    .font(.caption)
                    .foregroundStyle(hasOverlap ? .orange : .secondary)
                Spacer()
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button("Save") { save(tiles.map(\.slot)) }
                    .buttonStyle(.primaryPill)
                    .keyboardShortcut(.defaultAction)
                    .disabled(tiles.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 1000)
        .themed()
        .onChange(of: display) {
            selection = carried
            carried = nil
            // Preview with that monitor's shape.
            if display < connected { shape = shapes[display] }
        }
    }

    private var addMenu: some View {
        Menu("Add App") {
            ForEach(AppCatalog.running()) { app in
                Button(app.name) { add(app) }
            }
            Divider()
            Button("Other App…") {
                if let app = AppCatalog.choose() { add(app) }
            }
        }
        .frame(width: 140)
        .disabled(tiles.count >= ProfileValidator.maxWindows)
    }

    private func add(_ app: AppCatalog.App) {
        let order = (tiles.filter { $0.slot.bundleID == app.id }.map(\.slot.order).max() ?? -1) + 1
        let tile = Tile(slot: WindowSlot(bundleID: app.id, appName: app.name, order: order, display: display,
                                         frame: Preset.centerThird.apply(to: .init(x: 0, y: 0, width: 1, height: 1))))
        tiles.append(tile)
        selection = tile.id
    }

    // MARK: Canvas

    private var canvasView: some View {
        let size = canvas
        return ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(Theme.screen)
                .onTapGesture { selection = nil }
            ForEach(visible) { tile in
                tileView(tile, in: size)
                    .zIndex(tile.id == selection ? 1 : 0)
            }
            if let i = selected, tiles[i].slot.display == display {
                ForEach(handles, id: \.self) { edges in
                    handle(edges, for: tiles[i], in: size).zIndex(2)
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(name: "canvas")
        .overlay(Rectangle().strokeBorder(Color.primary.opacity(0.18), lineWidth: 2).allowsHitTesting(false))
    }

    private func points(_ f: FractionRect, _ size: CGSize) -> CGRect {
        CGRect(x: f.x * size.width, y: f.y * size.height, width: f.width * size.width, height: f.height * size.height)
    }

    private func tileView(_ tile: Tile, in size: CGSize) -> some View {
        let rect = points(tile.slot.frame, size)
        return TileFace(window: tile.slot, selected: tile.id == selection)
            .padding(1)
        .frame(width: rect.width, height: rect.height)
        .clipped()
        .contentShape(Rectangle())
        .position(x: rect.midX, y: rect.midY)
        .gesture(drag(tile.id, edges: [], in: size))
    }

    private var handles: [TileEditing.Edges] {
        [.left, .right, .top, .bottom, [.left, .top], [.right, .top], [.left, .bottom], [.right, .bottom]]
    }

    private func handle(_ edges: TileEditing.Edges, for tile: Tile, in size: CGSize) -> some View {
        let rect = points(tile.slot.frame, size)
        let x = edges.contains(.left) ? rect.minX : edges.contains(.right) ? rect.maxX : rect.midX
        let y = edges.contains(.top) ? rect.minY : edges.contains(.bottom) ? rect.maxY : rect.midY
        return Circle()
            .fill(.white)
            .overlay(Circle().stroke(Theme.accent, lineWidth: 1.5))
            .frame(width: 10, height: 10)
            .padding(3)
            .contentShape(Rectangle())
            .position(x: x, y: y)
            .gesture(drag(tile.id, edges: edges, in: size))
    }

    /// No edges means the whole tile is being moved.
    private func drag(_ id: UUID, edges: TileEditing.Edges, in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("canvas"))
            .onChanged { value in
                guard let i = tiles.firstIndex(where: { $0.id == id }) else { return }
                selection = id
                let start = dragStart ?? tiles[i].slot.frame
                dragStart = start
                // A click selects without nudging the tile onto a snap line.
                if value.translation == .zero { return }

                let free = NSEvent.modifierFlags.contains(.command)
                let snap = TileEditing.Snap(
                    others: visible.filter { $0.id != id }.map(\.slot.frame),
                    x: free ? nil : 8 / size.width, y: free ? nil : 8 / size.height)
                let dx = value.translation.width / size.width
                let dy = value.translation.height / size.height
                tiles[i].slot.frame = edges.isEmpty
                    ? TileEditing.move(start, dx: dx, dy: dy, snap: snap)
                    : TileEditing.resize(start, edges: edges, dx: dx, dy: dy, snap: snap)
            }
            .onEnded { _ in dragStart = nil }
    }
}
