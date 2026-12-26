import Foundation

/// Remember coordinates only. A new capture still goes through the system picker and editor.
struct RememberedRegions {
    private let defaults: UserDefaults
    private static let regionsKey = "regionsByDisplay"
    private static let enabledKey = "rememberRegions"

    var enabled: Bool {
        didSet {
            defaults.set(enabled, forKey: Self.enabledKey)
            if !enabled { defaults.removeObject(forKey: Self.regionsKey) }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        enabled = defaults.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    func region(for display: String?, in size: CGSize) -> CGRect? {
        guard enabled, let display,
            let value = defaults.dictionary(forKey: Self.regionsKey)?[display] as? String
        else { return nil }
        let rect = NSRectFromString(value)
        // Scaling or rotating a display may put the old crop outside its new bounds.
        guard !rect.isEmpty, CGRect(origin: .zero, size: size).contains(rect) else { return nil }
        return rect
    }

    func save(_ rect: CGRect, for display: String?) {
        guard enabled, let display else { return }
        var regions = defaults.dictionary(forKey: Self.regionsKey) ?? [:]
        regions[display] = NSStringFromRect(rect)
        defaults.set(regions, forKey: Self.regionsKey)
    }
}

/// Explicitly saved regions are independent of automatic last-selection memory.
struct SavedRegions {
    struct Item: Codable, Identifiable {
        var id: String { name }
        let name: String
        let rect: CGRect
    }

    private let defaults: UserDefaults
    private let key: String
    private(set) var items: [Item] {
        didSet {
            defaults.set(try? PropertyListEncoder().encode(items), forKey: key)
        }
    }

    init(display: String, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        key = "savedRegions.\(display)"
        items =
            defaults.data(forKey: key).flatMap {
                try? PropertyListDecoder().decode([Item].self, from: $0)
            } ?? []
    }

    func contains(_ name: String) -> Bool {
        items.contains { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }
    }

    mutating func save(_ rect: CGRect, as name: String) {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !rect.isEmpty, !contains(title) else { return }
        items.insert(Item(name: title, rect: rect), at: 0)
    }

    mutating func remove(_ item: Item) {
        items.removeAll { $0.name == item.name }
    }
}
