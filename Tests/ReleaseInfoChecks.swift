import Foundation

@main
struct ReleaseInfoChecks {
    static func main() throws {
        let response = Data(
            #"{"tag_name":"v0.10.0","assets":[{"name":"EasyRec-0.10.0-universal.dmg"}]}"#.utf8)
        let release = try ReleaseInfo(data: response)
        precondition(release.isNewer(than: "0.9.9"))
        precondition(!release.isNewer(than: "0.10.0"))
        precondition(!release.isNewer(than: "1.0.0"))
        precondition(
            release.download?.absoluteString
                == "https://github.com/OHHHHHHei/EasyRec/releases/download/v0.10.0/EasyRec-0.10.0-universal.dmg"
        )
        print("PASS: Numeric release comparison and published universal installer link")
        let notes = try ReleaseInfo(data: Data(#"{"tag_name":"v1.0.2","assets":[]}"#.utf8))
        precondition(notes.page.lastPathComponent == "v1.0.2" && notes.download == nil)
        for invalid in ["{}", #"{"tag_name":"v1.2.3-beta","assets":[]}"#] {
            precondition((try? ReleaseInfo(data: Data(invalid.utf8))) == nil)
        }
        print("PASS: Releases without installers link to notes and invalid responses fail cleanly")
    }
}
