import Foundation

// MARK: - Errors & Host Validation

public enum QWeatherError: Error, LocalizedError, Equatable, Sendable {
    case invalidHost
    case invalidAPIKey
    case authFailed
    case rateLimited
    case monthlyLimitReached
    case networkError
    case invalidResponse
    case storageError
    case disabled

    public var errorDescription: String? {
        switch self {
        case .invalidHost:
            return "请填写官方 qweatherapi.com 专属域名，不含路径、端口或其他参数。"
        case .invalidAPIKey:
            return "请填写有效的和风天气 API Key。"
        case .authFailed:
            return "凭据被拒绝，请检查 Host、Key 和 API 权限。"
        case .rateLimited:
            return "和风请求过于频繁，已暂停自动重试，请稍后手动刷新。"
        case .monthlyLimitReached:
            return "本机本月已达 5,000 次上限，已停止和风请求；可切回 Open-Meteo。"
        case .networkError:
            return "无法连接和风天气，请检查网络后重试。"
        case .invalidResponse:
            return "和风返回的数据无效或暂不可用。"
        case .storageError:
            return "无法安全保存配置或请求计数，已停止请求。"
        case .disabled:
            return "天气模块已关闭，请先在页面模块中开启。"
        }
    }

    public var pausesAutoRetry: Bool {
        switch self {
        case .authFailed, .rateLimited, .monthlyLimitReached, .storageError:
            return true
        default:
            return false
        }
    }
}

public enum QWeatherHostValidator {
    /// Normalizes and enforces a dedicated `*.qweatherapi.com` hostname (no scheme/path/port/query/userinfo).
    public static func normalizeHost(_ raw: String) -> Result<String, QWeatherError> {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return .failure(.invalidHost) }
        let host = trimmed.hasPrefix("https://") ? String(trimmed.dropFirst("https://".count)) : trimmed
        guard host.count <= 253, host.hasSuffix(".qweatherapi.com") else {
            return .failure(.invalidHost)
        }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        let validLabels = labels.allSatisfy { label in
            guard !label.isEmpty, label.count <= 63 else { return false }
            let bytes = Array(label.utf8)
            guard let first = bytes.first, let last = bytes.last,
                  isASCIIAlnum(first), isASCIIAlnum(last)
            else {
                return false
            }
            return bytes.allSatisfy { isASCIIAlnum($0) || $0 == 45 }
        }
        return validLabels ? .success(host) : .failure(.invalidHost)
    }

    public static func validateAPIKey(_ raw: String) -> Result<String, QWeatherError> {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed.utf8.allSatisfy({ $0 > 32 && $0 < 127 })
        else {
            return .failure(.invalidAPIKey)
        }
        return .success(trimmed)
    }

    private static func isASCIIAlnum(_ b: UInt8) -> Bool {
        (b >= 48 && b <= 57) || (b >= 97 && b <= 122)
    }
}

// MARK: - Monthly Budget Tracker

public struct QWeatherUsageRecord: Codable, Equatable, Sendable {
    public var month: String
    public var attempts: Int

    public init(month: String = "", attempts: Int = 0) {
        self.month = month
        self.attempts = attempts
    }
}

public final class QWeatherBudgetTracker: @unchecked Sendable {
    public static let monthlyLimit = 5000

    private let fileURL: URL
    private let lock = NSLock()

    public init(fileURL: URL = DaozaiStorage.fileURL("qweather-usage.json")) {
        self.fileURL = fileURL
    }

    public static func monthKey(for date: Date = Date(), calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", comps.year ?? 0, comps.month ?? 0)
    }

    @discardableResult
    public func reserveAttempt(month: String? = nil) throws -> Int {
        let targetMonth = month ?? Self.monthKey()
        lock.lock()
        defer { lock.unlock() }

        let dir = fileURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            throw QWeatherError.storageError
        }

        var record: QWeatherUsageRecord
        if FileManager.default.fileExists(atPath: fileURL.path) {
            guard let data = try? Data(contentsOf: fileURL),
                  let decoded = try? JSONDecoder().decode(QWeatherUsageRecord.self, from: data)
            else {
                throw QWeatherError.storageError
            }
            record = decoded
        } else {
            record = QWeatherUsageRecord(month: targetMonth, attempts: 0)
        }

        if record.month != targetMonth {
            record = QWeatherUsageRecord(month: targetMonth, attempts: 0)
        }
        if record.attempts >= Self.monthlyLimit {
            throw QWeatherError.monthlyLimitReached
        }
        record.attempts += 1

        guard let encoded = try? JSONEncoder().encode(record) else {
            throw QWeatherError.storageError
        }
        do {
            try encoded.write(to: fileURL, options: .atomic)
        } catch {
            throw QWeatherError.storageError
        }
        return record.attempts
    }

    public func currentUsage(month: String? = nil) -> Int {
        let targetMonth = month ?? Self.monthKey()
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(QWeatherUsageRecord.self, from: data),
              decoded.month == targetMonth
        else {
            return 0
        }
        return decoded.attempts
    }
}

// MARK: - Location & Response Parsing

public struct QWeatherLocation: Codable, Equatable, Sendable {
    public var name: String
    public var region: String
    public var latitude: Double
    public var longitude: Double
    public var timezoneID: String

    public init(name: String, region: String = "", latitude: Double, longitude: Double, timezoneID: String = "Asia/Shanghai") {
        self.name = name
        self.region = region
        self.latitude = latitude
        self.longitude = longitude
        self.timezoneID = timezoneID
    }

    public var isValid: Bool {
        (-90.0...90.0).contains(latitude)
            && (-180.0...180.0).contains(longitude)
            && TimeZone(identifier: timezoneID) != nil
    }
}

public struct QWeatherCurrentData: Equatable, Sendable {
    public var temperature: Double
    public var apparentTemperature: Double
    public var humidity: Int
    public var windSpeedKmh: Double
    public var wmoCode: Int
    public var isDay: Bool
    public var validAt: Date
}

public struct QWeatherDailyData: Equatable, Sendable {
    public var days: [WeatherDayForecast]
    public var sunriseText: String
    public var sunsetText: String
    public var sunriseDate: Date?
    public var sunsetDate: Date?
}

public enum QWeatherParser {
    public static func wmoCode(fromQWeatherCode code: String) -> Int {
        switch Int(code) ?? 999 {
        case 100, 150: return 0
        case 101, 102, 103, 151, 152, 153: return 2
        case 104: return 3
        case 300, 350: return 80
        case 301, 351: return 81
        case 302: return 95
        case 303: return 97
        case 304: return 99
        case 305, 314, 399: return 61
        case 306, 315: return 63
        case 307, 308, 310...312, 316...318: return 65
        case 309: return 51
        case 313: return 66
        case 400, 408, 499: return 71
        case 401, 409: return 73
        case 402, 403, 410: return 75
        case 404...406: return 77
        case 407, 457: return 85
        case 500...515: return 45
        default: return 3
        }
    }

    public static func parseCityLookup(data: Data) throws -> [QWeatherLocation] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw QWeatherError.invalidResponse
        }
        try checkResponseCode(root)
        let rows = root["location"] as? [[String: Any]] ?? []
        return rows.compactMap { row in
            guard let name = row["name"] as? String,
                  let latStr = row["lat"] as? String, let lat = Double(latStr),
                  let lonStr = row["lon"] as? String, let lon = Double(lonStr),
                  let tz = row["tz"] as? String
            else { return nil }
            let region = ["adm1", "adm2"].compactMap { row[$0] as? String }.filter { !$0.isEmpty }.joined(separator: " · ")
            let loc = QWeatherLocation(name: name, region: region, latitude: lat, longitude: lon, timezoneID: tz)
            return loc.isValid ? loc : nil
        }
    }

    public static func parseCurrentWeather(
        data: Data,
        location: QWeatherLocation,
        now: Date = Date()
    ) throws -> QWeatherCurrentData {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tz = TimeZone(identifier: location.timezoneID)
        else {
            throw QWeatherError.invalidResponse
        }
        try checkResponseCode(root)

        guard let validAt = parseQWeatherTimestamp(root["validTime"] as? String),
              let temp = parseTemperature(root["temperature"] as? [String: Any])
        else {
            throw QWeatherError.invalidResponse
        }

        let feels = parseTemperature(root["feelsLike"] as? [String: Any]) ?? temp
        let humidity: Int
        if let hum = root["humidity"] as? Double, (0.0...1.0).contains(hum) {
            humidity = Int((hum * 100.0).rounded())
        } else {
            humidity = 0
        }

        let windSpeedKmh: Double
        if let windObj = root["wind"] as? [String: Any],
           let speedObj = windObj["speed"] as? [String: Any],
           let speedVal = speedObj["value"] as? Double,
           let unit = speedObj["unit"] as? String {
            switch unit {
            case "m/s": windSpeedKmh = speedVal * 3.6
            case "km/h": windSpeedKmh = speedVal
            default: windSpeedKmh = 0
            }
        } else {
            windSpeedKmh = 0
        }

        let conditionObj = root["condition"] as? [String: Any]
        let rawCode = conditionObj?["code"] as? String ?? "999"
        let wmo = wmoCode(fromQWeatherCode: rawCode)

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let hour = cal.component(.hour, from: validAt)
        let isDay = (6..<18).contains(hour)

        return QWeatherCurrentData(
            temperature: temp,
            apparentTemperature: feels,
            humidity: humidity,
            windSpeedKmh: windSpeedKmh,
            wmoCode: wmo,
            isDay: isDay,
            validAt: min(now, validAt)
        )
    }

    public static func parseDailyForecast(
        data: Data,
        location: QWeatherLocation,
        now: Date = Date()
    ) throws -> QWeatherDailyData {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tz = TimeZone(identifier: location.timezoneID)
        else {
            throw QWeatherError.invalidResponse
        }
        try checkResponseCode(root)
        guard let rows = root["days"] as? [[String: Any]] else {
            throw QWeatherError.invalidResponse
        }

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let todayStart = cal.startOfDay(for: now)

        let dateFmt = DateFormatter()
        dateFmt.calendar = cal
        dateFmt.timeZone = tz
        dateFmt.dateFormat = "yyyy-MM-dd"

        let hhmmFmt = DateFormatter()
        hhmmFmt.calendar = cal
        hhmmFmt.timeZone = tz
        hhmmFmt.dateFormat = "HH:mm"

        let weekdayNames = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]

        var days: [WeatherDayForecast] = []
        var sunriseText = "06:30"
        var sunsetText = "18:00"
        var sunriseDate: Date?
        var sunsetDate: Date?

        for row in rows {
            guard let startDate = parseQWeatherTimestamp(row["forecastStartTime"] as? String),
                  let maxTemp = parseTemperature(row["temperatureMax"] as? [String: Any]),
                  let minTemp = parseTemperature(row["temperatureMin"] as? [String: Any])
            else {
                throw QWeatherError.invalidResponse
            }
            let astro = row["astro"] as? [String: Any]
            let rise = parseQWeatherTimestamp(astro?["sunrise"] as? String)
            let set = parseQWeatherTimestamp(astro?["sunset"] as? String)

            let refDate = rise ?? startDate
            let dayStart = cal.startOfDay(for: refDate)
            if dayStart < todayStart { continue }

            let isToday = dayStart == todayStart
            if isToday, let rise, let set, rise < set {
                sunriseDate = rise
                sunsetDate = set
                sunriseText = hhmmFmt.string(from: rise)
                sunsetText = hhmmFmt.string(from: set)
            }

            let daytime = row["daytime"] as? [String: Any]
            let nighttime = row["nighttime"] as? [String: Any]
            let dayCond = daytime?["condition"] as? [String: Any]
            let wmo = wmoCode(fromQWeatherCode: (dayCond?["code"] as? String) ?? "999")

            let dayProb = ((daytime?["precipitation"] as? [String: Any])?["probability"] as? Double).flatMap { (0.0...1.0).contains($0) ? $0 : nil } ?? 0
            let nightProb = ((nighttime?["precipitation"] as? [String: Any])?["probability"] as? Double).flatMap { (0.0...1.0).contains($0) ? $0 : nil } ?? 0
            let rainPct = Int((max(dayProb, nightProb) * 100.0).rounded())

            let weekday = cal.component(.weekday, from: dayStart) // 1 = Sun ... 7 = Sat
            let label = isToday ? "今天" : weekdayNames[(weekday - 1) % 7]

            days.append(WeatherDayForecast(
                label: label,
                dateText: dateFmt.string(from: dayStart),
                high: maxTemp,
                low: minTemp,
                wmoCode: wmo,
                rainProbability: rainPct
            ))
        }

        guard !days.isEmpty else {
            throw QWeatherError.invalidResponse
        }

        return QWeatherDailyData(
            days: Array(days.prefix(7)),
            sunriseText: sunriseText,
            sunsetText: sunsetText,
            sunriseDate: sunriseDate,
            sunsetDate: sunsetDate
        )
    }

    public static func parseHourlyForecast(
        data: Data,
        location: QWeatherLocation
    ) -> [WeatherHourForecast] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tz = TimeZone(identifier: location.timezoneID),
              let rows = root["hours"] as? [[String: Any]]
        else {
            return []
        }

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz

        let isoFmt = ISO8601DateFormatter()
        isoFmt.timeZone = tz

        var items: [WeatherHourForecast] = []
        var seenTimestamps = Set<TimeInterval>()

        for row in rows {
            guard let date = parseQWeatherTimestamp(row["forecastTime"] as? String) else { continue }
            guard seenTimestamps.insert(date.timeIntervalSince1970).inserted else { continue }
            guard let temp = parseTemperature(row["temperature"] as? [String: Any]) else { continue }

            let hour = cal.component(.hour, from: date)
            let rawCode = (row["condition"] as? [String: Any])?["code"] as? String
            let wmo = (rawCode != nil && rawCode != "999") ? wmoCode(fromQWeatherCode: rawCode!) : 3
            let isDay: Bool
            switch rawCode {
            case "100", "101", "102", "103", "300", "301", "407": isDay = true
            case "150", "151", "152", "153", "350", "351", "457": isDay = false
            default: isDay = (6..<18).contains(hour)
            }

            let prob = ((row["precipitation"] as? [String: Any])?["probability"] as? Double)
                .flatMap { (0.0...1.0).contains($0) ? Int(($0 * 100.0).rounded()) : nil } ?? 0

            items.append(WeatherHourForecast(
                timeISO: isoFmt.string(from: date),
                hour: hour,
                timeLabel: String(format: "%02d:00", hour),
                temperature: temp,
                wmoCode: wmo,
                isDay: isDay,
                rainProbability: prob
            ))
        }

        items.sort { $0.timeISO < $1.timeISO }
        return Array(items.prefix(24))
    }

    public static func makeWeatherSnapshot(
        location: QWeatherLocation,
        current: QWeatherCurrentData,
        daily: QWeatherDailyData?,
        hourly: [WeatherHourForecast] = [],
        now: Date = Date()
    ) -> WeatherSnapshot {
        let isDay: Bool
        if let sr = daily?.sunriseDate, let ss = daily?.sunsetDate {
            isDay = now >= sr && now < ss
        } else {
            isDay = current.isDay
        }

        return WeatherSnapshot(
            cityName: location.name,
            temperature: current.temperature,
            apparentTemperature: current.apparentTemperature,
            humidity: current.humidity,
            windSpeedKmh: current.windSpeedKmh,
            wmoCode: current.wmoCode,
            isDay: isDay,
            sunriseText: daily?.sunriseText ?? "06:30",
            sunsetText: daily?.sunsetText ?? "18:00",
            daily: daily?.days ?? [],
            hourly: hourly,
            updatedAt: current.validAt,
            isStale: false
        )
    }

    // MARK: Private Helpers

    private static func checkResponseCode(_ root: [String: Any]) throws {
        guard let code = root["code"] as? String else { return }
        switch code {
        case "200", "404": return
        case "401", "402", "403": throw QWeatherError.authFailed
        case "429": throw QWeatherError.rateLimited
        default: throw QWeatherError.invalidResponse
        }
    }

    public static func parseTemperature(_ obj: [String: Any]?) -> Double? {
        guard let obj,
              let value = obj["value"] as? Double, value.isFinite,
              let unit = obj["unit"] as? String
        else { return nil }
        switch unit {
        case "°C": return value
        case "K": return value - 273.15
        case "°F": return (value - 32.0) / 1.8
        default: return nil
        }
    }

    public static func parseQWeatherTimestamp(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = isoFrac.date(from: trimmed) { return d }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: trimmed) { return d }

        // Handle minute-precision ISO timestamps like `2026-11-14T10:00Z`, `2026-11-14T18:00+08:00`, `2026-11-14T18:00+0800`.
        let formats = [
            "yyyy-MM-dd'T'HH:mmXXXXX",
            "yyyy-MM-dd'T'HH:mmZ",
            "yyyy-MM-dd'T'HH:mm:ssXXXXX",
            "yyyy-MM-dd'T'HH:mm:ssZ"
        ]
        for format in formats {
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = format
            if let d = df.date(from: trimmed) { return d }
        }
        return nil
    }
}
