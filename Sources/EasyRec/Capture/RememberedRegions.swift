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
