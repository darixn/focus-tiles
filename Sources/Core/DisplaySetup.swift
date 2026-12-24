import CoreGraphics

/// Names an arrangement of displays by their sizes, so that docking and undocking can be told apart.
public enum DisplaySetup {
    /// The same displays give the same key, whichever one is primary.
    public static func key(for sizes: [CGSize]) -> String {
        sizes.map { "\(Int($0.width))x\(Int($0.height))" }.sorted().joined(separator: "+")
    }

    public static func label(for key: String) -> String {
        key.replacingOccurrences(of: "x", with: " × ").replacingOccurrences(of: "+", with: " and ")
    }
}
