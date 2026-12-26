import SwiftUI

struct UpdateSettings: View {
    private enum Status {
        case idle, checking
        case finished(ReleaseInfo)
        case failed
    }

    @ViewState private var status = Status.idle
    private let installed =
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("EasyRec").fontWeight(.medium)
                Text(installed ?? localized("开发版", "Dev build")).foregroundStyle(.secondary)
                Spacer()
                if case .checking = status {
                    ProgressView().controlSize(.mini)
                    Text(localized("正在检查…", "Checking…"))
                } else {
                    Button(localized("检查更新", "Check for Updates")) {
                        status = .checking
                        Task {
                            do { status = .finished(try await ReleaseInfo.latest()) } catch {
                                status = .failed
                            }
                        }
                    }
                    .help(localized("向 GitHub 查询最新正式版", "Ask GitHub for the latest release"))
                }
            }
            switch status {
            case .finished(let release):
                if let installed, !release.isNewer(than: installed) {
                    Label(localized("已是最新版本", "Up to date"), systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary)
                } else {
                    HStack {
                        Link(
                            localized("版本说明", "Release notes") + " · v" + release.version,
                            destination: release.page)
                        Spacer()
                        if let download = release.download {
                            Link(destination: download) {
                                Label(
                                    localized("下载安装包", "Download DMG"),
                                    systemImage: "arrow.down.circle")
                            }
                        }
                    }
                }
            case .failed:
                HStack {
                    Text(localized("无法检查更新", "Couldn’t check for updates")).foregroundStyle(
                        .secondary)
                    Spacer()
                    Link(
                        localized("查看 GitHub", "GitHub Releases"), destination: ReleaseInfo.releases
                    )
                }
            case .idle, .checking:
                EmptyView()
            }
        }
    }
}
