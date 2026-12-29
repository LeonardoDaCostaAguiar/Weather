import Foundation

enum WeatherError: LocalizedError {
    case cityNotFound
    case invalidURL
    case badResponse
    case offline
    case timedOut

    var errorDescription: String? {
        switch self {
        case .cityNotFound: WeatherLocalization.string("weather.error.cityNotFound")
        case .invalidURL: WeatherLocalization.string("weather.error.invalidURL")
        case .badResponse: WeatherLocalization.string("weather.error.badResponse")
        case .offline: WeatherLocalization.string("weather.error.offline")
        case .timedOut: WeatherLocalization.string("weather.error.timedOut")
        }
    }

    static func userMessage(for error: Error) -> String {
        if let weatherError = error as? WeatherError {
            return weatherError.errorDescription ?? WeatherLocalization.string("weather.error.badResponse")
        }
        if let localized = error as? LocalizedError, let description = localized.errorDescription {
            return description
        }
        return WeatherLocalization.string("weather.error.badResponse")
    }
}

protocol WeatherServicing {
    func searchLocations(named city: String) async throws -> [Location]
    func fetchWeather(for city: String) async throws -> CityWeather
    func fetchWeather(at location: Location) async throws -> CityWeather
    func fetchRainConfidence(at location: Location) async throws -> RainConfidenceForecast
    func fetchAirQuality(at location: Location) async throws -> AirQuality
    func fetchInmetAlerts(at location: Location) async throws -> [InmetAlert]
}

struct WeatherService: WeatherServicing {

    var session: URLSession = .shared
    var usesRainConfidenceCache = true
    var rainConfidenceCacheDefaults: UserDefaults? = nil

    private var cacheDefaults: UserDefaults? {
        rainConfidenceCacheDefaults ?? UserDefaults(suiteName: WidgetWeatherSnapshot.appGroupIdentifier)
    }

    static func isValidCoordinate(latitude: Double, longitude: Double) -> Bool {
        RainConfidenceCache.isValidCoordinate(latitude: latitude, longitude: longitude)
    }

    func searchLocations(named city: String) async throws -> [Location] {
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        components?.queryItems = [
            URLQueryItem(name: "name", value: city),
            URLQueryItem(name: "count", value: "5"),
            URLQueryItem(name: "language", value: Self.apiLanguageCode)
        ]
        guard let url = components?.url else { throw WeatherError.invalidURL }

        let response: GeocodingResponse = try await request(url)
        let locations = (response.results ?? []).filter {
            Self.isValidCoordinate(latitude: $0.latitude, longitude: $0.longitude)
        }
        guard !locations.isEmpty else { throw WeatherError.cityNotFound }
        return locations
    }

    func fetchWeather(for city: String) async throws -> CityWeather {
        let locations = try await searchLocations(named: city)
        guard let firstLocation = locations.first else { throw WeatherError.cityNotFound }
        return try await fetchWeather(at: firstLocation)
    }

    func fetchWeather(at location: Location) async throws -> CityWeather {
        guard Self.isValidCoordinate(latitude: location.latitude, longitude: location.longitude) else {
            throw WeatherError.badResponse
        }
        let forecast = try await fetchForecast(for: location)
        guard forecast.current.temperature.isFinite,
              forecast.current.apparentTemperature.isFinite,
              forecast.current.windSpeed.isFinite else {
            throw WeatherError.badResponse
        }
        let current = ForecastResponse.Current(
            time: forecast.current.time,
            temperature: forecast.current.temperature,
            apparentTemperature: forecast.current.apparentTemperature,
            humidity: Swift.min(Swift.max(forecast.current.humidity, 0), 100),
            windSpeed: Swift.max(forecast.current.windSpeed, 0),
            weatherCode: forecast.current.weatherCode,
            isDay: forecast.current.isDay,
            windGusts: forecast.current.windGusts.flatMap { $0.isFinite ? Swift.min(Swift.max($0, 0), 500) : nil },
            dewPoint: forecast.current.dewPoint.flatMap { $0.isFinite ? Swift.min(Swift.max($0, -60), 60) : nil }
        )
        let uvIndexMax = (forecast.daily.uvIndexMax?.first ?? nil)
            .flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }

        return CityWeather(
            cityName: location.name,
            current: current,
            days: try makeDays(from: forecast.daily),
            latitude: location.latitude,
            longitude: location.longitude,
            region: location.admin1,
            country: location.country,
            hours: makeHours(from: forecast),
            uvIndexMax: uvIndexMax,
            sunset: forecast.daily.sunset?.first ?? nil
        )
    }

    func fetchRainConfidence(at location: Location) async throws -> RainConfidenceForecast {
        guard Self.isValidCoordinate(latitude: location.latitude, longitude: location.longitude) else {
            throw WeatherError.badResponse
        }
        if usesRainConfidenceCache,
           let cached = RainConfidenceCache.load(latitude: location.latitude, longitude: location.longitude, defaults: cacheDefaults) {
            return cached
        }
        var components = URLComponents(string: "https://ensemble-api.open-meteo.com/v1/ensemble")
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: "\(location.latitude)"),
            URLQueryItem(name: "longitude", value: "\(location.longitude)"),
            URLQueryItem(name: "hourly", value: "precipitation"),
            URLQueryItem(name: "models", value: "ecmwf_ifs025"),
            URLQueryItem(name: "forecast_days", value: "3"),
            URLQueryItem(name: "timezone", value: "auto")
        ]
        guard let url = components?.url else { throw WeatherError.invalidURL }
        do {
            let data = try await requestData(url)
            let forecast = try RainConfidenceAnalyzer.makeForecast(from: data)
            if usesRainConfidenceCache {
                RainConfidenceCache.save(forecast, latitude: location.latitude, longitude: location.longitude, defaults: cacheDefaults)
            }
            return forecast
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if usesRainConfidenceCache,
               let stale = RainConfidenceCache.loadStale(latitude: location.latitude, longitude: location.longitude, defaults: cacheDefaults) {
                return stale
            }
            throw error
        }
    }

    func fetchAirQuality(at location: Location) async throws -> AirQuality {
        guard Self.isValidCoordinate(latitude: location.latitude, longitude: location.longitude) else {
            throw WeatherError.badResponse
        }
        var components = URLComponents(string: "https://air-quality-api.open-meteo.com/v1/air-quality")
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: "\(location.latitude)"),
            URLQueryItem(name: "longitude", value: "\(location.longitude)"),
            URLQueryItem(name: "current", value: "european_aqi,pm2_5"),
            URLQueryItem(name: "timezone", value: "auto")
        ]
        guard let url = components?.url else { throw WeatherError.invalidURL }
        let response: AirQualityResponse = try await request(url)
        return AirQuality(
            europeanAQI: response.current.europeanAQI.flatMap { value in
                value.isFinite ? Int(Swift.min(Swift.max(value, 0), 500).rounded()) : nil
            },
            pm25: response.current.pm25.flatMap { value in
                value.isFinite ? Swift.max(value, 0) : nil
            }
        )
    }

    func makeHours(from forecast: ForecastResponse) -> [HourForecast] {
        guard let hourly = forecast.hourly,
              hourly.temperature.count == hourly.time.count,
              hourly.weatherCode.count == hourly.time.count,
              let currentTime = forecast.current.time,
              Self.isValidHourTimestamp(currentTime) else { return [] }
        let currentHour = String(currentTime.prefix(13))
        guard let startIndex = hourly.time.firstIndex(where: {
            Self.isValidHourTimestamp($0) && String($0.prefix(13)) >= currentHour
        }) else { return [] }
        var seenIDs: Set<String> = []
        return hourly.time.indices.dropFirst(startIndex).compactMap { i -> HourForecast? in
            guard hourly.temperature[i].isFinite,
                  Self.isValidHourTimestamp(hourly.time[i]),
                  seenIDs.insert(hourly.time[i]).inserted else { return nil }
            return HourForecast(
                id: hourly.time[i],
                temperature: hourly.temperature[i],
                condition: WeatherCondition(code: hourly.weatherCode[i]),
                precipitationProbability: hourly.precipitationProbability
                    .flatMap { $0.indices.contains(i) ? $0[i] : nil }
                    .map { Swift.min(Swift.max($0, 0), 100) }
            )
        }.prefix(24).map { $0 }
    }

    private static func isValidHourTimestamp(_ timestamp: String) -> Bool {
        let characters = Array(timestamp)
        guard characters.count >= 13, characters[4] == "-", characters[7] == "-", characters[10] == "T" else {
            return false
        }
        return [0, 1, 2, 3, 5, 6, 8, 9, 11, 12].allSatisfy { characters[$0].isNumber }
    }

    private func fetchForecast(for location: Location) async throws -> ForecastResponse {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: "\(location.latitude)"),
            URLQueryItem(name: "longitude", value: "\(location.longitude)"),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,wind_gusts_10m,dew_point_2m,weather_code,is_day"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,uv_index_max,precipitation_probability_max,precipitation_sum,sunset"),
            URLQueryItem(name: "hourly", value: "temperature_2m,weather_code,precipitation_probability"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "5")
        ]
        guard let url = components?.url else { throw WeatherError.invalidURL }
        return try await request(url)
    }

    private func requestData(_ url: URL) async throws -> Data {
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw WeatherError.badResponse
            }
            return data
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError {
            switch error.code {
            case .cancelled:
                throw CancellationError()
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
                throw WeatherError.offline
            case .timedOut:
                throw WeatherError.timedOut
            default:
                throw WeatherError.badResponse
            }
        }
    }

    private func request<T: Decodable>(_ url: URL) async throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: try await requestData(url))
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError {
            switch error.code {
            case .cancelled:
                throw CancellationError()
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
                throw WeatherError.offline
            case .timedOut:
                throw WeatherError.timedOut
            default:
                throw WeatherError.badResponse
            }
        } catch is DecodingError {
            throw WeatherError.badResponse
        }
    }

    private func makeDays(from daily: ForecastResponse.Daily) throws -> [DayForecast] {
        let count = daily.time.count
        guard count > 0,
              daily.weatherCode.count == count,
              daily.maxTemperature.count == count,
              daily.minTemperature.count == count,
              daily.maxTemperature.allSatisfy({ $0.isFinite }),
              daily.minTemperature.allSatisfy({ $0.isFinite }) else {
            throw WeatherError.badResponse
        }

        let parser = DateFormatter()
        parser.calendar = Calendar(identifier: .gregorian)
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.timeZone = TimeZone(secondsFromGMT: 0)
        parser.dateFormat = "yyyy-MM-dd"

        let weekdayFormatter = DateFormatter()
        weekdayFormatter.calendar = Calendar(identifier: .gregorian)
        weekdayFormatter.locale = Self.preferredLocale
        weekdayFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        weekdayFormatter.dateFormat = "EEEE"

        return try daily.time.indices.map { i in
            guard let date = parser.date(from: daily.time[i]) else {
                throw WeatherError.badResponse
            }
            return DayForecast(
                id: daily.time[i],
                weekday: weekdayFormatter.string(from: date),
                condition: WeatherCondition(code: daily.weatherCode[i]),
                max: daily.maxTemperature[i],
                min: daily.minTemperature[i],
                precipitationProbability: daily.precipitationProbabilityMax
                    .flatMap { $0.indices.contains(i) ? $0[i] : nil }
                    .map { Swift.min(Swift.max($0, 0), 100) },
                precipitationMillimeters: daily.precipitationSum
                    .flatMap { $0.indices.contains(i) ? $0[i] : nil }
                    .flatMap { $0.isFinite ? Swift.min(Swift.max($0, 0), 1000) : nil },
                uvIndexMax: daily.uvIndexMax
                    .flatMap { $0.indices.contains(i) ? $0[i] : nil }
                    .flatMap { $0.isFinite && $0 >= 0 ? Swift.min($0, 20) : nil }
            )
        }
    }

    private static var apiLanguageCode: String {
        let language = preferredLocale.language.languageCode?.identifier ?? "en"
        return ["pt", "es"].contains(language) ? language : "en"
    }

    private static var preferredLocale: Locale {
        WeatherSettingsStore.language.locale
    }
}

extension WeatherService {
    func fetchInmetAlerts(at location: Location) async throws -> [InmetAlert] {
        guard InmetAlerts.isInBrazil(latitude: location.latitude, longitude: location.longitude) else { return [] }
        var request = URLRequest(url: InmetAlerts.endpoint)
        request.timeoutInterval = 20
        request.setValue("Weather iOS", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw WeatherError.badResponse
        }
        return try InmetAlerts.decode(data, latitude: location.latitude, longitude: location.longitude)
    }
}
