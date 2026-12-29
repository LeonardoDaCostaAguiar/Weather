import Foundation

enum ForecastConfidence: String, Codable, Equatable {
    case high
    case medium
    case low

    var localizationKey: String {
        switch self {
        case .high: "weather.rain.confidence.high"
        case .medium: "weather.rain.confidence.medium"
        case .low: "weather.rain.confidence.low"
        }
    }

    var label: String {
        label(locale: nil)
    }

    func label(locale: Locale?) -> String {
        WeatherLocalization.string(localizationKey, locale: locale)
    }

    var detailLabel: String {
        detailLabel(locale: nil)
    }

    func detailLabel(locale: Locale?) -> String {
        WeatherLocalization.string(localizationKey + ".detail", locale: locale)
    }
}

struct RainConfidencePeriod: Codable, Equatable, Identifiable {
    let start: String
    let probability: Double
    let probabilityOver1mm: Double
    let probabilityOver5mm: Double
    let medianMillimeters: Double
    let lowerMillimeters: Double
    let upperMillimeters: Double
    let confidence: ForecastConfidence
    var utcOffsetSeconds: Int? = nil

    var id: String { start }

    var startDate: Date? {
        startDate(fallbackUtcOffsetSeconds: nil)
    }

    func startDate(fallbackUtcOffsetSeconds: Int?) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        if let offset = utcOffsetSeconds ?? fallbackUtcOffsetSeconds,
           (-18 * 3_600...18 * 3_600).contains(offset),
           let timeZone = TimeZone(secondsFromGMT: offset) {
            formatter.timeZone = timeZone
        }
        return formatter.date(from: start)
    }

    func isExpired(now: Date = Date()) -> Bool {
        isExpired(now: now, fallbackUtcOffsetSeconds: nil)
    }

    func isExpired(now: Date, fallbackUtcOffsetSeconds: Int?) -> Bool {
        guard let startDate = startDate(fallbackUtcOffsetSeconds: fallbackUtcOffsetSeconds) else { return true }
        return startDate.addingTimeInterval(3 * 3_600) <= now
    }

    var startHour: Int {
        guard let hour = Int(start.suffix(5).prefix(2)), (0...23).contains(hour) else { return 0 }
        return hour
    }

    var hourLabel: String {
        Self.hourLabel(for: startHour)
    }

    var clockLabel: String {
        String(format: "%02lld:00", startHour)
    }

    var headlineText: String {
        headlineText(language: WeatherSettingsStore.language)
    }

    func headlineText(language: AppLanguage) -> String {
        String(
            format: WeatherLocalization.string("weather.rain.headline", locale: language.locale),
            locale: language.locale,
            probabilityPercent,
            clockLabel
        )
    }

    var probabilityPercent: Int {
        guard probability.isFinite else { return 0 }
        return Int((Swift.min(Swift.max(probability, 0), 1) * 100).rounded())
    }

    var rangeLabel: String {
        rangeLabel(language: WeatherSettingsStore.language, system: WeatherSettingsStore.measurementSystem)
    }

    func rangeLabel(language: AppLanguage, system: MeasurementSystem) -> String {
        "\(system.rainValueLabel(millimeters: lowerMillimeters, locale: language.locale))–\(system.rainValueLabel(millimeters: upperMillimeters, locale: language.locale)) \(system.rainUnit)"
    }

    var widgetSummaryText: String {
        widgetSummaryText(language: WeatherSettingsStore.language, system: WeatherSettingsStore.measurementSystem)
    }

    func widgetSummaryText(language: AppLanguage, system: MeasurementSystem) -> String {
        let chance = String(
            format: WeatherLocalization.string("weather.rain.widget.chance", locale: language.locale),
            locale: language.locale,
            probabilityPercent
        )
        return chance + "\n" + clockLabel + " · " + rangeLabel(language: language, system: system)
    }

    var summaryText: String {
        summaryText(language: WeatherSettingsStore.language, system: WeatherSettingsStore.measurementSystem)
    }

    func summaryText(language: AppLanguage, system: MeasurementSystem) -> String {
        String(
            format: WeatherLocalization.string("weather.rain.summary", locale: language.locale),
            locale: language.locale,
            probabilityPercent,
            Self.hourLabel(for: startHour, locale: language.locale),
            rangeLabel(language: language, system: system),
            confidence.label(locale: language.locale)
        )
    }

    var intensityLocalizationKey: String {
        switch upperMillimeters {
        case ..<2.5: "weather.rain.intensity.light"
        case ..<10: "weather.rain.intensity.moderate"
        default: "weather.rain.intensity.heavy"
        }
    }

    nonisolated static func hourLabel(for hour: Int, locale: Locale = WeatherSettingsStore.language.locale) -> String {
        let safeHour = Swift.min(Swift.max(hour, 0), 23)
        switch locale.language.languageCode?.identifier {
        case "en":
            let hour12 = safeHour % 12 == 0 ? 12 : safeHour % 12
            return "\(hour12) \(safeHour < 12 ? "AM" : "PM")"
        case "es":
            return "\(safeHour) h"
        default:
            return "\(safeHour)h"
        }
    }

    nonisolated static func millimetersLabel(_ value: Double, locale: Locale = WeatherSettingsStore.language.locale) -> String {
        let value = value.isFinite ? Swift.max(value, 0) : 0
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = value < 10 ? 1 : 0
        return formatter.string(from: NSNumber(value: value)) ?? "\(Int(Swift.min(Swift.max(value, 0), 1000).rounded()))"
    }
}

struct RainConfidenceForecast: Codable, Equatable {
    let periods: [RainConfidencePeriod]
    let fetchedAt: Date
    var utcOffsetSeconds: Int? = nil

    var summaryPeriod: RainConfidencePeriod? {
        summaryPeriod(now: Date())
    }

    func summaryPeriod(now: Date) -> RainConfidencePeriod? {
        let live = periods.filter {
            $0.probability.isFinite && !$0.isExpired(now: now, fallbackUtcOffsetSeconds: utcOffsetSeconds)
        }
        let future = live.filter {
            ($0.startDate(fallbackUtcOffsetSeconds: utcOffsetSeconds) ?? .distantPast) >= now
        }
        let candidates = future.isEmpty ? live : future
        guard let best = candidates.max(by: { lhs, rhs in
            if lhs.probability == rhs.probability {
                return lhs.start > rhs.start
            }
            return lhs.probability < rhs.probability
        }), best.probabilityPercent >= 5 else { return nil }
        return best
    }

    var currentPeriod: RainConfidencePeriod? {
        currentPeriod(now: Date())
    }

    func currentPeriod(now: Date) -> RainConfidencePeriod? {
        let dated = periods.compactMap { period -> (start: Date, period: RainConfidencePeriod)? in
            guard period.probability.isFinite,
                  let start = period.startDate(fallbackUtcOffsetSeconds: utcOffsetSeconds) else { return nil }
            return (start, period)
        }.sorted { $0.start < $1.start }
        if let current = dated.first(where: { $0.start <= now && now < $0.start.addingTimeInterval(3 * 3_600) }) {
            return current.period
        }
        return dated.first(where: { $0.start > now })?.period
    }

    var currentPeriodProbability: Double? {
        currentPeriodProbability(now: Date())
    }

    func currentPeriodProbability(now: Date) -> Double? {
        guard let probability = currentPeriod(now: now)?.probability, probability.isFinite else { return nil }
        return Swift.min(Swift.max(probability, 0), 1)
    }

    func hasLivePeriod(now: Date = Date()) -> Bool {
        periods.contains { !$0.isExpired(now: now, fallbackUtcOffsetSeconds: utcOffsetSeconds) }
    }

    func isFresh(now: Date = Date(), maximumAge: TimeInterval = 6 * 3_600) -> Bool {
        let age = now.timeIntervalSince(fetchedAt)
        return age >= -300 && age <= maximumAge
    }
}

struct EnsembleResponse: Decodable {
    let utcOffsetSeconds: Int
    let hourly: Hourly

    enum CodingKeys: String, CodingKey {
        case utcOffsetSeconds = "utc_offset_seconds"
        case hourly
    }

    struct Hourly: Decodable {
        let time: [String]
        let values: [String: [Double?]]

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: DynamicCodingKey.self)
            time = try container.decode([String].self, forKey: DynamicCodingKey("time"))
            var decoded: [String: [Double?]] = [:]
            for key in container.allKeys where key.stringValue != "time" {
                decoded[key.stringValue] = try container.decode([Double?].self, forKey: key)
            }
            values = decoded
        }
    }

    private struct DynamicCodingKey: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }

        init(_ stringValue: String) {
            self.stringValue = stringValue
        }

        init?(stringValue: String) {
            self.stringValue = stringValue
        }

        init?(intValue: Int) {
            return nil
        }
    }
}

enum RainConfidenceAnalyzer {
    static func makeForecast(from data: Data, now: Date = Date()) throws -> RainConfidenceForecast {
        let response = try JSONDecoder().decode(EnsembleResponse.self, from: data)
        return try makeForecast(from: response, now: now)
    }

    static func makeForecast(from response: EnsembleResponse, now: Date = Date()) throws -> RainConfidenceForecast {
        guard (-18 * 3_600...18 * 3_600).contains(response.utcOffsetSeconds) else {
            throw WeatherError.badResponse
        }
        let times = response.hourly.time
        let precipitation = memberSeries(named: "precipitation", in: response.hourly.values)
            .filter { $0.count == times.count }
        guard precipitation.count >= 10, times.count >= 3 else {
            throw WeatherError.badResponse
        }

        let localNow = localTimestamp(for: now, utcOffsetSeconds: response.utcOffsetSeconds)
        var periods: [RainConfidencePeriod] = []
        var seenStarts: Set<String> = []

        for index in times.indices where index + 2 < times.count {
            guard let endHour = hour(from: times[index]),
                  (endHour - 1) % 3 == 0,
                  let first = localDate(from: times[index]),
                  let second = localDate(from: times[index + 1]),
                  let third = localDate(from: times[index + 2]),
                  second.timeIntervalSince(first) == 3_600,
                  third.timeIntervalSince(second) == 3_600 else { continue }
            let start = startTimestamp(forEndTimestamp: times[index])
            guard !seenStarts.contains(start) else { continue }
            let blockEnd = times[index + 2]
            guard blockEnd > localNow else { continue }

            let totals = precipitation.compactMap { series -> Double? in
                let values = series[index...(index + 2)]
                guard values.allSatisfy({ $0 != nil && $0!.isFinite && $0! >= -0.5 }) else { return nil }
                let total = values.compactMap { $0 }.map { Swift.max($0, 0) }.reduce(0, +)
                return total.isFinite ? total : nil
            }
            guard totals.count >= 10 else { continue }
            seenStarts.insert(start)

            let probability = fraction(of: totals, over: 0.1)
            let lower = percentile(0.1, of: totals)
            let upper = percentile(0.9, of: totals)
            periods.append(RainConfidencePeriod(
                start: start,
                probability: probability,
                probabilityOver1mm: fraction(of: totals, over: 1),
                probabilityOver5mm: fraction(of: totals, over: 5),
                medianMillimeters: percentile(0.5, of: totals),
                lowerMillimeters: lower,
                upperMillimeters: upper,
                confidence: confidence(probability: probability, lower: lower, upper: upper),
                utcOffsetSeconds: response.utcOffsetSeconds
            ))
            if periods.count == 8 { break }
        }

        guard !periods.isEmpty else { throw WeatherError.badResponse }
        return RainConfidenceForecast(periods: periods, fetchedAt: now, utcOffsetSeconds: response.utcOffsetSeconds)
    }

    static func percentile(_ fraction: Double, of values: [Double]) -> Double {
        let sorted = values.filter { $0.isFinite }.sorted()
        guard !sorted.isEmpty else { return 0 }
        let fraction = fraction.isFinite ? fraction : 0.5
        let position = Swift.min(Swift.max(fraction, 0), 1) * Double(sorted.count - 1)
        let lowerIndex = Int(position.rounded(.down))
        let upperIndex = Int(position.rounded(.up))
        guard lowerIndex != upperIndex else { return sorted[lowerIndex] }
        let weight = position - Double(lowerIndex)
        return sorted[lowerIndex] * (1 - weight) + sorted[upperIndex] * weight
    }

    static func confidence(probability: Double, lower: Double, upper: Double) -> ForecastConfidence {
        guard probability.isFinite, lower.isFinite, upper.isFinite else { return .low }
        let agreement = Swift.max(probability, 1 - probability)
        let spread = upper - lower
        if agreement >= 0.8 && spread <= 6 {
            return .high
        }
        if agreement >= 0.65 && spread <= 10 {
            return .medium
        }
        return .low
    }

    private static func fraction(of values: [Double], over threshold: Double) -> Double {
        guard !values.isEmpty else { return 0 }
        return Double(values.filter { $0 > threshold }.count) / Double(values.count)
    }

    static func memberSeries(named name: String, in values: [String: [Double?]]) -> [[Double?]] {
        var series: [[Double?]] = []
        if let control = values[name] {
            series.append(control)
        }
        let prefix = name + "_member"
        let members = values.keys.compactMap { key -> (number: Int, key: String)? in
            guard key.hasPrefix(prefix), let number = Int(key.dropFirst(prefix.count)) else { return nil }
            return (number, key)
        }.sorted { $0.number < $1.number }
        for member in members {
            if let memberValues = values[member.key] {
                series.append(memberValues)
            }
        }
        return series
    }

    private static func localDate(from timestamp: String) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return formatter.date(from: timestamp)
    }

    private static func hour(from timestamp: String) -> Int? {
        Int(timestamp.suffix(5).prefix(2))
    }

    private static func startTimestamp(forEndTimestamp timestamp: String) -> String {
        guard let hour = hour(from: timestamp) else { return timestamp }
        let startHour = (hour + 23) % 24
        if hour == 0 {
            let datePart = String(timestamp.prefix(10))
            let parser = DateFormatter()
            parser.calendar = Calendar(identifier: .gregorian)
            parser.locale = Locale(identifier: "en_US_POSIX")
            parser.timeZone = TimeZone(secondsFromGMT: 0)
            parser.dateFormat = "yyyy-MM-dd"
            if let date = parser.date(from: datePart),
               let previous = parser.calendar.date(byAdding: .day, value: -1, to: date) {
                return "\(parser.string(from: previous))T\(String(format: "%02lld", startHour)):00"
            }
        }
        return "\(String(timestamp.prefix(11)))\(String(format: "%02lld", startHour)):00"
    }

    private static func localTimestamp(for date: Date, utcOffsetSeconds: Int) -> String {
        let shifted = date.addingTimeInterval(TimeInterval(utcOffsetSeconds))
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return formatter.string(from: shifted)
    }
}

enum RainConfidenceCache {
    nonisolated static let maximumAge: TimeInterval = 6 * 3_600
    nonisolated static let maximumEntryAge: TimeInterval = 24 * 3_600
    nonisolated static let maximumEntries = 20
    nonisolated static let keyPrefix = "rain-confidence-"

    static func load(latitude: Double, longitude: Double, now: Date = Date(),
                     defaults: UserDefaults? = UserDefaults(suiteName: WidgetWeatherSnapshot.appGroupIdentifier)) -> RainConfidenceForecast? {
        guard isValidCoordinate(latitude: latitude, longitude: longitude),
              let defaults,
              let data = defaults.data(forKey: key(latitude: latitude, longitude: longitude)),
              let forecast = try? JSONDecoder().decode(RainConfidenceForecast.self, from: data),
              forecast.isFresh(now: now, maximumAge: maximumAge),
              forecast.hasLivePeriod(now: now) else {
            return nil
        }
        return forecast
    }

    static func loadStale(latitude: Double, longitude: Double, now: Date = Date(),
                          defaults: UserDefaults? = UserDefaults(suiteName: WidgetWeatherSnapshot.appGroupIdentifier)) -> RainConfidenceForecast? {
        guard isValidCoordinate(latitude: latitude, longitude: longitude),
              let defaults,
              let data = defaults.data(forKey: key(latitude: latitude, longitude: longitude)),
              let forecast = try? JSONDecoder().decode(RainConfidenceForecast.self, from: data),
              forecast.isFresh(now: now, maximumAge: 24 * 3_600),
              forecast.hasLivePeriod(now: now) else {
            return nil
        }
        return forecast
    }

    static func save(_ forecast: RainConfidenceForecast, latitude: Double, longitude: Double,
                     defaults: UserDefaults? = UserDefaults(suiteName: WidgetWeatherSnapshot.appGroupIdentifier)) {
        guard isValidCoordinate(latitude: latitude, longitude: longitude),
              let defaults,
              let data = try? JSONEncoder().encode(forecast) else { return }
        defaults.set(data, forKey: key(latitude: latitude, longitude: longitude))
        prune(defaults: defaults, referenceDate: forecast.fetchedAt)
    }

    static func prune(defaults: UserDefaults, referenceDate: Date) {
        var entries: [(key: String, fetchedAt: Date)] = []
        for (key, value) in defaults.dictionaryRepresentation() where key.hasPrefix(keyPrefix) {
            guard let data = value as? Data,
                  let forecast = try? JSONDecoder().decode(RainConfidenceForecast.self, from: data),
                  referenceDate.timeIntervalSince(forecast.fetchedAt) <= maximumEntryAge else {
                defaults.removeObject(forKey: key)
                continue
            }
            entries.append((key: key, fetchedAt: forecast.fetchedAt))
        }
        let sorted = entries.sorted {
            if $0.fetchedAt == $1.fetchedAt { return $0.key < $1.key }
            return $0.fetchedAt > $1.fetchedAt
        }
        for entry in sorted.dropFirst(maximumEntries) {
            defaults.removeObject(forKey: entry.key)
        }
    }

    static func isValidCoordinate(latitude: Double, longitude: Double) -> Bool {
        latitude.isFinite && longitude.isFinite
            && (-90...90).contains(latitude)
            && (-180...180).contains(longitude)
    }

    static func key(latitude: Double, longitude: Double) -> String {
        func part(_ value: Double) -> String {
            let formatted = String(format: "%.2f", value)
            return formatted == "-0.00" ? "0.00" : formatted
        }
        return "\(keyPrefix)\(part(latitude))-\(part(longitude))"
    }
}

struct RainAlertPlan: Equatable {
    let period: RainConfidencePeriod
    let triggerDelay: TimeInterval
}

struct RainAlertPlanner {
    nonisolated static let defaultThreshold = 0.7
    nonisolated static let maximumAlertsPerForecast = 8

    static func periodsToAlert(in forecast: RainConfidenceForecast, threshold: Double, alreadyAlerted: Set<String>) -> [RainConfidencePeriod] {
        guard threshold.isFinite else { return [] }
        return forecast.periods
            .filter { $0.probability.isFinite && $0.probability >= threshold && !alreadyAlerted.contains($0.start) }
            .sorted { $0.start < $1.start }
    }

    static func plans(in forecast: RainConfidenceForecast, threshold: Double, alreadyAlerted: Set<String>,
                      now: Date = Date(), maximumCount: Int = maximumAlertsPerForecast) -> [RainAlertPlan] {
        guard maximumCount > 0 else { return [] }
        let candidates = periodsToAlert(in: forecast, threshold: threshold, alreadyAlerted: alreadyAlerted)
        var plans: [RainAlertPlan] = []
        for period in candidates {
            guard let start = period.startDate(fallbackUtcOffsetSeconds: forecast.utcOffsetSeconds),
                  start >= now.addingTimeInterval(-30 * 60) else { continue }
            let delay = Swift.max(60, start.addingTimeInterval(-30 * 60).timeIntervalSince(now))
            plans.append(RainAlertPlan(period: period, triggerDelay: delay))
            if plans.count >= Swift.max(maximumCount, 0) { break }
        }
        return plans
    }
}
