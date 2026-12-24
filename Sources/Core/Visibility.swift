/// Which apps a layout switch should hide.
public enum Visibility {
    /// Apps that are in some other layout but not in the selected one.
    /// Apps in no layout are never returned.
    public static func bundleIDsToHide(selecting id: Layout.ID, in layouts: [Layout],
                                       setup: String = "") -> Set<String> {
        guard let selected = layouts.first(where: { $0.id == id }) else { return [] }
        let everything = Set(layouts.flatMap { $0.allWindows.map(\.bundleID) })
        return everything.subtracting(selected.windows(for: setup).map(\.bundleID))
    }
}
