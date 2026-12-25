import Foundation

enum AppLanguage: String {
    case system, chinese, english

    static func load(from defaults: UserDefaults) -> Self {
        Self(rawValue: defaults.string(forKey: "language") ?? "") ?? .system
    }

    static var current = load(from: .standard)
    private static let systemUsesChinese = Locale.preferredLanguages.first?.hasPrefix("zh") == true

    var usesChinese: Bool { self == .chinese || (self == .system && Self.systemUsesChinese) }
}

/// Keep both translations next to their interpolation arguments in SwiftUI and AppKit.
func localized(_ chinese: String, _ english: String) -> String {
    AppLanguage.current.usesChinese ? chinese : english
}
