import Foundation
import DaozaiCore

public enum UpdateCheckStatus: Equatable, Sendable {
    case idle
    case checking
    case upToDate(latestTag: String)
    case available(ReleaseInfo)
    case failed(String)
}

/// Checks GitHub Releases (`keer6/daozai-macos`) for newer versions and exposes direct DMG download URLs.
public final class UpdateService: @unchecked Sendable {
    public static let repoSlug = "keer6/daozai-macos"

    public static var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.5.1"
    }

    public init() {}

    public func checkLatestRelease() async -> UpdateCheckStatus {
        guard let url = URL(string: "https://api.github.com/repos/\(Self.repoSlug)/releases/latest") else {
            return .failed("更新接口地址无效")
        }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("DaozaiMac/\(Self.currentVersion)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .failed("网络响应异常")
            }
            if http.statusCode == 404 {
                return .upToDate(latestTag: "v\(Self.currentVersion)")
            }
            guard http.statusCode == 200 else {
                return .failed("GitHub 接口返回 HTTP \(http.statusCode)")
            }

            let decoded = try JSONDecoder().decode(GitHubReleaseDTO.self, from: data)
            let dmgURL = decoded.assets?.first(where: { $0.name.lowercased().hasSuffix(".dmg") })?.browserDownloadURL
                ?? decoded.assets?.first(where: { $0.name.lowercased().hasSuffix(".zip") })?.browserDownloadURL

            let info = ReleaseInfo(
                tagName: decoded.tagName,
                title: decoded.name ?? decoded.tagName,
                notes: decoded.body ?? "",
                htmlURL: decoded.htmlURL,
                dmgDownloadURL: dmgURL
            )

            if VersionComparator.isNewer(info.tagName, than: Self.currentVersion) {
                return .available(info)
            } else {
                return .upToDate(latestTag: info.tagName)
            }
        } catch {
            return .failed("检查更新失败：\(error.localizedDescription)")
        }
    }
}

private struct GitHubReleaseDTO: Decodable {
    struct Asset: Decodable {
        let name: String
        let browserDownloadURL: String

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
        }
    }

    let tagName: String
    let name: String?
    let body: String?
    let htmlURL: String
    let assets: [Asset]?

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case assets
    }
}
