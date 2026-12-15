import Foundation
import WidgetKit

struct WidgetWeatherSnapshot: Codable, Equatable {
    static let appGroupIdentifier = "group.weather.br.com.Weather"
    static let storageKey = "latest-weather-snapshot"
    static let currentWidgetKind = "WeatherCurrentWidget"

    static func refreshInterval(hasFreshSnapshot: Bool, hasCoordinates: Bool) -> TimeInterval {
        hasFreshSnapshot || !hasCoordinates ? 3600 : 900
    }
    static let forecastWidgetKind = "WeatherForecastWidget"

    let cityName: String
    let temperature: Double
    let conditionKey: String
    let conditionSymbol: String
    let forecasts: [WidgetForecastDay]
    var latitude: Double? = nil
    var longitude: Double? = nil
    var updatedAt: Date? = nil

    func isStale(now: Date = Date()) -> Bool {
        guard let updatedAt else { return true }
        return now.timeIntervalSince(updatedAt) > 3_600
    }

    func updatedLabel(now: Date = Date(), locale: Locale = .autoupdatingCurrent) -> String? {
        guard let updatedAt else { return nil }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeStyle = .short
        formatter.dateStyle = Calendar.current.isDate(updatedAt, inSameDayAs: now) ? .none : .short
        return String(
            format: WeatherLocalization.string("widget.updatedAt", locale: locale),
            locale: locale,
            formatter.string(from: updatedAt)
        )
    }

    var temperatureLabel: String {
        Self.temperatureLabel(for: temperature)
    }

    var conditionText: String { WeatherLocalization.string(conditionKey) }

    var forecastsForMediumWidget: [WidgetForecastDay] {
        Array(forecasts.prefix(5))
    }

    static func temperatureLabel(for temperature: Double) -> String {
        "\(Int(temperature.rounded()))°C"
    }

    static var preview: WidgetWeatherSnapshot {
        WidgetWeatherSnapshot(
            cityName: "Campinas",
            temperature: 24.5,
            conditionKey: "weather.condition.cloudy",
            conditionSymbol: "cloud.fill",
            forecasts: [
                WidgetForecastDay(weekday: "Monday", conditionKey: "weather.condition.rain", conditionSymbol: "cloud.rain.fill", max: 28, min: 18),
                WidgetForecastDay(weekday: "Tuesday", conditionKey: "weather.condition.cloudy", conditionSymbol: "cloud.fill", max: 27, min: 19),
                WidgetForecastDay(weekday: "Wednesday", conditionKey: "weather.condition.clear", conditionSymbol: "sun.max.fill", max: 30, min: 18),
                WidgetForecastDay(weekday: "Thursday", conditionKey: "weather.condition.drizzle", conditionSymbol: "cloud.drizzle.fill", max: 25, min: 17),
                WidgetForecastDay(weekday: "Friday", conditionKey: "weather.condition.clear", conditionSymbol: "sun.max.fill", max: 29, min: 18),
            ]
        )
    }
}

extension WidgetWeatherSnapshot {
    init(from weather: CityWeather) {
        let condition = WeatherCondition(code: weather.current.weatherCode)
        self.init(
            cityName: weather.cityName,
            temperature: weather.current.temperature,
            conditionKey: condition.localizationKey,
            conditionSymbol: condition.symbol,
            forecasts: weather.days.map { day in
                WidgetForecastDay(
                    date: day.id,
                    weekday: day.weekday,
                    conditionKey: day.condition.localizationKey,
                    conditionSymbol: day.condition.symbol,
                    max: day.max,
                    min: day.min
                )
            },
            latitude: weather.latitude,
            longitude: weather.longitude,
            updatedAt: Date()
        )
    }
}

struct WidgetForecastDay: Codable, Equatable, Identifiable {
    var id: String { date ?? "\(weekday)-\(conditionSymbol)" }

    var date: String? = nil
    let weekday: String
    let conditionKey: String
    let conditionSymbol: String
    let max: Double
    let min: Double

    func weekdayLabel(isToday: Bool, locale: Locale? = nil, now: Date = Date()) -> String {
        if let date, let parsed = Self.dateFormatter.date(from: date) {
            if date == Self.localDateString(for: now) {
                return WeatherLocalization.string("weather.day.today", locale: locale)
            }
            let formatter = DateFormatter()
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.locale = locale ?? .autoupdatingCurrent
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = "EEE"
            return formatter.string(from: parsed).capitalized
        }
        return isToday ? WeatherLocalization.string("weather.day.today", locale: locale) : String(weekday.prefix(3))
    }

    private static func localDateString(for date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private static var dateFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }

    var conditionText: String { WeatherLocalization.string(conditionKey) }

    var highLabel: String { WidgetWeatherSnapshot.temperatureLabel(for: max) }
    var lowLabel: String { WidgetWeatherSnapshot.temperatureLabel(for: min) }
}

enum WidgetWeatherStore {
    static func save(_ snapshot: WidgetWeatherSnapshot, reloadTimelines: Bool = true) {
        guard let defaults = UserDefaults(suiteName: WidgetWeatherSnapshot.appGroupIdentifier),
              let data = try? JSONEncoder().encode(snapshot) else { return }

        defaults.set(data, forKey: WidgetWeatherSnapshot.storageKey)
        guard reloadTimelines else { return }
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetWeatherSnapshot.currentWidgetKind)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetWeatherSnapshot.forecastWidgetKind)
    }

    static func load() -> WidgetWeatherSnapshot? {
        guard let data = UserDefaults(suiteName: WidgetWeatherSnapshot.appGroupIdentifier)?
            .data(forKey: WidgetWeatherSnapshot.storageKey) else { return nil }
        return try? JSONDecoder().decode(WidgetWeatherSnapshot.self, from: data)
    }
}
