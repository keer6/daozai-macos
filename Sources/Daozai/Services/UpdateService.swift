import Foundation
import AppKit
import CryptoKit
import DaozaiCore

public enum UpdateCheckStatus: Equatable, Sendable {
    case idle
    case checking
    case upToDate(latestTag: String)
    case available(ReleaseInfo)
    case failed(String)
}

public enum UpdateInstallStatus: Equatable, Sendable {
    case idle
    case downloading(String)
    case verifying
    case installing
    case failed(String)
}

/// Checks GitHub Releases (`keer6/daozai-macos`) for newer versions and performs SHA-256 verified in-app ZIP updates with rollback protection.
public final class UpdateService: @unchecked Sendable {
    public static let repoSlug = "keer6/daozai-macos"

    public static var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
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
            let zipURL = decoded.assets?.first(where: { $0.name.lowercased().hasSuffix(".zip") })?.browserDownloadURL
            let sumsURL = decoded.assets?.first(where: { $0.name == "SHA256SUMS.txt" })?.browserDownloadURL

            let info = ReleaseInfo(
                tagName: decoded.tagName,
                title: decoded.name ?? decoded.tagName,
                notes: decoded.body ?? "",
                htmlURL: decoded.htmlURL,
                dmgDownloadURL: dmgURL ?? zipURL,
                zipDownloadURL: zipURL,
                checksumsURL: sumsURL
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

    /// Downloads the release ZIP + SHA256SUMS.txt, strictly verifies SHA-256, extracts cleanly,
    /// swaps the running `.app` bundle on quit with automatic rollback if launch fails.
    public func downloadAndInstall(
        _ info: ReleaseInfo,
        onStatus: @escaping @Sendable (UpdateInstallStatus) -> Void
    ) async {
        guard let zipStr = info.zipDownloadURL,
              let zipURL = URL(string: zipStr),
              zipURL.scheme?.lowercased() == "https",
              let sumsStr = info.checksumsURL,
              let sumsURL = URL(string: sumsStr),
              sumsURL.scheme?.lowercased() == "https"
        else {
            onStatus(.failed("该版本缺少校验文件或 ZIP 安装包，请改用「下载新版 DMG」手动安装"))
            return
        }

        let currentAppURL = Bundle.main.bundleURL
        let fm = FileManager.default
        guard currentAppURL.pathExtension == "app",
              fm.isWritableFile(atPath: currentAppURL.deletingLastPathComponent().path)
        else {
            onStatus(.failed("当前运行目录不可直接写入，请点击「下载新版 DMG」手动更新"))
            return
        }

        let stagingRoot = fm.temporaryDirectory.appendingPathComponent("daozai-update-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: stagingRoot, withIntermediateDirectories: true)
            let zipFileName = zipURL.lastPathComponent
            onStatus(.downloading("正在下载 \(info.tagName) 安装包与校验摘要…"))

            async let sumsFetch = URLSession.shared.data(from: sumsURL)
            async let zipFetch = URLSession.shared.download(from: zipURL)
            let ((sumsData, sumsResp), (tempZipURL, zipResp)) = try await (sumsFetch, zipFetch)

            guard (sumsResp as? HTTPURLResponse)?.statusCode == 200,
                  (zipResp as? HTTPURLResponse)?.statusCode == 200,
                  let sumsText = String(data: sumsData, encoding: .utf8)
            else {
                try? fm.removeItem(at: stagingRoot)
                onStatus(.failed("下载安装包或 SHA256SUMS 失败"))
                return
            }

            onStatus(.verifying)
            guard let expectedSHA = SHA256ChecksumParser.expectedDigest(forFileName: zipFileName, in: sumsText) else {
                try? fm.removeItem(at: stagingRoot)
                onStatus(.failed("未在 SHA256SUMS.txt 中找到 \(zipFileName) 的校验摘要，已终止安装"))
                return
            }

            let stagedZipURL = stagingRoot.appendingPathComponent(zipFileName)
            try fm.moveItem(at: tempZipURL, to: stagedZipURL)
            let zipData = try Data(contentsOf: stagedZipURL, options: .mappedIfSafe)
            let actualSHA = SHA256.hash(data: zipData).map { String(format: "%02x", $0) }.joined()
            guard actualSHA == expectedSHA else {
                try? fm.removeItem(at: stagingRoot)
                onStatus(.failed("安装包 SHA-256 校验不匹配，已出于安全取消安装"))
                return
            }

            onStatus(.installing)
            let extractDir = stagingRoot.appendingPathComponent("extracted", isDirectory: true)
            try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)

            let ditto = Process()
            ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            ditto.arguments = ["-x", "-k", stagedZipURL.path, extractDir.path]
            try ditto.run()
            ditto.waitUntilExit()

            let newAppURL = extractDir.appendingPathComponent("Daozai.app")
            guard ditto.terminationStatus == 0,
                  fm.isExecutableFile(atPath: newAppURL.appendingPathComponent("Contents/MacOS/Daozai").path)
            else {
                try? fm.removeItem(at: stagingRoot)
                onStatus(.failed("解压新版 Daozai.app 失败"))
                return
            }

            let pid = ProcessInfo.processInfo.processIdentifier
            let backupURL = currentAppURL.deletingLastPathComponent().appendingPathComponent("Daozai.app.backup")
            let helperScript = stagingRoot.appendingPathComponent("apply-update.sh")
            let scriptBody = """
            #!/bin/bash
            set -u
            OLD_PID="$1"
            TARGET="$2"
            NEW_APP="$3"
            BACKUP="$4"
            STAGE="$5"
            for _ in $(seq 1 40); do
                if ! kill -0 "$OLD_PID" 2>/dev/null; then
                    break
                fi
                sleep 0.25
            done
            rm -rf "$BACKUP"
            if ! mv "$TARGET" "$BACKUP"; then
                rm -rf "$STAGE"
                exit 1
            fi
            if ! mv "$NEW_APP" "$TARGET"; then
                mv "$BACKUP" "$TARGET"
                rm -rf "$STAGE"
                exit 1
            fi
            xattr -cr "$TARGET" 2>/dev/null || true
            if open "$TARGET"; then
                sleep 2
                if pgrep -x Daozai >/dev/null 2>&1; then
                    rm -rf "$BACKUP" "$STAGE"
                    exit 0
                fi
            fi
            # Roll back if new version failed to stay running
            rm -rf "$TARGET"
            mv "$BACKUP" "$TARGET"
            open "$TARGET" >/dev/null 2>&1 || true
            rm -rf "$STAGE"
            """
            try scriptBody.write(to: helperScript, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helperScript.path)

            let launcher = Process()
            launcher.executableURL = URL(fileURLWithPath: "/bin/bash")
            launcher.arguments = [helperScript.path, "\(pid)", currentAppURL.path, newAppURL.path, backupURL.path, stagingRoot.path]
            launcher.standardOutput = FileHandle.nullDevice
            launcher.standardError = FileHandle.nullDevice
            try launcher.run()

            await MainActor.run {
                NSApp.terminate(nil)
            }
        } catch {
            try? fm.removeItem(at: stagingRoot)
            onStatus(.failed("更新失败：\(error.localizedDescription)"))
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
