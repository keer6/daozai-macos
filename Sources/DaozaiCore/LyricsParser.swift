import Foundation

public struct LyricLine: Codable, Equatable, Identifiable, Sendable {
    public var id: String { "\(Int(time * 1000))-\(text)" }
    public var time: Double
    public var text: String

    public init(time: Double, text: String) {
        self.time = time
        self.text = text
    }
}

public struct ParsedLyrics: Codable, Equatable, Sendable {
    public var lines: [LyricLine]
    public var isSynced: Bool

    public init(lines: [LyricLine] = [], isSynced: Bool = false) {
        self.lines = lines
        self.isSynced = isSynced
    }

    public func activeIndex(at seconds: Double, offset: Double = 0) -> Int? {
        guard !lines.isEmpty else { return nil }
        guard isSynced else { return 0 }
        let adjusted = seconds + offset
        var found: Int? = nil
        for (idx, line) in lines.enumerated() {
            if line.time <= adjusted {
                found = idx
            } else {
                break
            }
        }
        return found
    }
}

public enum LyricsParser {
    private static let tagRegex = try! NSRegularExpression(pattern: #"\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]"#)
    private static let offsetRegex = try! NSRegularExpression(pattern: #"\[offset:\s*([+-]?\d+)\s*\]"#, options: [.caseInsensitive])

    public static func parseLRC(_ raw: String) -> ParsedLyrics {
        let cleaned = raw.replacingOccurrences(of: "\u{FEFF}", with: "")
        let offsetSeconds = extractOffsetSeconds(from: cleaned)

        var timedLines: [LyricLine] = []
        var plainLines: [LyricLine] = []

        for rawLine in cleaned.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            let nsLine = line as NSString
            let fullRange = NSRange(location: 0, length: nsLine.length)
            let matches = tagRegex.matches(in: line, range: fullRange)

            if matches.isEmpty {
                // Skip metadata headers like [ti:...], [ar:...], [al:...]
                if line.hasPrefix("["), line.hasSuffix("]") { continue }
                plainLines.append(LyricLine(time: 0, text: line))
                continue
            }

            let text = tagRegex.stringByReplacingMatches(in: line, range: fullRange, withTemplate: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }

            for match in matches {
                guard
                    let minRange = Range(match.range(at: 1), in: line),
                    let secRange = Range(match.range(at: 2), in: line),
                    let minutes = Double(line[minRange]),
                    let seconds = Double(line[secRange]),
                    seconds < 60
                else { continue }

                var frac = 0.0
                if match.range(at: 3).location != NSNotFound, let fracRange = Range(match.range(at: 3), in: line) {
                    let fracStr = String(line[fracRange])
                    if let val = Double(fracStr) {
                        frac = val / pow(10.0, Double(fracStr.count))
                    }
                }
                let t = max(0, minutes * 60.0 + seconds + frac - offsetSeconds)
                timedLines.append(LyricLine(time: t, text: text))
            }
        }

        if !timedLines.isEmpty {
            timedLines.sort { $0.time < $1.time }
            return ParsedLyrics(lines: timedLines, isSynced: true)
        }
        return ParsedLyrics(lines: plainLines, isSynced: false)
    }

    private static func extractOffsetSeconds(from text: String) -> Double {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard
            let match = offsetRegex.firstMatch(in: text, range: range),
            let msRange = Range(match.range(at: 1), in: text),
            let ms = Double(text[msRange])
        else { return 0 }
        return ms / 1000.0
    }
}
