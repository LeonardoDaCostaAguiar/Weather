import Foundation
import WidgetKit

struct WidgetWeatherSnapshot: Codable, Equatable {
    nonisolated static let appGroupIdentifier = "group.weather.br.com.Weather"
    nonisolated static let storageKey = "latest-weather-snapshot"
    nonisolated static let currentWidgetKind = "WeatherCurrentWidget"
    nonisolated static let currentSchemaVersion = 1

    nonisolated static func refreshInterval(hasFreshSnapshot: Bool, hasCoordinates: Bool) -> TimeInterval {
        hasFreshSnapshot || !hasCoordinates ? 3600 : 900
    }
    nonisolated static let forecastWidgetKind = "WeatherForecastWidget"

    let cityName: String
    let temperature: Double
    let conditionKey: String
    let conditionSymbol: String
    let forecasts: [WidgetForecastDay]
    var latitude: Double? = nil
    var longitude: Double? = nil
    var updatedAt: Date? = nil
    var rainSummary: RainConfidencePeriod? = nil
    var schemaVersion: Int? = WidgetWeatherSnapshot.currentSchemaVersion
    var utcOffsetSeconds: Int? = nil

    enum CodingKeys: String, CodingKey {
        case cityName
        case temperature
        case conditionKey
        case conditionSymbol
        case forecasts
        case latitude
        case longitude
        case updatedAt
        case rainSummary
        case schemaVersion
        case utcOffsetSeconds
    }

    func isStale(now: Date = Date()) -> Bool {
        guard let updatedAt else { return true }
        let age = now.timeIntervalSince(updatedAt)
        return age < -300 || age > 3_600
    }

    func updatedLabel(now: Date = Date(), locale: Locale = WeatherSettingsStore.language.locale) -> String? {
        guard let updatedAt else { return nil }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeStyle = .short
        let isToday = Calendar.current.isDate(updatedAt, inSameDayAs: now)
        formatter.dateStyle = isToday ? .none : .short
        return String(
            format: WeatherLocalization.string(isToday ? "widget.updatedAt" : "widget.updatedOn", locale: locale),
            locale: locale,
            formatter.string(from: updatedAt)
        )
    }

    var temperatureLabel: String {
        Self.temperatureLabel(for: temperature)
    }

    var conditionText: String { WeatherLocalization.string(conditionKey) }

    func conditionText(locale: Locale?) -> String {
        WeatherLocalization.string(conditionKey, locale: locale)
    }

    var forecastsForMediumWidget: [WidgetForecastDay] {
        forecastsForMediumWidget(now: Date())
    }

    func forecastsForMediumWidget(now: Date) -> [WidgetForecastDay] {
        guard !forecasts.isEmpty,
              forecasts.allSatisfy({ $0.date.map(WidgetForecastDay.isValidDateString) ?? false }) else {
            return Array(forecasts.dropFirst().prefix(4))
        }
        let today = Self.dateString(for: now, utcOffsetSeconds: utcOffsetSeconds)
        let upcoming = forecasts.filter { ($0.date ?? "") >= today }
        guard let first = upcoming.first else { return [] }
        if first.date == today {
            return Array(upcoming.dropFirst().prefix(4))
        }
        return Array(upcoming.prefix(4))
    }

    func weekdayLabel(for day: WidgetForecastDay, isToday: Bool, locale: Locale? = nil, now: Date = Date()) -> String {
        day.weekdayLabel(isToday: isToday, locale: locale, now: now, utcOffsetSeconds: utcOffsetSeconds)
    }

    func isRainSummaryExpired(now: Date = Date()) -> Bool {
        guard let rainSummary else { return false }
        if let utcOffsetSeconds,
           Self.isValidUTCOffset(utcOffsetSeconds),
           let start = Self.rainSummaryStartDate(rainSummary.start, utcOffsetSeconds: utcOffsetSeconds) {
            return start.addingTimeInterval(3 * 3_600) < now
        }
        return rainSummary.isExpired(now: now)
    }

    func usableRainSummary(now: Date = Date()) -> RainConfidencePeriod? {
        guard let rainSummary,
              Self.isValidRainSummary(rainSummary),
              rainSummary.probabilityPercent >= 5,
              !isRainSummaryExpired(now: now) else { return nil }
        return rainSummary
    }

    mutating func inheritRainSummary(from previous: WidgetWeatherSnapshot, now: Date = Date()) {
        guard rainSummary == nil, let usable = previous.usableRainSummary(now: now) else { return }
        rainSummary = usable
        if utcOffsetSeconds == nil {
            utcOffsetSeconds = previous.utcOffsetSeconds
        }
    }

    static func shouldSaveFetchedSnapshot(startingFrom start: WidgetWeatherSnapshot,
                                          currentStored: WidgetWeatherSnapshot?) -> Bool {
        guard let currentStored else { return false }
        guard currentStored.cityName == start.cityName,
              currentStored.latitude == start.latitude,
              currentStored.longitude == start.longitude else { return false }
        switch (start.updatedAt, currentStored.updatedAt) {
        case (_, nil):
            return true
        case (nil, _?):
            return false
        case let (startUpdatedAt?, currentUpdatedAt?):
            return currentUpdatedAt <= startUpdatedAt
        }
    }

    func isSemanticallyValid(now: Date = Date()) -> Bool {
        guard Self.isBoundedText(cityName, maximumLength: 200),
              temperature.isFinite,
              (-100...70).contains(temperature),
              Self.isBoundedText(conditionKey, maximumLength: 100),
              Self.isBoundedText(conditionSymbol, maximumLength: 100),
              !conditionSymbol.contains(where: { $0.isWhitespace }),
              forecasts.count <= 31,
              forecasts.allSatisfy(\.isSemanticallyValid),
              Set(forecasts.map(\.id)).count == forecasts.count else {
            return false
        }
        let datedForecasts = forecasts.compactMap(\.date)
        guard datedForecasts.isEmpty || datedForecasts.count == forecasts.count,
              datedForecasts == datedForecasts.sorted(),
              Set(datedForecasts).count == datedForecasts.count else {
            return false
        }
        if let schemaVersion,
           !(1...Self.currentSchemaVersion).contains(schemaVersion) {
            return false
        }
        if let utcOffsetSeconds,
           !Self.isValidUTCOffset(utcOffsetSeconds) {
            return false
        }
        switch (latitude, longitude) {
        case (nil, nil):
            break
        case let (latitude?, longitude?):
            guard latitude.isFinite,
                  longitude.isFinite,
                  (-90...90).contains(latitude),
                  (-180...180).contains(longitude) else {
                return false
            }
        default:
            return false
        }
        if let updatedAt {
            guard updatedAt.timeIntervalSince1970 >= 946_684_800,
                  updatedAt <= now.addingTimeInterval(86_400) else {
                return false
            }
        }
        return true
    }

    func sanitizedForLoad(now: Date = Date()) -> WidgetWeatherSnapshot? {
        guard isSemanticallyValid(now: now) else { return nil }
        var sanitized = self
        sanitized.schemaVersion = schemaVersion ?? Self.currentSchemaVersion
        sanitized.rainSummary = usableRainSummary(now: now)
        return sanitized
    }

    nonisolated static func dateString(for date: Date, utcOffsetSeconds: Int?) -> String {
        if let utcOffsetSeconds, isValidUTCOffset(utcOffsetSeconds) {
            let formatter = DateFormatter()
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = "yyyy-MM-dd"
            return formatter.string(from: date.addingTimeInterval(TimeInterval(utcOffsetSeconds)))
        }
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04lld-%02lld-%02lld", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    nonisolated static func isValidUTCOffset(_ utcOffsetSeconds: Int) -> Bool {
        (-12 * 3_600...14 * 3_600).contains(utcOffsetSeconds) && utcOffsetSeconds % 60 == 0
    }

    nonisolated static func isBoundedText(_ value: String, maximumLength: Int) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && value.count <= maximumLength
    }

    static func isValidRainSummary(_ summary: RainConfidencePeriod) -> Bool {
        let probabilities = [summary.probability, summary.probabilityOver1mm, summary.probabilityOver5mm]
        let millimeters = [summary.medianMillimeters, summary.lowerMillimeters, summary.upperMillimeters]
        guard rainSummaryStartDate(summary.start, utcOffsetSeconds: 0) != nil,
              probabilities.allSatisfy({ $0.isFinite && (0...1).contains($0) }),
              millimeters.allSatisfy({ $0.isFinite && (0...2_000).contains($0) }),
              summary.probability + 0.000_001 >= summary.probabilityOver1mm,
              summary.probabilityOver1mm + 0.000_001 >= summary.probabilityOver5mm,
              summary.lowerMillimeters <= summary.medianMillimeters + 0.000_001,
              summary.medianMillimeters <= summary.upperMillimeters + 0.000_001 else {
            return false
        }
        return true
    }

    nonisolated static func rainSummaryStartDate(_ start: String, utcOffsetSeconds: Int) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        guard let naiveDate = formatter.date(from: start),
              formatter.string(from: naiveDate) == start else {
            return nil
        }
        return naiveDate.addingTimeInterval(TimeInterval(-utcOffsetSeconds))
    }

    static func temperatureLabel(for temperature: Double,
                                 system: MeasurementSystem = WeatherSettingsStore.measurementSystem) -> String {
        system.temperatureLabel(celsius: temperature)
    }

    static var preview: WidgetWeatherSnapshot {
        WidgetWeatherSnapshot(
            cityName: "Campinas",
            temperature: 24.5,
            conditionKey: "weather.condition.cloudy",
            conditionSymbol: "cloud.fill",
            forecasts: [
                WidgetForecastDay(weekday: "Monday", conditionKey: "weather.condition.rain", conditionSymbol: "cloud.rain.fill", max: 28, min: 18, precipitationProbability: 78),
                WidgetForecastDay(weekday: "Tuesday", conditionKey: "weather.condition.cloudy", conditionSymbol: "cloud.fill", max: 27, min: 19, precipitationProbability: 64),
                WidgetForecastDay(weekday: "Wednesday", conditionKey: "weather.condition.clear", conditionSymbol: "sun.max.fill", max: 30, min: 18, precipitationProbability: 20),
                WidgetForecastDay(weekday: "Thursday", conditionKey: "weather.condition.drizzle", conditionSymbol: "cloud.drizzle.fill", max: 25, min: 17, precipitationProbability: 90),
                WidgetForecastDay(weekday: "Friday", conditionKey: "weather.condition.clear", conditionSymbol: "sun.max.fill", max: 29, min: 18, precipitationProbability: 42),
            ]
        )
    }
}

extension WidgetWeatherSnapshot {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        cityName = try container.decode(String.self, forKey: .cityName)
        temperature = try container.decode(Double.self, forKey: .temperature)
        conditionKey = try container.decode(String.self, forKey: .conditionKey)
        conditionSymbol = try container.decode(String.self, forKey: .conditionSymbol)
        forecasts = try container.decode([WidgetForecastDay].self, forKey: .forecasts)
        latitude = try container.decodeIfPresent(Double.self, forKey: .latitude)
        longitude = try container.decodeIfPresent(Double.self, forKey: .longitude)
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt)
        rainSummary = (try? container.decodeIfPresent(RainConfidencePeriod.self, forKey: .rainSummary)) ?? nil
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion)
        utcOffsetSeconds = try container.decodeIfPresent(Int.self, forKey: .utcOffsetSeconds)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(cityName, forKey: .cityName)
        try container.encode(temperature, forKey: .temperature)
        try container.encode(conditionKey, forKey: .conditionKey)
        try container.encode(conditionSymbol, forKey: .conditionSymbol)
        try container.encode(forecasts, forKey: .forecasts)
        try container.encodeIfPresent(latitude, forKey: .latitude)
        try container.encodeIfPresent(longitude, forKey: .longitude)
        try container.encodeIfPresent(updatedAt, forKey: .updatedAt)
        try container.encodeIfPresent(rainSummary, forKey: .rainSummary)
        try container.encodeIfPresent(schemaVersion, forKey: .schemaVersion)
        try container.encodeIfPresent(utcOffsetSeconds, forKey: .utcOffsetSeconds)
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
                    min: day.min,
                    precipitationProbability: day.precipitationProbability,
                    precipitationMillimeters: day.precipitationMillimeters,
                    uvIndexMax: day.uvIndexMax
                )
            },
            latitude: weather.latitude,
            longitude: weather.longitude,
            updatedAt: Date(),
            rainSummary: weather.rainConfidence?.summaryPeriod,
            utcOffsetSeconds: weather.rainConfidence?.utcOffsetSeconds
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
    var precipitationProbability: Int? = nil
    var precipitationMillimeters: Double? = nil
    var uvIndexMax: Double? = nil

    var isSemanticallyValid: Bool {
        guard WidgetWeatherSnapshot.isBoundedText(weekday, maximumLength: 100),
              WidgetWeatherSnapshot.isBoundedText(conditionKey, maximumLength: 100),
              WidgetWeatherSnapshot.isBoundedText(conditionSymbol, maximumLength: 100),
              !conditionSymbol.contains(where: { $0.isWhitespace }),
              max.isFinite,
              min.isFinite,
              (-100...70).contains(max),
              (-100...70).contains(min),
              min <= max else {
            return false
        }
        if let date, !Self.isValidDateString(date) {
            return false
        }
        if let precipitationProbability,
           !(0...100).contains(precipitationProbability) {
            return false
        }
        if let precipitationMillimeters,
           !precipitationMillimeters.isFinite || !(0...1000).contains(precipitationMillimeters) {
            return false
        }
        if let uvIndexMax,
           !uvIndexMax.isFinite || !(0...20).contains(uvIndexMax) {
            return false
        }
        return true
    }

    nonisolated static func isValidDateString(_ value: String) -> Bool {
        guard let parsed = dateFormatter.date(from: value) else { return false }
        return dateFormatter.string(from: parsed) == value
    }

    func weekdayLabel(isToday: Bool, locale: Locale? = nil, now: Date = Date(), utcOffsetSeconds: Int? = nil) -> String {
        if let date, let parsed = Self.dateFormatter.date(from: date) {
            if date == WidgetWeatherSnapshot.dateString(for: now, utcOffsetSeconds: utcOffsetSeconds) {
                return WeatherLocalization.string("weather.day.today", locale: locale)
            }
            let formatter = DateFormatter()
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.locale = locale ?? WeatherSettingsStore.language.locale
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = "EEE"
            return formatter.string(from: parsed).capitalized
        }
        return isToday ? WeatherLocalization.string("weather.day.today", locale: locale) : String(weekday.prefix(3))
    }

    private nonisolated static var dateFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }

    var conditionText: String { WeatherLocalization.string(conditionKey) }

    func conditionText(locale: Locale?) -> String {
        WeatherLocalization.string(conditionKey, locale: locale)
    }

    var highLabel: String { highLabel(system: WeatherSettingsStore.measurementSystem) }
    var lowLabel: String { lowLabel(system: WeatherSettingsStore.measurementSystem) }

    func highLabel(system: MeasurementSystem) -> String {
        WidgetWeatherSnapshot.temperatureLabel(for: max, system: system)
    }

    func lowLabel(system: MeasurementSystem) -> String {
        WidgetWeatherSnapshot.temperatureLabel(for: min, system: system)
    }

    var rainLabel: String {
        precipitationProbability.map { "\(Swift.min(Swift.max($0, 0), 100))%" } ?? "—"
    }

    var rainMillimetersLabel: String {
        precipitationMillimeters.map {
            WeatherSettingsStore.measurementSystem.rainLabel(millimeters: $0, locale: WeatherSettingsStore.language.locale)
        } ?? "—"
    }

    var uvLabel: String {
        uvIndexMax.map { "UV \(Int($0.rounded()))" } ?? "UV —"
    }
}

enum WidgetWeatherStore {
    static func save(_ snapshot: WidgetWeatherSnapshot, reloadTimelines: Bool = true,
                     defaults: UserDefaults? = UserDefaults(suiteName: WidgetWeatherSnapshot.appGroupIdentifier)) {
        guard let defaults,
              let sanitized = snapshot.sanitizedForLoad(),
              let data = try? JSONEncoder().encode(sanitized) else { return }

        defaults.set(data, forKey: WidgetWeatherSnapshot.storageKey)
        guard reloadTimelines else { return }
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetWeatherSnapshot.currentWidgetKind)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetWeatherSnapshot.forecastWidgetKind)
    }

    static func load(defaults: UserDefaults? = UserDefaults(suiteName: WidgetWeatherSnapshot.appGroupIdentifier),
                     now: Date = Date()) -> WidgetWeatherSnapshot? {
        guard let defaults,
              let data = defaults.data(forKey: WidgetWeatherSnapshot.storageKey) else { return nil }
        guard let decoded = try? JSONDecoder().decode(WidgetWeatherSnapshot.self, from: data),
              let sanitized = decoded.sanitizedForLoad(now: now) else {
            defaults.removeObject(forKey: WidgetWeatherSnapshot.storageKey)
            return nil
        }
        return sanitized
    }
}
