import Foundation
import AppKit
import SwiftUI
import DaozaiCore

/// Native macOS Media controller & Lyrics engine supporting Apple Music, Spotify, and NetEase Music.
public final class MediaService: @unchecked Sendable {
    private let workQueue = DispatchQueue(label: "com.daozai.media-service", qos: .utility)
    private var lyricsCache: [String: ParsedLyrics] = [:]
    private var artworkCache: [String: Data] = [:]
    private var inFlightLyricsKeys: Set<String> = []

    /// Optional Homebrew `media-control` CLI (BSD-3-Clause `mediaremote-adapter`) for universal Now Playing on macOS 15.4+.
    public static func mediaControlBinaryPath() -> String? {
        for candidate in ["/opt/homebrew/bin/media-control", "/usr/local/bin/media-control"] {
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    public init() {}

    public func pollNowPlaying(completion: @escaping @Sendable (NowPlayingTrack) -> Void) {
        workQueue.async { [weak self] in
            guard let self else { return }
            if let mcTrack = self.queryViaMediaControlCLI() {
                completion(mcTrack)
                return
            }
            let track = self.queryRunningPlayers()
            completion(track)
        }
    }

    public func togglePlayPause(sourceApp: String) {
        if let bin = Self.mediaControlBinaryPath() {
            runMediaControl(bin, args: ["toggle-play-pause"])
            return
        }
        runTransport(sourceApp: sourceApp, musicCmd: "playpause", spotifyCmd: "playpause", keyCode: nil)
    }

    public func nextTrack(sourceApp: String) {
        if let bin = Self.mediaControlBinaryPath() {
            runMediaControl(bin, args: ["next-track"])
            return
        }
        runTransport(sourceApp: sourceApp, musicCmd: "next track", spotifyCmd: "next track", keyCode: nil)
    }

    public func previousTrack(sourceApp: String) {
        if let bin = Self.mediaControlBinaryPath() {
            runMediaControl(bin, args: ["previous-track"])
            return
        }
        runTransport(sourceApp: sourceApp, musicCmd: "previous track", spotifyCmd: "previous track", keyCode: nil)
    }

    public func seek(sourceApp: String, to seconds: Double) {
        let clamped = max(0, seconds)
        if let bin = Self.mediaControlBinaryPath() {
            runMediaControl(bin, args: ["seek", String(format: "%.2f", clamped)])
            return
        }
        workQueue.async {
            if sourceApp == "Music" {
                _ = Self.runAppleScript("tell application \"Music\" to set player position to \(clamped)")
            } else if sourceApp == "Spotify" {
                _ = Self.runAppleScript("tell application \"Spotify\" to set player position to \(clamped)")
            }
        }
    }

    /// Brings the active media player app to the foreground when the user taps the album artwork.
    public static func activatePlayer(sourceApp: String) {
        let trimmed = sourceApp.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidateBundleIDs: [String]
        switch trimmed {
        case "Music":
            candidateBundleIDs = ["com.apple.Music"]
        case "Spotify":
            candidateBundleIDs = ["com.spotify.client"]
        case "", "Now Playing":
            candidateBundleIDs = [
                "com.netease.163music",
                "com.tencent.QQMusicMac",
                "com.apple.Music",
                "com.spotify.client"
            ]
        default:
            candidateBundleIDs = [trimmed]
        }

        let running = NSWorkspace.shared.runningApplications
        for bid in candidateBundleIDs {
            if let app = running.first(where: { $0.bundleIdentifier?.caseInsensitiveCompare(bid) == .orderedSame }) {
                app.activate(options: [.activateAllWindows])
                return
            }
        }
        // Fallback: match localized app name
        if !trimmed.isEmpty,
           let app = running.first(where: { $0.localizedName?.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            app.activate(options: [.activateAllWindows])
            return
        }
        // Final fallback: launch first resolved application bundle
        for bid in candidateBundleIDs {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) {
                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
                return
            }
        }
    }

    public struct QuickPlayerApp: Identifiable, Sendable {
        public let id: String
        public let name: String
        public let symbol: String
        public let installed: Bool
    }

    public static func availableQuickPlayers() -> [QuickPlayerApp] {
        let candidates: [(bid: String, name: String, symbol: String)] = [
            ("com.apple.Music", "Apple Music", "music.note"),
            ("com.netease.163music", "网易云", "disc.fill"),
            ("com.tencent.QQMusicMac", "QQ音乐", "music.quarternote.3"),
            ("com.spotify.client", "Spotify", "dot.radiowaves.left.and.right")
        ]
        return candidates.map { item in
            let installed = NSWorkspace.shared.urlForApplication(withBundleIdentifier: item.bid) != nil
            return QuickPlayerApp(id: item.bid, name: item.name, symbol: item.symbol, installed: installed)
        }
    }

    public static func launchPlayer(bundleID: String) {
        if let running = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleID }) {
            running.activate(options: [.activateAllWindows])
            return
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    private func runMediaControl(_ bin: String, args: [String]) {
        workQueue.async {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: bin)
            proc.arguments = args
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            try? proc.run()
            proc.waitUntilExit()
        }
    }

    private func queryViaMediaControlCLI() -> NowPlayingTrack? {
        guard let bin = Self.mediaControlBinaryPath() else { return nil }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: bin)
        proc.arguments = ["get", "--now"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0,
              !data.isEmpty,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let title = json["title"] as? String,
              !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }

        let artist = (json["artist"] as? String) ?? ""
        let album = (json["album"] as? String) ?? ""
        let rate = (json["playbackRate"] as? Double) ?? 1.0
        let playing = (json["playing"] as? Bool) ?? (rate > 0)
        let duration = (json["duration"] as? Double) ?? 0
        let now = Date()

        let elapsed: Double
        if let nowVal = json["elapsedTimeNow"] as? Double {
            elapsed = nowVal
        } else {
            let baseElapsed = (json["elapsedTime"] as? Double) ?? 0
            if playing,
               let tsStr = json["timestamp"] as? String,
               let tsDate = Self.parseISO8601Date(tsStr) {
                elapsed = baseElapsed + max(0, now.timeIntervalSince(tsDate)) * max(0.1, rate)
            } else {
                elapsed = baseElapsed
            }
        }
        let clampedElapsed = duration > 0 ? min(max(0, elapsed), duration) : max(0, elapsed)
        let bundle = (json["bundleIdentifier"] as? String) ?? "Now Playing"

        let key = "\(title.lowercased())|\(artist.lowercased())"
        var artData = artworkCache[key]
        if artData == nil, let b64 = json["artworkData"] as? String, let decoded = Data(base64Encoded: b64) {
            artworkCache[key] = decoded
            artData = decoded
        }

        return NowPlayingTrack(
            title: title,
            artist: artist,
            album: album,
            sourceApp: bundle,
            isPlaying: playing,
            position: clampedElapsed,
            duration: duration,
            sampledAt: now,
            artworkData: artData
        )
    }

    private static func parseISO8601Date(_ text: String) -> Date? {
        let withFrac = ISO8601DateFormatter()
        withFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFrac.date(from: text) { return d }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: text)
    }

    private func runTransport(sourceApp: String, musicCmd: String, spotifyCmd: String, keyCode: Int?) {
        workQueue.async {
            let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
            if sourceApp == "Music" || (sourceApp.isEmpty && running.contains("com.apple.Music")) {
                _ = Self.runAppleScript("tell application \"Music\" to \(musicCmd)")
            } else if sourceApp == "Spotify" || (sourceApp.isEmpty && running.contains("com.spotify.client")) {
                _ = Self.runAppleScript("tell application \"Spotify\" to \(spotifyCmd)")
            } else if running.contains("com.netease.163music") {
                // NetEase Music menu shortcuts on macOS: Space / Cmd+Right / Cmd+Left
                let menuAction: String
                switch musicCmd {
                case "playpause": menuAction = "播放"
                case "next track": menuAction = "下一首"
                default: menuAction = "上一首"
                }
                _ = Self.runAppleScript("""
                    tell application "System Events"
                        if exists process "NeteaseMusic" then
                            tell process "NeteaseMusic"
                                try
                                    click menu item "\(menuAction)" of menu "控制" of menu bar 1
                                end try
                            end tell
                        end if
                    end tell
                """)
            }
        }
    }

    private func queryRunningPlayers() -> NowPlayingTrack {
        let runningBundles = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        var pausedFallback: NowPlayingTrack?

        // 1. Apple Music
        if runningBundles.contains("com.apple.Music"), let track = queryAppleMusic() {
            if track.isPlaying { return track }
            pausedFallback = pausedFallback ?? track
        }

        // 2. Spotify
        if runningBundles.contains("com.spotify.client"), let track = querySpotify() {
            if track.isPlaying { return track }
            pausedFallback = pausedFallback ?? track
        }

        return pausedFallback ?? NowPlayingTrack()
    }

    private func queryAppleMusic() -> NowPlayingTrack? {
        let script = """
        tell application "Music"
            if player state is stopped then return ""
            set st to (player state is playing)
            set tName to name of current track
            set tArtist to artist of current track
            set tAlbum to album of current track
            set tDur to duration of current track
            set tPos to player position
            return (st as string) & "|||" & tName & "|||" & tArtist & "|||" & tAlbum & "|||" & (tPos as string) & "|||" & (tDur as string)
        end tell
        """
        guard let output = Self.runAppleScript(script), !output.isEmpty else { return nil }
        let parts = output.components(separatedBy: "|||")
        guard parts.count >= 6 else { return nil }
        let isPlaying = parts[0].trimmingCharacters(in: .whitespacesAndNewlines) == "true"
        let title = parts[1]
        let artist = parts[2]
        let album = parts[3]
        let pos = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0
        let dur = Double(parts[5].replacingOccurrences(of: ",", with: ".")) ?? 0

        let key = "\(title.lowercased())|\(artist.lowercased())"
        var artData = artworkCache[key]
        if artData == nil {
            artData = fetchAppleMusicArtwork()
            if let artData { artworkCache[key] = artData }
        }

        return NowPlayingTrack(
            title: title,
            artist: artist,
            album: album,
            sourceApp: "Music",
            isPlaying: isPlaying,
            position: pos,
            duration: dur,
            sampledAt: Date(),
            artworkData: artData
        )
    }

    private func fetchAppleMusicArtwork() -> Data? {
        let script = """
        tell application "Music"
            if (count of artworks of current track) > 0 then
                return raw data of artwork 1 of current track
            end if
        end tell
        """
        var error: NSDictionary?
        guard let appleScript = NSAppleScript(source: script) else { return nil }
        let result = appleScript.executeAndReturnError(&error)
        guard error == nil else { return nil }
        let data = result.data
        return data.isEmpty ? nil : data
    }

    private func querySpotify() -> NowPlayingTrack? {
        let script = """
        tell application "Spotify"
            if player state is stopped then return ""
            set st to (player state is playing)
            set tName to name of current track
            set tArtist to artist of current track
            set tAlbum to album of current track
            set tDur to (duration of current track) / 1000
            set tPos to player position
            set tArt to artwork url of current track
            return (st as string) & "|||" & tName & "|||" & tArtist & "|||" & tAlbum & "|||" & (tPos as string) & "|||" & (tDur as string) & "|||" & tArt
        end tell
        """
        guard let output = Self.runAppleScript(script), !output.isEmpty else { return nil }
        let parts = output.components(separatedBy: "|||")
        guard parts.count >= 6 else { return nil }
        let isPlaying = parts[0].trimmingCharacters(in: .whitespacesAndNewlines) == "true"
        let title = parts[1]
        let artist = parts[2]
        let album = parts[3]
        let pos = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0
        let dur = Double(parts[5].replacingOccurrences(of: ",", with: ".")) ?? 0
        let artURL = parts.count >= 7 ? parts[6] : nil

        let key = "\(title.lowercased())|\(artist.lowercased())"
        var artData = artworkCache[key]
        if artData == nil, let artURL, let url = URL(string: artURL) {
            if let data = try? Data(contentsOf: url) {
                artworkCache[key] = data
                artData = data
            }
        }

        return NowPlayingTrack(
            title: title,
            artist: artist,
            album: album,
            sourceApp: "Spotify",
            isPlaying: isPlaying,
            position: pos,
            duration: dur,
            sampledAt: Date(),
            artworkURL: artURL,
            artworkData: artData
        )
    }

    private static func runAppleScript(_ source: String) -> String? {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let output = script.executeAndReturnError(&error)
        guard error == nil else { return nil }
        return output.stringValue
    }

    // MARK: - Synced Lyrics Fetcher (LRCLIB + NetEase Fallback + Local Cache)

    public func fetchLyrics(for track: NowPlayingTrack) async -> ParsedLyrics {
        let key = track.trackKey
        guard track.hasTrack else { return ParsedLyrics() }

        if let cached = lyricsCache[key] {
            return cached
        }
        let cacheFile = "lyrics-\(stableHash(key)).json"
        if let diskCached = DaozaiStorage.load(ParsedLyrics.self, from: cacheFile) {
            lyricsCache[key] = diskCached
            return diskCached
        }

        guard !inFlightLyricsKeys.contains(key) else { return ParsedLyrics() }
        inFlightLyricsKeys.insert(key)
        defer { inFlightLyricsKeys.remove(key) }

        // 1. Try LRCLIB exact match / search
        if let lrc = await fetchFromLRCLIB(title: track.title, artist: track.artist, album: track.album, duration: track.duration),
           !lrc.lines.isEmpty {
            lyricsCache[key] = lrc
            DaozaiStorage.save(lrc, to: cacheFile)
            return lrc
        }

        // 2. Try NetEase Cloud Music public search + lyric API (great for Chinese tracks!)
        if let lrc = await fetchFromNetEase(title: track.title, artist: track.artist),
           !lrc.lines.isEmpty {
            lyricsCache[key] = lrc
            DaozaiStorage.save(lrc, to: cacheFile)
            return lrc
        }

        let empty = ParsedLyrics()
        lyricsCache[key] = empty
        return empty
    }

    private func fetchFromLRCLIB(title: String, artist: String, album: String, duration: Double) async -> ParsedLyrics? {
        var comps = URLComponents(string: "https://lrclib.net/api/get")!
        var items = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        if !album.isEmpty { items.append(URLQueryItem(name: "album_name", value: album)) }
        if duration > 0 { items.append(URLQueryItem(name: "duration", value: String(Int(round(duration))))) }
        comps.queryItems = items

        if let url = comps.url, let parsed = await decodeLRCLIBItem(url: url) {
            return parsed
        }

        // Broad search fallback
        var searchComps = URLComponents(string: "https://lrclib.net/api/search")!
        searchComps.queryItems = [
            URLQueryItem(name: "q", value: "\(title) \(artist)".trimmingCharacters(in: .whitespaces))
        ]
        guard let searchURL = searchComps.url else { return nil }
        var req = URLRequest(url: searchURL, timeoutInterval: 8)
        req.setValue("DaozaiMac/1.0", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let list = try? JSONDecoder().decode([LRCLIBResponse].self, from: data)
        else { return nil }

        if let synced = list.first(where: { !($0.syncedLyrics ?? "").isEmpty }), let raw = synced.syncedLyrics {
            return LyricsParser.parseLRC(raw)
        }
        if let plain = list.first(where: { !($0.plainLyrics ?? "").isEmpty }), let raw = plain.plainLyrics {
            return LyricsParser.parseLRC(raw)
        }
        return nil
    }

    private func decodeLRCLIBItem(url: URL) async -> ParsedLyrics? {
        var req = URLRequest(url: url, timeoutInterval: 6)
        req.setValue("DaozaiMac/1.0", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let item = try? JSONDecoder().decode(LRCLIBResponse.self, from: data)
        else { return nil }
        if let synced = item.syncedLyrics, !synced.isEmpty {
            return LyricsParser.parseLRC(synced)
        }
        if let plain = item.plainLyrics, !plain.isEmpty {
            return LyricsParser.parseLRC(plain)
        }
        return nil
    }

    private func fetchFromNetEase(title: String, artist: String) async -> ParsedLyrics? {
        var searchComps = URLComponents(string: "https://music.163.com/api/search/get/web")!
        searchComps.queryItems = [
            URLQueryItem(name: "s", value: "\(title) \(artist)".trimmingCharacters(in: .whitespaces)),
            URLQueryItem(name: "type", value: "1"),
            URLQueryItem(name: "limit", value: "3")
        ]
        guard let searchURL = searchComps.url else { return nil }
        var searchReq = URLRequest(url: searchURL, timeoutInterval: 6)
        searchReq.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")
        guard let (sData, _) = try? await URLSession.shared.data(for: searchReq),
              let json = try? JSONSerialization.jsonObject(with: sData) as? [String: Any],
              let result = json["result"] as? [String: Any],
              let songs = result["songs"] as? [[String: Any]],
              let firstId = songs.first?["id"] as? Int
        else { return nil }

        guard let lrcURL = URL(string: "https://music.163.com/api/song/lyric?id=\(firstId)&lv=1") else { return nil }
        var lrcReq = URLRequest(url: lrcURL, timeoutInterval: 6)
        lrcReq.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")
        guard let (lData, _) = try? await URLSession.shared.data(for: lrcReq),
              let lJson = try? JSONSerialization.jsonObject(with: lData) as? [String: Any],
              let lrcObj = lJson["lrc"] as? [String: Any],
              let raw = lrcObj["lyric"] as? String,
              !raw.isEmpty
        else { return nil }

        return LyricsParser.parseLRC(raw)
    }

    /// Extracts an ambient dominant color from album artwork for the Floating Cloud skin.
    public static func dominantColor(from imageData: Data?) -> Color? {
        guard let imageData,
              let image = NSImage(data: imageData),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else { return nil }

        let size = 8
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        guard let ctx = CGContext(
            data: &pixels,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))

        var rSum = 0.0, gSum = 0.0, bSum = 0.0, weightSum = 0.0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[i]) / 255.0
            let g = Double(pixels[i + 1]) / 255.0
            let b = Double(pixels[i + 2]) / 255.0
            let maxC = max(r, g, b)
            let minC = min(r, g, b)
            let sat = maxC > 0 ? (maxC - minC) / maxC : 0
            let weight = 0.25 + sat * 1.8
            rSum += r * weight
            gSum += g * weight
            bSum += b * weight
            weightSum += weight
        }
        guard weightSum > 0 else { return nil }
        return Color(red: rSum / weightSum, green: gSum / weightSum, blue: bSum / weightSum)
    }

    private func stableHash(_ text: String) -> String {
        var h: UInt64 = 14695981039346656037
        for byte in text.utf8 {
            h ^= UInt64(byte)
            h = h &* 1099511628211
        }
        return String(h, radix: 16)
    }
}

private struct LRCLIBResponse: Decodable {
    let syncedLyrics: String?
    let plainLyrics: String?
}
