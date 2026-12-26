import Foundation

/// EasyRec publishes stable builds as v<major>.<minor>.<patch>.
struct ReleaseInfo {
    static let releases = URL(string: "https://github.com/OHHHHHHei/EasyRec/releases")!
    let version: String
    let download: URL?

    var page: URL { Self.releases.appendingPathComponent("tag/v" + version) }

    func isNewer(than installed: String) -> Bool {
        version.compare(installed, options: .numeric) == .orderedDescending
    }

    init(data: Data) throws {
        struct Response: Decodable {
            struct Asset: Decodable { let name: String }
            let tag_name: String
            let assets: [Asset]
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        let tag = response.tag_name
        guard tag.range(of: #"^v[0-9]+\.[0-9]+\.[0-9]+$"#, options: .regularExpression) != nil
        else { throw URLError(.cannotParseResponse) }
        version = String(tag.dropFirst())
        let installer = "EasyRec-\(version)-universal.dmg"
        download =
            response.assets.contains { $0.name == installer }
            ? Self.releases.appendingPathComponent("download/\(tag)/\(installer)") : nil
    }

    static func latest() async throws -> ReleaseInfo {
        let url = URL(string: "https://api.github.com/repos/OHHHHHHei/EasyRec/releases/latest")!
        var request = URLRequest(
            url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.setValue("EasyRec", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try ReleaseInfo(data: data)
    }
}
