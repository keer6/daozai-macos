import Foundation
import DaozaiCore

private final class QWeatherRedirectBlocker: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

/// Weather client supporting Open-Meteo (default) and optional QWeather (和风天气)
/// with Keychain `X-QW-Api-Key` authentication, redirect blocking, and 5,000/month budget protection.
public final class WeatherService: @unchecked Sendable {
    private let cacheFile = "weather-cache.json"
    private let budgetTracker: QWeatherBudgetTracker
    private let qweatherSession: URLSession
    private let qweatherRedirectDelegate = QWeatherRedirectBlocker()

    private let locationCacheLock = NSLock()
    private var cachedQWeatherLocationQuery: String?
    private var cachedQWeatherLocation: QWeatherLocation?

    public init(budgetTracker: QWeatherBudgetTracker = QWeatherBudgetTracker()) {
        self.budgetTracker = budgetTracker
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 18
        self.qweatherSession = URLSession(configuration: config, delegate: qweatherRedirectDelegate, delegateQueue: nil)
    }

    public func loadCached() -> WeatherSnapshot? {
        DaozaiStorage.load(WeatherSnapshot.self, from: cacheFile)
    }

    public static func qweatherMonthlyUsage(tracker: QWeatherBudgetTracker = QWeatherBudgetTracker()) -> Int {
        tracker.currentUsage()
    }

    public static func saveQWeatherAPIKey(
        _ apiKey: String,
        existingSlot: String = "",
        vault: SecretVault = KeychainSecretVault.shared
    ) throws -> String {
        let validated = try QWeatherHostValidator.validateAPIKey(apiKey).get()
        let trimmedSlot = existingSlot.trimmingCharacters(in: .whitespacesAndNewlines)
        let slot = trimmedSlot.isEmpty ? KeychainSlotGenerator.generateSlotHex() : trimmedSlot
        try vault.save(service: KeychainService.qweather, account: slot, secret: validated)
        return slot
    }

    public func fetchWeather(cityQuery: String) async -> Result<WeatherSnapshot, Error> {
        do {
            let location: ResolvedLocation
            let trimmed = cityQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                location = try await resolveByIP()
            } else {
                location = try await geocodeCity(trimmed)
            }

            let snapshot = try await fetchOpenMeteo(location: location)
            DaozaiStorage.save(snapshot, to: cacheFile)
            return .success(snapshot)
        } catch {
            if var cached = loadCached() {
                cached.isStale = true
                return .success(cached)
            }
            return .failure(error)
        }
    }

    public func fetchWeather(
        cityQuery: String,
        provider: WeatherProviderKind,
        qweatherHost: String,
        qweatherKeySlot: String,
        vault: SecretVault = KeychainSecretVault.shared
    ) async -> Result<WeatherSnapshot, Error> {
        guard provider == .qweather else {
            return await fetchWeather(cityQuery: cityQuery)
        }

        do {
            let host = try QWeatherHostValidator.normalizeHost(qweatherHost).get()
            let slot = qweatherKeySlot.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !slot.isEmpty,
                  let rawKey = vault.load(service: KeychainService.qweather, account: slot)
            else {
                throw QWeatherError.invalidAPIKey
            }
            let apiKey = try QWeatherHostValidator.validateAPIKey(rawKey).get()

            let location = try await resolveQWeatherLocation(
                cityQuery: cityQuery,
                host: host,
                apiKey: apiKey
            )

            let currentData = try await performQWeatherRequest(
                host: host,
                path: String(format: "/weather/v1/current/%.2f/%.2f", location.latitude, location.longitude),
                queryItems: [
                    URLQueryItem(name: "localTime", value: "true"),
                    URLQueryItem(name: "lang", value: "zh")
                ],
                apiKey: apiKey
            )
            let current = try QWeatherParser.parseCurrentWeather(data: currentData, location: location)

            let dailyData = try await performQWeatherRequest(
                host: host,
                path: String(format: "/weather/v1/daily/%.2f/%.2f", location.latitude, location.longitude),
                queryItems: [
                    URLQueryItem(name: "localTime", value: "true"),
                    URLQueryItem(name: "lang", value: "zh"),
                    URLQueryItem(name: "days", value: "7")
                ],
                apiKey: apiKey
            )
            let daily = try QWeatherParser.parseDailyForecast(data: dailyData, location: location)

            // Hourly forecast is fetched opportunistically; failure does not discard current/daily weather.
            var hourly: [WeatherHourForecast] = []
            if let hourlyData = try? await performQWeatherRequest(
                host: host,
                path: String(format: "/weather/v1/hourly/%.2f/%.2f", location.latitude, location.longitude),
                queryItems: [
                    URLQueryItem(name: "localTime", value: "true"),
                    URLQueryItem(name: "lang", value: "zh"),
                    URLQueryItem(name: "hours", value: "24")
                ],
                apiKey: apiKey
            ) {
                hourly = QWeatherParser.parseHourlyForecast(data: hourlyData, location: location)
            }

            let snapshot = QWeatherParser.makeWeatherSnapshot(
                location: location,
                current: current,
                daily: daily,
                hourly: hourly
            )
            DaozaiStorage.save(snapshot, to: cacheFile)
            return .success(snapshot)
        } catch let qwErr as QWeatherError {
            if !qwErr.pausesAutoRetry && qwErr != .invalidHost && qwErr != .invalidAPIKey,
               var cached = loadCached() {
                cached.isStale = true
                return .success(cached)
            }
            return .failure(qwErr)
        } catch {
            if var cached = loadCached() {
                cached.isStale = true
                return .success(cached)
            }
            return .failure(error)
        }
    }

    public func testQWeatherConnection(host: String, apiKey: String) async -> Result<String, Error> {
        do {
            let normalizedHost = try QWeatherHostValidator.normalizeHost(host).get()
            let validatedKey = try QWeatherHostValidator.validateAPIKey(apiKey).get()
            let lookupData = try await performQWeatherRequest(
                host: normalizedHost,
                path: "/geo/v2/city/lookup",
                queryItems: [
                    URLQueryItem(name: "location", value: "北京"),
                    URLQueryItem(name: "number", value: "1"),
                    URLQueryItem(name: "lang", value: "zh")
                ],
                apiKey: validatedKey
            )
            let locations = try QWeatherParser.parseCityLookup(data: lookupData)
            guard let first = locations.first else {
                throw QWeatherError.invalidResponse
            }
            let currentData = try await performQWeatherRequest(
                host: normalizedHost,
                path: String(format: "/weather/v1/current/%.2f/%.2f", first.latitude, first.longitude),
                queryItems: [
                    URLQueryItem(name: "localTime", value: "true"),
                    URLQueryItem(name: "lang", value: "zh")
                ],
                apiKey: validatedKey
            )
            let current = try QWeatherParser.parseCurrentWeather(data: currentData, location: first)
            return .success("连接成功：\(first.name) \(Int(round(current.temperature)))°C")
        } catch {
            return .failure(error)
        }
    }

    // MARK: - QWeather Internals

    private func getCachedLocation(for key: String) -> QWeatherLocation? {
        locationCacheLock.lock()
        defer { locationCacheLock.unlock() }
        return cachedQWeatherLocationQuery == key ? cachedQWeatherLocation : nil
    }

    private func setCachedLocation(_ location: QWeatherLocation, for key: String) {
        locationCacheLock.lock()
        defer { locationCacheLock.unlock() }
        cachedQWeatherLocationQuery = key
        cachedQWeatherLocation = location
    }

    private func resolveQWeatherLocation(
        cityQuery: String,
        host: String,
        apiKey: String
    ) async throws -> QWeatherLocation {
        let trimmed = cityQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let cacheKey = "\(host)|\(trimmed.lowercased())"

        if let cachedHit = getCachedLocation(for: cacheKey) {
            return cachedHit
        }

        let resolved: QWeatherLocation
        if trimmed.isEmpty {
            let ipLoc = try await resolveByIP()
            resolved = QWeatherLocation(
                name: ipLoc.name,
                latitude: ipLoc.latitude,
                longitude: ipLoc.longitude,
                timezoneID: TimeZone.current.identifier
            )
        } else {
            let data = try await performQWeatherRequest(
                host: host,
                path: "/geo/v2/city/lookup",
                queryItems: [
                    URLQueryItem(name: "location", value: trimmed),
                    URLQueryItem(name: "number", value: "10"),
                    URLQueryItem(name: "lang", value: "zh")
                ],
                apiKey: apiKey
            )
            let items = try QWeatherParser.parseCityLookup(data: data)
            guard let first = items.first else {
                throw WeatherError.cityNotFound(trimmed)
            }
            resolved = first
        }

        setCachedLocation(resolved, for: cacheKey)
        return resolved
    }

    private func performQWeatherRequest(
        host: String,
        path: String,
        queryItems: [URLQueryItem],
        apiKey: String
    ) async throws -> Data {
        try budgetTracker.reserveAttempt()

        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = host
        comps.path = path
        comps.queryItems = queryItems
        guard let url = comps.url else {
            throw QWeatherError.invalidHost
        }

        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        request.setValue(apiKey, forHTTPHeaderField: "X-QW-Api-Key")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let bytesStream: URLSession.AsyncBytes
        let response: URLResponse
        do {
            (bytesStream, response) = try await qweatherSession.bytes(for: request)
        } catch {
            throw QWeatherError.networkError
        }

        guard let http = response as? HTTPURLResponse else {
            throw QWeatherError.invalidResponse
        }
        switch http.statusCode {
        case 200:
            break
        case 401, 402, 403:
            throw QWeatherError.authFailed
        case 429:
            throw QWeatherError.rateLimited
        default:
            throw QWeatherError.invalidResponse
        }

        let maxBytes = 1_048_576
        if http.expectedContentLength > Int64(maxBytes) {
            throw QWeatherError.invalidResponse
        }
        var buffer = Data()
        for try await byte in bytesStream {
            if buffer.count >= maxBytes {
                throw QWeatherError.invalidResponse
            }
            buffer.append(byte)
        }
        return buffer
    }

    // MARK: - Open-Meteo & IP Geolocation

    private func resolveByIP() async throws -> ResolvedLocation {
        // Primary: ipwho.is (same as original Daozai)
        if let url = URL(string: "https://ipwho.is/") {
            var req = URLRequest(url: url, timeoutInterval: 8)
            req.setValue("DaozaiMac/1.0", forHTTPHeaderField: "User-Agent")
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               (resp as? HTTPURLResponse)?.statusCode == 200,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               (json["success"] as? Bool) != false,
               let lat = json["latitude"] as? Double,
               let lon = json["longitude"] as? Double {
                let city = (json["city"] as? String) ?? (json["region"] as? String) ?? "本地"
                return ResolvedLocation(name: city, latitude: lat, longitude: lon)
            }
        }

        // Fallback: freeipapi.com
        if let url = URL(string: "https://freeipapi.com/api/json") {
            let req = URLRequest(url: url, timeoutInterval: 8)
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               (resp as? HTTPURLResponse)?.statusCode == 200,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let lat = json["latitude"] as? Double,
               let lon = json["longitude"] as? Double {
                let city = (json["cityName"] as? String) ?? "本地"
                return ResolvedLocation(name: city, latitude: lat, longitude: lon)
            }
        }

        throw WeatherError.locationUnavailable
    }

    private func geocodeCity(_ query: String) async throws -> ResolvedLocation {
        var comps = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        comps.queryItems = [
            URLQueryItem(name: "name", value: query),
            URLQueryItem(name: "count", value: "1"),
            URLQueryItem(name: "language", value: "zh"),
            URLQueryItem(name: "format", value: "json")
        ]
        guard let url = comps.url else { throw WeatherError.invalidURL }
        let req = URLRequest(url: url, timeoutInterval: 8)
        let (data, _) = try await URLSession.shared.data(for: req)
        let decoded = try JSONDecoder().decode(GeocodingResponse.self, from: data)
        guard let first = decoded.results?.first else {
            throw WeatherError.cityNotFound(query)
        }
        return ResolvedLocation(name: first.name, latitude: first.latitude, longitude: first.longitude)
    }

    private func fetchOpenMeteo(location: ResolvedLocation) async throws -> WeatherSnapshot {
        var comps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        comps.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", location.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", location.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m"),
            URLQueryItem(name: "hourly", value: "temperature_2m,weather_code,precipitation_probability,is_day"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,precipitation_probability_max"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "7"),
            URLQueryItem(name: "forecast_hours", value: "24")
        ]
        guard let url = comps.url else { throw WeatherError.invalidURL }
        let req = URLRequest(url: url, timeoutInterval: 10)
        let (data, _) = try await URLSession.shared.data(for: req)
        let resp = try JSONDecoder().decode(OpenMeteoResponse.self, from: data)

        let weekdayNames = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        let isoDay = DateFormatter()
        isoDay.dateFormat = "yyyy-MM-dd"
        let shortMD = DateFormatter()
        shortMD.dateFormat = "MM/dd"

        var dailyForecasts: [WeatherDayForecast] = []
        let count = min(
            resp.daily.time.count,
            resp.daily.temperature2mMax.count,
            resp.daily.temperature2mMin.count,
            resp.daily.weatherCode.count
        )
        for i in 0..<count {
            let dateStr = resp.daily.time[i]
            let parsedDate = isoDay.date(from: dateStr)
            let label: String
            if i == 0 {
                label = "今天"
            } else if i == 1 {
                label = "明天"
            } else if let d = parsedDate {
                let wd = Calendar.current.component(.weekday, from: d)
                label = weekdayNames[max(0, min(6, wd - 1))]
            } else {
                label = dateStr
            }
            let md = parsedDate.map { shortMD.string(from: $0) } ?? String(dateStr.suffix(5))
            let rain = (resp.daily.precipitationProbabilityMax?.indices.contains(i) == true)
                ? (resp.daily.precipitationProbabilityMax?[i] ?? 0)
                : 0
            dailyForecasts.append(WeatherDayForecast(
                label: label,
                dateText: md,
                high: resp.daily.temperature2mMax[i],
                low: resp.daily.temperature2mMin[i],
                wmoCode: resp.daily.weatherCode[i],
                rainProbability: rain
            ))
        }

        let sunriseText = extractHHMM(resp.daily.sunrise?.first)
        let sunsetText = extractHHMM(resp.daily.sunset?.first)

        var hourlyForecasts: [WeatherHourForecast] = []
        if let h = resp.hourly {
            let hCount = min(h.time.count, h.temperature2m.count, h.weatherCode.count)
            for i in 0..<min(24, hCount) {
                let iso = h.time[i]
                let hhmm = extractHHMM(iso)
                let hourNum = Int(hhmm.prefix(2)) ?? i
                let isDay = (h.isDay?.indices.contains(i) == true) ? ((h.isDay?[i] ?? 1) != 0) : (6...18).contains(hourNum)
                let rain = (h.precipitationProbability?.indices.contains(i) == true) ? (h.precipitationProbability?[i] ?? 0) : 0
                hourlyForecasts.append(WeatherHourForecast(
                    timeISO: iso,
                    hour: hourNum,
                    timeLabel: hhmm,
                    temperature: h.temperature2m[i],
                    wmoCode: h.weatherCode[i],
                    isDay: isDay,
                    rainProbability: rain
                ))
            }
        }

        return WeatherSnapshot(
            cityName: location.name,
            temperature: resp.current.temperature2m,
            apparentTemperature: resp.current.apparentTemperature,
            humidity: resp.current.relativeHumidity2m,
            windSpeedKmh: resp.current.windSpeed10m,
            wmoCode: resp.current.weatherCode,
            isDay: resp.current.isDay != 0,
            sunriseText: sunriseText,
            sunsetText: sunsetText,
            daily: dailyForecasts,
            hourly: hourlyForecasts,
            updatedAt: Date(),
            isStale: false
        )
    }

    private func extractHHMM(_ iso: String?) -> String {
        guard let iso, let tIndex = iso.firstIndex(of: "T") else { return "--:--" }
        let afterT = iso[iso.index(after: tIndex)...]
        return String(afterT.prefix(5))
    }
}

private struct ResolvedLocation {
    let name: String
    let latitude: Double
    let longitude: Double
}

private enum WeatherError: LocalizedError {
    case invalidURL
    case locationUnavailable
    case cityNotFound(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "天气请求地址无效"
        case .locationUnavailable: return "自动定位失败，请在设置中手动填写城市"
        case .cityNotFound(let city): return "未找到城市「\(city)」"
        }
    }
}

private struct GeocodingResponse: Decodable {
    struct Item: Decodable {
        let name: String
        let latitude: Double
        let longitude: Double
    }
    let results: [Item]?
}

private struct OpenMeteoResponse: Decodable {
    struct Current: Decodable {
        let temperature2m: Double
        let relativeHumidity2m: Int
        let apparentTemperature: Double
        let isDay: Int
        let weatherCode: Int
        let windSpeed10m: Double

        enum CodingKeys: String, CodingKey {
            case temperature2m = "temperature_2m"
            case relativeHumidity2m = "relative_humidity_2m"
            case apparentTemperature = "apparent_temperature"
            case isDay = "is_day"
            case weatherCode = "weather_code"
            case windSpeed10m = "wind_speed_10m"
        }
    }

    struct Daily: Decodable {
        let time: [String]
        let weatherCode: [Int]
        let temperature2mMax: [Double]
        let temperature2mMin: [Double]
        let sunrise: [String]?
        let sunset: [String]?
        let precipitationProbabilityMax: [Int]?

        enum CodingKeys: String, CodingKey {
            case time
            case weatherCode = "weather_code"
            case temperature2mMax = "temperature_2m_max"
            case temperature2mMin = "temperature_2m_min"
            case sunrise
            case sunset
            case precipitationProbabilityMax = "precipitation_probability_max"
        }
    }

    struct Hourly: Decodable {
        let time: [String]
        let temperature2m: [Double]
        let weatherCode: [Int]
        let precipitationProbability: [Int]?
        let isDay: [Int]?

        enum CodingKeys: String, CodingKey {
            case time
            case temperature2m = "temperature_2m"
            case weatherCode = "weather_code"
            case precipitationProbability = "precipitation_probability"
            case isDay = "is_day"
        }
    }

    let current: Current
    let hourly: Hourly?
    let daily: Daily
}
