import Foundation

@MainActor
final class RecentRecordings: ObservableObject {
    struct Entry: Codable, Identifiable {
        let url: URL
        let duration: TimeInterval?
        var id: URL { url }
    }

    private static let key = "recentRecordings"
    private let defaults: UserDefaults
    @Published private(set) var entries: [Entry] {
        didSet {
            if entries.isEmpty {
                defaults.removeObject(forKey: Self.key)
            } else {
                defaults.set(try? PropertyListEncoder().encode(entries), forKey: Self.key)
            }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        entries =
            defaults.data(forKey: Self.key).flatMap {
                try? PropertyListDecoder().decode([Entry].self, from: $0)
            } ?? []
    }

    func add(_ url: URL, duration: TimeInterval? = nil) {
        let entry = Entry(url: url, duration: duration.flatMap { $0.isFinite ? $0 : nil })
        entries = [entry] + entries.filter { $0.url != url }.prefix(9)
    }

    func renamed(_ old: URL, to new: URL) {
        guard old != new, entries.contains(where: { $0.url == old }) else { return }
        entries = entries.filter { $0.url != new }.map {
            $0.url == old ? Entry(url: new, duration: $0.duration) : $0
        }
    }

    func remove(_ url: URL) { entries.removeAll { $0.url == url } }

    func clear() { entries = [] }
}
