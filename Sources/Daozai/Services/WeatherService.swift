import Foundation
import DaozaiCore

/// Real Open-Meteo weather client with IP geolocation, Chinese/English city search, and offline caching.
public final class WeatherService: @unchecked Sendable {
    private let cacheFile = "weather-cache.json"

    public init() {}

    public func loadCached() -> WeatherSnapshot? {
        DaozaiStorage.load(WeatherSnapshot.self, from: cacheFile)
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
