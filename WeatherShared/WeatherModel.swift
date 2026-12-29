import Foundation

struct GeocodingResponse: Decodable {
    let results: [Location]?
}

struct Location: Codable, Identifiable, Equatable {
    let name: String
    let latitude: Double
    let longitude: Double
    let country: String?
    var admin1: String? = nil

    var id: String { "\(name)-\(latitude)-\(longitude)" }

    var subtitle: String? {
        let parts = [admin1, country].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}

struct ForecastResponse: Decodable {
    let current: Current
    let daily: Daily
    var hourly: Hourly? = nil

    struct Current: Decodable {
        var time: String? = nil
        let temperature: Double
        let apparentTemperature: Double
        let humidity: Int
        let windSpeed: Double
        let weatherCode: Int
        var isDay: Int? = nil
        var windGusts: Double? = nil
        var dewPoint: Double? = nil

        enum CodingKeys: String, CodingKey {
            case time
            case temperature = "temperature_2m"
            case apparentTemperature = "apparent_temperature"
            case humidity = "relative_humidity_2m"
            case windSpeed = "wind_speed_10m"
            case weatherCode = "weather_code"
            case isDay = "is_day"
            case windGusts = "wind_gusts_10m"
            case dewPoint = "dew_point_2m"
        }
    }

    struct Daily: Decodable {
        let time: [String]
        let weatherCode: [Int]
        let maxTemperature: [Double]
        let minTemperature: [Double]
        var uvIndexMax: [Double?]? = nil
        var precipitationProbabilityMax: [Int?]? = nil
        var precipitationSum: [Double?]? = nil
        var sunset: [String?]? = nil

        enum CodingKeys: String, CodingKey {
            case time
            case weatherCode = "weather_code"
            case maxTemperature = "temperature_2m_max"
            case minTemperature = "temperature_2m_min"
            case uvIndexMax = "uv_index_max"
            case precipitationProbabilityMax = "precipitation_probability_max"
            case precipitationSum = "precipitation_sum"
            case sunset
        }
    }

    struct Hourly: Decodable {
        let time: [String]
        let temperature: [Double]
        let weatherCode: [Int]
        var precipitationProbability: [Int?]? = nil

        enum CodingKeys: String, CodingKey {
            case time
            case temperature = "temperature_2m"
            case weatherCode = "weather_code"
            case precipitationProbability = "precipitation_probability"
        }
    }
}

struct HourForecast: Identifiable, Equatable {
    let id: String
    let temperature: Double
    let condition: WeatherCondition
    let precipitationProbability: Int?

    var hourOfDay: Int {
        Swift.min(Swift.max(Int(id.suffix(5).prefix(2)) ?? 0, 0), 23)
    }

    var hourLabel: String {
        RainConfidencePeriod.hourLabel(for: hourOfDay)
    }
}

struct AirQuality: Equatable {
    let europeanAQI: Int?
    let pm25: Double?
    var uvIndexMax: Double? = nil

    var levelLocalizationKey: String {
        switch europeanAQI ?? -1 {
        case 0...20: "weather.air.level.good"
        case 21...40: "weather.air.level.fair"
        case 41...60: "weather.air.level.moderate"
        case 61...80: "weather.air.level.poor"
        case 81...100: "weather.air.level.veryPoor"
        case 101...: "weather.air.level.extremelyPoor"
        default: "weather.air.level.unknown"
        }
    }

    var uvAdviceLocalizationKey: String {
        switch uvIndexMax ?? -1 {
        case 0..<3: "weather.uv.advice.low"
        case 3..<6: "weather.uv.advice.moderate"
        case 6..<8: "weather.uv.advice.high"
        case 8..<11: "weather.uv.advice.veryHigh"
        case 11...: "weather.uv.advice.extreme"
        default: "weather.air.level.unknown"
        }
    }

    var uvLevelLocalizationKey: String {
        switch uvIndexMax ?? -1 {
        case 0..<3: "weather.uv.level.low"
        case 3..<6: "weather.uv.level.moderate"
        case 6..<8: "weather.uv.level.high"
        case 8..<11: "weather.uv.level.veryHigh"
        case 11...: "weather.uv.level.extreme"
        default: "weather.air.level.unknown"
        }
    }
}

struct AirQualityResponse: Decodable {
    let current: Current

    struct Current: Decodable {
        var europeanAQI: Double? = nil
        var pm25: Double? = nil

        enum CodingKeys: String, CodingKey {
            case europeanAQI = "european_aqi"
            case pm25 = "pm2_5"
        }
    }
}

struct DayForecast: Identifiable {
    let id: String
    let weekday: String
    let condition: WeatherCondition
    let max: Double
    let min: Double
    var precipitationProbability: Int? = nil
    var precipitationMillimeters: Double? = nil
    var uvIndexMax: Double? = nil
}

struct CityWeather {
    let cityName: String
    let current: ForecastResponse.Current
    let days: [DayForecast]

    var latitude: Double? = nil
    var longitude: Double? = nil
    var region: String? = nil
    var country: String? = nil
    var rainConfidence: RainConfidenceForecast? = nil
    var hours: [HourForecast] = []
    var airQuality: AirQuality? = nil
    var uvIndexMax: Double? = nil
    var sunset: String? = nil
    var inmetAlerts: [InmetAlert] = []

    var placeSubtitle: String? {
        let parts = [region, country].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}

enum WeatherCondition {
    case clear, cloudy, fog, drizzle, rain, snow, thunderstorm, unknown

    init(code: Int) {
        switch code {
        case 0, 1:            self = .clear
        case 2, 3:            self = .cloudy
        case 45, 48:          self = .fog
        case 51...57:         self = .drizzle
        case 61...67, 80...82: self = .rain
        case 71...77, 85, 86: self = .snow
        case 95...99:         self = .thunderstorm
        default:              self = .unknown
        }
    }

    var description: String {
        WeatherLocalization.string(localizationKey)
    }

    func localizedDescription(locale: Locale) -> String {
        WeatherLocalization.string(localizationKey, locale: locale)
    }

    var localizationKey: String {
        switch self {
        case .clear: "weather.condition.clear"
        case .cloudy: "weather.condition.cloudy"
        case .fog: "weather.condition.fog"
        case .drizzle: "weather.condition.drizzle"
        case .rain: "weather.condition.rain"
        case .snow: "weather.condition.snow"
        case .thunderstorm: "weather.condition.thunderstorm"
        case .unknown: "weather.condition.unknown"
        }
    }

    var symbol: String {
        switch self {
        case .clear: "sun.max.fill"
        case .cloudy: "cloud.fill"
        case .fog: "cloud.fog.fill"
        case .drizzle: "cloud.drizzle.fill"
        case .rain: "cloud.rain.fill"
        case .snow: "snowflake"
        case .thunderstorm: "cloud.bolt.rain.fill"
        case .unknown: "questionmark.circle"
        }
    }
}


enum SkyState: Equatable {
    case clearDay
    case clearNight
    case cloudy
    case cloudyNight
    case rain
    case rainNight
    case other

    nonisolated static let rainProbabilityThreshold = 0.7

    static func select(condition: WeatherCondition, isDay: Bool?, rainProbability: Double?) -> SkyState {
        let night = isDay == false
        let probability = rainProbability.flatMap { $0.isFinite ? Swift.min(Swift.max($0, 0), 1) : nil }
        let raining = condition == .drizzle || condition == .rain || condition == .thunderstorm
        if raining || (probability ?? 0) >= rainProbabilityThreshold {
            return night ? .rainNight : .rain
        }
        switch condition {
        case .clear:
            return night ? .clearNight : .clearDay
        case .cloudy:
            return night ? .cloudyNight : .cloudy
        case .fog, .snow, .unknown:
            return .other
        case .drizzle, .rain, .thunderstorm:
            return night ? .rainNight : .rain
        }
    }

    var isNight: Bool {
        self == .clearNight || self == .cloudyNight || self == .rainNight
    }

    var isRaining: Bool {
        self == .rain || self == .rainNight
    }
}

struct DayReading: Equatable {
    enum RainKind: Equatable {
        case none
        case unknown
        case shower
        case rain
        case storm
    }

    enum NightKind: Equatable {
        case warm
        case pleasant
        case cold
        case veryCold
    }

    enum AfterKind: Equatable {
        case clears
        case cloudy
        case none
    }

    let rainKind: RainKind
    let rainStartHour: Int?
    let rainEndHour: Int?
    let refreshHour: Int?
    let refreshTemperature: Double?
    let maxTemperature: Double
    let night: NightKind?
    let after: AfterKind
    var sunsetTime: String? = nil

    nonisolated static let rainProbabilityThreshold = 50
    nonisolated static let refreshDropAfterRain = 3.0
    nonisolated static let refreshDropWithoutRain = 4.0

    static func make(hours: [HourForecast], sunset: String? = nil) -> DayReading? {
        var seenIDs: Set<String> = []
        let sorted = hours
            .filter { $0.temperature.isFinite && seenIDs.insert($0.id).inserted }
            .sorted { $0.id < $1.id }
        guard let first = sorted.first else { return nil }
        let valid: [HourForecast]
        if let firstDate = datePrefix(of: first.id) {
            valid = sorted.filter { datePrefix(of: $0.id) == firstDate }
        } else {
            valid = Array(sorted.prefix(24))
        }
        guard valid.count >= 4 else { return nil }
        let sunsetTime = Self.validSunset(sunset, firstHour: valid[0].hourOfDay)

        enum RainState {
            case rainy
            case dry
            case unknown
        }

        func rainState(_ hour: HourForecast) -> RainState {
            if hour.condition == .drizzle || hour.condition == .rain || hour.condition == .thunderstorm {
                return .rainy
            }
            guard let probability = hour.precipitationProbability else {
                return hour.condition == .unknown ? .unknown : .dry
            }
            return Swift.min(Swift.max(probability, 0), 100) >= rainProbabilityThreshold ? .rainy : .dry
        }

        func isRainy(_ hour: HourForecast) -> Bool {
            rainState(hour) == .rainy
        }

        func isConsecutive(_ previous: HourForecast, _ next: HourForecast) -> Bool {
            if let previousDate = datePrefix(of: previous.id), let nextDate = datePrefix(of: next.id) {
                return previousDate == nextDate && next.hourOfDay == previous.hourOfDay + 1
            }
            return (next.hourOfDay - previous.hourOfDay + 24) % 24 == 1
        }

        let maxTemperature = valid.map(\.temperature).max() ?? valid[0].temperature

        func nightSegment(isNightHour: (Int) -> Bool) -> [HourForecast] {
            guard let segmentStart = valid.firstIndex(where: { isNightHour($0.hourOfDay) }) else { return [] }
            var segmentEnd = segmentStart
            while segmentEnd + 1 < valid.count
                    && isNightHour(valid[segmentEnd + 1].hourOfDay)
                    && isConsecutive(valid[segmentEnd], valid[segmentEnd + 1]) {
                segmentEnd += 1
            }
            return Array(valid[segmentStart...segmentEnd])
        }

        let eveningSegment = nightSegment { $0 >= 20 }
        let nightHours = eveningSegment.isEmpty ? nightSegment { $0 < 6 } : eveningSegment
        let night: NightKind?
        if let nightMinimum = nightHours.map(\.temperature).min() {
            switch nightMinimum {
            case 23...: night = .warm
            case 18..<23: night = .pleasant
            case 13..<18: night = .cold
            default: night = .veryCold
            }
        } else {
            night = nil
        }

        guard let start = valid.firstIndex(where: isRainy) else {
            let peakIndex = valid.firstIndex { $0.temperature == maxTemperature } ?? 0
            let refreshIndex = valid.indices.dropFirst(peakIndex + 1).first {
                valid[$0].temperature <= maxTemperature - refreshDropWithoutRain
            }
            let kind: RainKind = valid.contains { rainState($0) == .unknown } ? .unknown : .none
            if kind == .unknown && night == nil && refreshIndex == nil && maxTemperature < 30 {
                return nil
            }
            return DayReading(
                rainKind: kind,
                rainStartHour: nil,
                rainEndHour: nil,
                refreshHour: refreshIndex.map { valid[$0].hourOfDay },
                refreshTemperature: refreshIndex.map { valid[$0].temperature },
                maxTemperature: maxTemperature,
                night: night,
                after: .none,
                sunsetTime: sunsetTime
            )
        }

        var end = start
        while end + 1 < valid.count && isRainy(valid[end + 1]) && isConsecutive(valid[end], valid[end + 1]) {
            end += 1
        }
        let run = valid[start...end]
        let rainKind: RainKind
        if run.contains(where: { $0.condition == .thunderstorm }) {
            rainKind = .storm
        } else if run.count <= 2 {
            rainKind = .shower
        } else {
            rainKind = .rain
        }

        let peakBeforeRain = valid[...start].map(\.temperature).max() ?? valid[start].temperature
        let rainSpan = valid[end].hourOfDay - valid[start].hourOfDay
        let refreshIndex = valid.indices.dropFirst(start + 1).first {
            let elapsed = valid[$0].hourOfDay - valid[start].hourOfDay
            return elapsed >= 0 && elapsed <= rainSpan + 2
                && valid[$0].temperature <= peakBeforeRain - refreshDropAfterRain
        }

        let remaining = Array(valid.dropFirst(end + 1))
        let after: AfterKind
        if remaining.isEmpty {
            after = .none
        } else if remaining.contains(where: isRainy) {
            after = .cloudy
        } else {
            let clearCount = remaining.filter { $0.condition == .clear }.count
            after = clearCount * 2 >= remaining.count ? .clears : .cloudy
        }

        return DayReading(
            rainKind: rainKind,
            rainStartHour: valid[start].hourOfDay,
            rainEndHour: (valid[end].hourOfDay + 1) % 24,
            refreshHour: refreshIndex.map { valid[$0].hourOfDay },
            refreshTemperature: refreshIndex.map { valid[$0].temperature },
            maxTemperature: maxTemperature,
            night: night,
            after: after,
            sunsetTime: sunsetTime
        )
    }

    static func validSunset(_ sunset: String?, firstHour: Int) -> String? {
        guard let sunset else { return nil }
        let time = String(sunset.suffix(5))
        let characters = Array(time)
        guard characters.count == 5, characters[2] == ":",
              characters[0].isNumber, characters[1].isNumber,
              characters[3].isNumber, characters[4].isNumber,
              let hour = Int(time.prefix(2)), let minute = Int(time.suffix(2)),
              (0...23).contains(hour), (0...59).contains(minute),
              hour >= Swift.min(Swift.max(firstHour, 0), 23) else { return nil }
        return time
    }

    private static func datePrefix(of id: String) -> String? {
        let characters = Array(id)
        guard characters.count >= 13, characters[4] == "-", characters[7] == "-", characters[10] == "T" else {
            return nil
        }
        let digitPositions = [0, 1, 2, 3, 5, 6, 8, 9, 11, 12]
        guard digitPositions.allSatisfy({ characters[$0].isNumber }) else { return nil }
        return String(id.prefix(10))
    }

    func sentence(language: AppLanguage, system: MeasurementSystem) -> String {
        let locale = language.locale
        func localized(_ key: String) -> String {
            WeatherLocalization.string(key, locale: locale)
        }
        func hour(_ value: Int) -> String {
            RainConfidencePeriod.hourLabel(for: value, locale: locale)
        }

        var parts: [String] = []
        switch rainKind {
        case .unknown:
            break
        case .none:
            parts.append(localized("weather.reading.noRain"))
        case .shower, .rain, .storm:
            let key: String
            switch rainKind {
            case .shower: key = "weather.reading.shower"
            case .storm: key = "weather.reading.storm"
            default: key = "weather.reading.rain"
            }
            parts.append(String(
                format: localized(key),
                locale: locale,
                hour(rainStartHour ?? 0),
                hour(rainEndHour ?? 0)
            ))
        }

        if let refreshHour, let refreshTemperature {
            parts.append(String(
                format: localized("weather.reading.refresh"),
                locale: locale,
                hour(refreshHour),
                system.temperatureLabel(celsius: refreshTemperature)
            ))
        } else if (rainKind == .none || rainKind == .unknown) && maxTemperature >= 30 {
            parts.append(String(
                format: localized("weather.reading.hot"),
                locale: locale,
                system.temperatureLabel(celsius: maxTemperature)
            ))
        } else if rainKind != .none && rainKind != .unknown && maxTemperature >= 28 && night == .warm {
            parts.append(localized("weather.reading.muggy"))
        }

        if let night {
            let nightKey: String
            switch night {
            case .warm: nightKey = "warm"
            case .pleasant: nightKey = "pleasant"
            case .cold: nightKey = "cold"
            case .veryCold: nightKey = "veryCold"
            }
            if rainKind != .none && rainKind != .unknown && after == .clears {
                parts.append(localized("weather.reading.clears.\(nightKey)"))
            } else if rainKind != .none && rainKind != .unknown && after == .cloudy {
                parts.append(localized("weather.reading.cloudy.\(nightKey)"))
            } else {
                parts.append(localized("weather.reading.night.\(nightKey)"))
            }
        }

        if let sunsetTime {
            parts.append(String(
                format: localized("weather.reading.sunset"),
                locale: locale,
                sunsetTime
            ))
        }

        return parts.joined(separator: " ")
    }
}

enum DewPointFeel {
    static func localizationKey(dewPointCelsius: Double?) -> String? {
        guard let dewPointCelsius, dewPointCelsius.isFinite else { return nil }
        switch dewPointCelsius {
        case ..<10: return "weather.detail.air.dry"
        case 10..<16: return "weather.detail.air.comfortable"
        case 16..<18: return "weather.detail.air.humid"
        case 18..<21: return "weather.detail.air.muggy"
        default: return "weather.detail.air.veryMuggy"
        }
    }
}
