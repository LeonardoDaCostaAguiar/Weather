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
}

struct WeatherService: WeatherServicing {

    var session: URLSession = .shared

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
            $0.latitude.isFinite && $0.longitude.isFinite
                && (-90...90).contains($0.latitude)
                && (-180...180).contains($0.longitude)
        }
        guard !locations.isEmpty else { throw WeatherError.cityNotFound }
        return locations
    }

    func fetchWeather(for city: String) async throws -> CityWeather {
        let locations = try await searchLocations(named: city)
        return try await fetchWeather(at: locations[0])
    }

    func fetchWeather(at location: Location) async throws -> CityWeather {
        guard location.latitude.isFinite,
              location.longitude.isFinite,
              (-90...90).contains(location.latitude),
              (-180...180).contains(location.longitude) else {
            throw WeatherError.badResponse
        }
        let forecast = try await fetchForecast(for: location)
        guard forecast.current.temperature.isFinite,
              forecast.current.apparentTemperature.isFinite,
              forecast.current.windSpeed.isFinite else {
            throw WeatherError.badResponse
        }

        return CityWeather(
            cityName: location.name,
            current: forecast.current,
            days: try makeDays(from: forecast.daily),
            latitude: location.latitude,
            longitude: location.longitude,
            region: location.admin1,
            country: location.country
        )
    }

    private func fetchForecast(for location: Location) async throws -> ForecastResponse {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: "\(location.latitude)"),
            URLQueryItem(name: "longitude", value: "\(location.longitude)"),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "5")
        ]
        guard let url = components?.url else { throw WeatherError.invalidURL }
        return try await request(url)
    }

    private func request<T: Decodable>(_ url: URL) async throws -> T {
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw WeatherError.badResponse
            }
            return try JSONDecoder().decode(T.self, from: data)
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
                weekday: weekdayFormatter.string(from: date).capitalized,
                condition: WeatherCondition(code: daily.weatherCode[i]),
                max: daily.maxTemperature[i],
                min: daily.minTemperature[i]
            )
        }
    }

    private static var apiLanguageCode: String {
        let language = preferredLocale.language.languageCode?.identifier ?? "en"
        return ["pt", "es"].contains(language) ? language : "en"
    }

    private static var preferredLocale: Locale {
        Locale(identifier: Bundle.main.preferredLocalizations.first ?? Locale.current.identifier)
    }
}
