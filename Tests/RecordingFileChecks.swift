import Foundation

@main
struct RecordingFileChecks {
    static func main() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        let source = root.appendingPathComponent("recording.mp4")
        let existing = root.appendingPathComponent("original.mp4")
        try Data("test".utf8).write(to: source)
        try Data("keep".utf8).write(to: existing)
        for invalid in ["original", " ", "../file", ".", "a:b", ".mp4"] {
            do {
                _ = try RecordingFile.rename(source, to: invalid)
                fatalError("Unexpected rename")
            } catch is RecordingFile.RenameError {}
        }
        let target = try RecordingFile.rename(source, to: "  录制 1.MP4  ")
        precondition(target.lastPathComponent == "录制 1.mp4")
        let drag = RecordingFile.dragItem(for: target)
        precondition(drag.suggestedName == target.lastPathComponent)
        precondition(drag.hasItemConformingToTypeIdentifier("public.file-url"))
        precondition(drag.hasItemConformingToTypeIdentifier("public.mpeg-4"))
        print("PASS: Drag offers both the MP4 and its file URL")
        let data = try Data(contentsOf: target)
        let other = try Data(contentsOf: existing)
        precondition(data == Data("test".utf8) && other == Data("keep".utf8))
        print("PASS: Rename, extension handling and existing files")
    }
}
