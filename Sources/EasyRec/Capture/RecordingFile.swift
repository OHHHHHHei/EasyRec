import Foundation

enum RecordingFile {
    enum RenameError: LocalizedError {
        case invalidName, occupied
        var errorDescription: String? {
            switch self {
            case .invalidName:
                return localized(
                    "请输入有效的文件名，不能包含 / 或 :。", "Enter a visible file name without slashes or colons.")
            case .occupied:
                return localized("已有同名文件，请换一个名字。", "That name is already in use. Choose another.")
            }
        }
    }

    static func dragItem(for url: URL) -> NSItemProvider {
        let item = NSItemProvider(contentsOf: url) ?? NSItemProvider(object: url as NSURL)
        item.suggestedName = url.lastPathComponent
        return item
    }

    static func rename(_ source: URL, to name: String) throws -> URL {
        var stem = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if stem.lowercased().hasSuffix(".mp4") { stem.removeLast(4) }
        guard !stem.isEmpty, !stem.hasPrefix("."), !stem.contains("/"), !stem.contains(":")
        else { throw RenameError.invalidName }
        let target = source.deletingLastPathComponent()
            .appendingPathComponent(stem).appendingPathExtension("mp4")
        if target == source { return source }
        guard !FileManager.default.fileExists(atPath: target.path) else {
            throw RenameError.occupied
        }
        try FileManager.default.moveItem(at: source, to: target)
        return target
    }
}
