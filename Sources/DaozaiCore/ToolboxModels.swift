import Foundation

// MARK: - Quick Countdown Timers

public struct QuickTimerItem: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var label: String
    public var totalSeconds: Int
    public var remainingSeconds: Int
    public var isRunning: Bool
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        label: String,
        totalSeconds: Int,
        remainingSeconds: Int? = nil,
        isRunning: Bool = true,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.label = label
        self.totalSeconds = max(1, totalSeconds)
        self.remainingSeconds = max(0, remainingSeconds ?? totalSeconds)
        self.isRunning = isRunning
        self.createdAt = createdAt
    }

    public var progress: Double {
        let total = Double(max(1, totalSeconds))
        return max(0, min(1, 1.0 - Double(remainingSeconds) / total))
    }

    public var formattedRemaining: String {
        let h = remainingSeconds / 3600
        let m = (remainingSeconds % 3600) / 60
        let s = remainingSeconds % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }
}

// MARK: - World Clock

public struct WorldClockCity: Codable, Identifiable, Equatable, Sendable {
    public var id: String { timeZoneIdentifier }
    public var name: String
    public var englishName: String
    public var timeZoneIdentifier: String

    public init(name: String, englishName: String, timeZoneIdentifier: String) {
        self.name = name
        self.englishName = englishName
        self.timeZoneIdentifier = timeZoneIdentifier
    }

    public func displayName(english: Bool) -> String {
        english ? englishName : name
    }

    public static let defaultCities: [WorldClockCity] = [
        WorldClockCity(name: "旧金山", englishName: "San Francisco", timeZoneIdentifier: "America/Los_Angeles"),
        WorldClockCity(name: "纽约", englishName: "New York", timeZoneIdentifier: "America/New_York"),
        WorldClockCity(name: "伦敦", englishName: "London", timeZoneIdentifier: "Europe/London"),
        WorldClockCity(name: "东京", englishName: "Tokyo", timeZoneIdentifier: "Asia/Tokyo")
    ]

    public static let catalog: [WorldClockCity] = [
        WorldClockCity(name: "旧金山 / 硅谷", englishName: "San Francisco", timeZoneIdentifier: "America/Los_Angeles"),
        WorldClockCity(name: "纽约", englishName: "New York", timeZoneIdentifier: "America/New_York"),
        WorldClockCity(name: "伦敦", englishName: "London", timeZoneIdentifier: "Europe/London"),
        WorldClockCity(name: "东京", englishName: "Tokyo", timeZoneIdentifier: "Asia/Tokyo"),
        WorldClockCity(name: "新加坡", englishName: "Singapore", timeZoneIdentifier: "Asia/Singapore"),
        WorldClockCity(name: "首尔", englishName: "Seoul", timeZoneIdentifier: "Asia/Seoul"),
        WorldClockCity(name: "香港", englishName: "Hong Kong", timeZoneIdentifier: "Asia/Hong_Kong"),
        WorldClockCity(name: "上海 / 北京", englishName: "Shanghai", timeZoneIdentifier: "Asia/Shanghai"),
        WorldClockCity(name: "悉尼", englishName: "Sydney", timeZoneIdentifier: "Australia/Sydney"),
        WorldClockCity(name: "巴黎", englishName: "Paris", timeZoneIdentifier: "Europe/Paris"),
        WorldClockCity(name: "柏林", englishName: "Berlin", timeZoneIdentifier: "Europe/Berlin"),
        WorldClockCity(name: "迪拜", englishName: "Dubai", timeZoneIdentifier: "Asia/Dubai"),
        WorldClockCity(name: "温哥华", englishName: "Vancouver", timeZoneIdentifier: "America/Vancouver"),
        WorldClockCity(name: "芝加哥", englishName: "Chicago", timeZoneIdentifier: "America/Chicago"),
        WorldClockCity(name: "UTC", englishName: "UTC", timeZoneIdentifier: "UTC")
    ]
}

public struct WorldClockReading: Equatable, Sendable {
    public let timeText: String
    public let dayDeltaLabel: String
    public let hourOffsetLabel: String
    public let isDaytime: Bool

    public init(timeText: String, dayDeltaLabel: String, hourOffsetLabel: String, isDaytime: Bool) {
        self.timeText = timeText
        self.dayDeltaLabel = dayDeltaLabel
        self.hourOffsetLabel = hourOffsetLabel
        self.isDaytime = isDaytime
    }
}

public enum WorldClockFormatter {
    public static func reading(
        for city: WorldClockCity,
        at date: Date = Date(),
        localTimeZone: TimeZone = .current,
        use24Hour: Bool = true,
        english: Bool = false
    ) -> WorldClockReading {
        let tz = TimeZone(identifier: city.timeZoneIdentifier) ?? TimeZone(secondsFromGMT: 0)!
        var targetCal = Calendar(identifier: .gregorian)
        targetCal.timeZone = tz
        var localCal = Calendar(identifier: .gregorian)
        localCal.timeZone = localTimeZone

        let fmt = DateFormatter()
        fmt.timeZone = tz
        fmt.dateFormat = use24Hour ? "HH:mm" : "h:mm a"
        let timeText = fmt.string(from: date)

        let targetDay = targetCal.dateComponents([.year, .month, .day], from: date)
        let localDay = localCal.dateComponents([.year, .month, .day], from: date)
        let tKey = (targetDay.year ?? 0) * 10000 + (targetDay.month ?? 0) * 100 + (targetDay.day ?? 0)
        let lKey = (localDay.year ?? 0) * 10000 + (localDay.month ?? 0) * 100 + (localDay.day ?? 0)

        let dayDelta: String
        if tKey > lKey {
            dayDelta = english ? "Tomorrow" : "明日"
        } else if tKey < lKey {
            dayDelta = english ? "Yesterday" : "昨日"
        } else {
            dayDelta = english ? "Today" : "今日"
        }

        let diffSeconds = tz.secondsFromGMT(for: date) - localTimeZone.secondsFromGMT(for: date)
        let diffHours = Double(diffSeconds) / 3600.0
        let offsetLabel: String
        if diffSeconds == 0 {
            offsetLabel = english ? "Local" : "本地"
        } else if diffSeconds % 3600 == 0 {
            offsetLabel = String(format: "%+dh", Int(diffHours))
        } else {
            offsetLabel = String(format: "%+.1fh", diffHours)
        }

        let hour = targetCal.component(.hour, from: date)
        return WorldClockReading(
            timeText: timeText,
            dayDeltaLabel: dayDelta,
            hourOffsetLabel: offsetLabel,
            isDaytime: (6...18).contains(hour)
        )
    }
}

// MARK: - Native Screen Color Picker Formatting

public struct PickedColorRecord: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var red: Double
    public var green: Double
    public var blue: Double
    public var hex: String
    public var rgbText: String
    public var hslText: String
    public var pickedAt: Date

    public init(id: UUID = UUID(), red: Double, green: Double, blue: Double, pickedAt: Date = Date()) {
        self.id = id
        let r = max(0, min(1, red))
        let g = max(0, min(1, green))
        let b = max(0, min(1, blue))
        self.red = r
        self.green = g
        self.blue = b
        let formatted = ColorFormatHelper.format(red: r, green: g, blue: b)
        self.hex = formatted.hex
        self.rgbText = formatted.rgb
        self.hslText = formatted.hsl
        self.pickedAt = pickedAt
    }
}

public enum ColorFormatHelper {
    public static func format(red: Double, green: Double, blue: Double) -> (hex: String, rgb: String, hsl: String) {
        let r = max(0, min(1, red))
        let g = max(0, min(1, green))
        let b = max(0, min(1, blue))
        let ri = Int(round(r * 255.0))
        let gi = Int(round(g * 255.0))
        let bi = Int(round(b * 255.0))

        let hex = String(format: "#%02X%02X%02X", ri, gi, bi)
        let rgb = "rgb(\(ri), \(gi), \(bi))"

        let maxC = max(r, max(g, b))
        let minC = min(r, min(g, b))
        let delta = maxC - minC
        let l = (maxC + minC) / 2.0
        let s: Double
        if delta == 0 {
            s = 0
        } else {
            s = delta / (1.0 - abs(2.0 * l - 1.0))
        }
        var h = 0.0
        if delta != 0 {
            if maxC == r {
                h = 60.0 * (((g - b) / delta).truncatingRemainder(dividingBy: 6.0))
            } else if maxC == g {
                h = 60.0 * (((b - r) / delta) + 2.0)
            } else {
                h = 60.0 * (((r - g) / delta) + 4.0)
            }
        }
        if h < 0 { h += 360.0 }
        let hsl = "hsl(\(Int(round(h))), \(Int(round(s * 100)))%, \(Int(round(l * 100)))%)"
        return (hex, rgb, hsl)
    }
}

// MARK: - ICS (RFC 5545) Calendar Subscriptions & Parser

public struct ICSSubscription: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var urlString: String
    public var colorHex: String
    public var enabled: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        urlString: String,
        colorHex: String = "#A288FF",
        enabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.urlString = urlString
        self.colorHex = colorHex
        self.enabled = enabled
    }
}

public enum ICSParser {
    /// Parses RFC 5545 iCalendar (`.ics`) text into `CalendarEventItem` values,
    /// handling line unfolding, escaping, all-day dates, UTC/TZID timestamps, and meeting link extraction.
    public static func parse(
        _ content: String,
        calendarName: String,
        colorHex: String = "#A288FF"
    ) -> [CalendarEventItem] {
        let unfolded = unfoldLines(content)
        var events: [CalendarEventItem] = []

        var inEvent = false
        var uid = ""
        var summary = ""
        var startDate: Date?
        var endDate: Date?
        var isAllDay = false
        var urlStr: String?
        var location: String?
        var description: String?

        for line in unfolded {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.uppercased() == "BEGIN:VEVENT" {
                inEvent = true
                uid = ""
                summary = ""
                startDate = nil
                endDate = nil
                isAllDay = false
                urlStr = nil
                location = nil
                description = nil
                continue
            }
            if trimmed.uppercased() == "END:VEVENT" {
                if inEvent, let start = startDate, !summary.isEmpty {
                    let resolvedEnd = endDate ?? (isAllDay ? start : start.addingTimeInterval(3600))
                    let meeting = MeetingLinkExtractor.extract(url: urlStr, location: location, notes: description)
                    let id = uid.isEmpty ? "ics-\(calendarName)-\(start.timeIntervalSince1970)-\(summary.hashValue)" : "ics-\(uid)"
                    events.append(CalendarEventItem(
                        id: id,
                        title: summary,
                        startDate: start,
                        endDate: resolvedEnd,
                        isAllDay: isAllDay,
                        calendarName: calendarName,
                        colorHex: colorHex,
                        isLocal: false,
                        meetingURL: meeting?.urlString,
                        meetingProvider: meeting?.providerName
                    ))
                }
                inEvent = false
                continue
            }
            guard inEvent, let colonIdx = line.firstIndex(of: ":") else { continue }
            let header = String(line[..<colonIdx])
            let rawValue = String(line[line.index(after: colonIdx)...])
            let headerParts = header.split(separator: ";").map(String.init)
            let propName = headerParts.first?.uppercased() ?? ""
            let params = Array(headerParts.dropFirst())

            switch propName {
            case "UID":
                uid = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
            case "SUMMARY":
                summary = unescapeICS(rawValue)
            case "LOCATION":
                location = unescapeICS(rawValue)
            case "DESCRIPTION":
                description = unescapeICS(rawValue)
            case "URL":
                urlStr = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
            case "DTSTART":
                if let parsed = parseICSDate(rawValue, params: params) {
                    startDate = parsed.date
                    isAllDay = parsed.isAllDay
                }
            case "DTEND":
                if let parsed = parseICSDate(rawValue, params: params) {
                    endDate = parsed.date
                }
            default:
                break
            }
        }
        return events
    }

    public static func validateSubscriptionURL(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized: String
        if trimmed.lowercased().hasPrefix("webcal://") {
            normalized = "https://" + trimmed.dropFirst("webcal://".count)
        } else {
            normalized = trimmed
        }
        guard let comps = URLComponents(string: normalized),
              comps.scheme?.lowercased() == "https",
              let host = comps.host, !host.isEmpty
        else { return nil }
        return comps.url
    }

    private static func unfoldLines(_ content: String) -> [String] {
        let norm = content.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var result: [String] = []
        for rawLine in norm.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(rawLine)
            if (line.hasPrefix(" ") || line.hasPrefix("\t")), !result.isEmpty {
                result[result.count - 1].append(String(line.dropFirst()))
            } else {
                result.append(line)
            }
        }
        return result
    }

    private static func unescapeICS(_ text: String) -> String {
        text.replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\N", with: "\n")
            .replacingOccurrences(of: "\\,", with: ",")
            .replacingOccurrences(of: "\\;", with: ";")
            .replacingOccurrences(of: "\\\\", with: "\\")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseICSDate(_ raw: String, params: [String]) -> (date: Date, isAllDay: Bool)? {
        let val = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let isDateOnly = params.contains { $0.uppercased() == "VALUE=DATE" } || (val.count == 8 && val.allSatisfy(\.isNumber))

        var tz = TimeZone.current
        if val.hasSuffix("Z") {
            tz = TimeZone(secondsFromGMT: 0)!
        } else if let tzParam = params.first(where: { $0.uppercased().hasPrefix("TZID=") }) {
            let tzID = String(tzParam.dropFirst(5)).trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            if let resolved = TimeZone(identifier: tzID) {
                tz = resolved
            }
        }

        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = tz
        if isDateOnly {
            fmt.dateFormat = "yyyyMMdd"
            guard let d = fmt.date(from: String(val.prefix(8))) else { return nil }
            return (d, true)
        }
        let cleaned = val.hasSuffix("Z") ? String(val.dropLast()) : val
        fmt.dateFormat = "yyyyMMdd'T'HHmmss"
        if let d = fmt.date(from: cleaned) {
            return (d, false)
        }
        return nil
    }
}

// MARK: - SHA256SUMS Parser & Config Backup Envelope

public enum SHA256ChecksumParser {
    /// Extracts the expected lowercase 64-hex SHA-256 digest for `fileName` from a `SHA256SUMS.txt` payload.
    public static func expectedDigest(forFileName fileName: String, in checksumText: String) -> String? {
        for rawLine in checksumText.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let parts = line.split(maxSplits: 1, omittingEmptySubsequences: true, whereSeparator: \.isWhitespace)
            guard parts.count == 2 else { continue }
            let digest = String(parts[0]).lowercased()
            let candidateName = String(parts[1])
                .trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "*"))
            let base = URL(fileURLWithPath: candidateName).lastPathComponent
            if base == fileName && digest.count == 64 && digest.allSatisfy(\.isHexDigit) {
                return digest
            }
        }
        return nil
    }
}

public struct DaozaiBackupEnvelope: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var exportedAt: Date
    public var settings: AppSettings
    public var todos: [TodoItem]
    public var quickNotes: [QuickNoteItem]
    public var localCalendarEvents: [LocalCalendarEvent]

    public init(
        schemaVersion: Int = 1,
        exportedAt: Date = Date(),
        settings: AppSettings,
        todos: [TodoItem],
        quickNotes: [QuickNoteItem],
        localCalendarEvents: [LocalCalendarEvent]
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.settings = settings
        self.todos = todos
        self.quickNotes = quickNotes
        self.localCalendarEvents = localCalendarEvents
    }

    /// Strips any local keychain slot pointers before writing a portable backup file.
    public func sanitizedForExport() -> DaozaiBackupEnvelope {
        var copy = self
        copy.settings.qweatherKeySlot = ""
        return copy
    }
}
