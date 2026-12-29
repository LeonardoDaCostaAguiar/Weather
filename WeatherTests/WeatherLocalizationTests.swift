import XCTest
@testable import Weather

final class WeatherLocalizationTests: XCTestCase {

    func test_weatherConditionsAreTranslatedInPortugueseEnglishAndSpanish() {
        let locales: [(String, [String])] = [
            ("pt-BR", ["Céu limpo", "Nublado", "Neblina", "Garoa", "Chuva", "Neve", "Tempestade", "Condição desconhecida"]),
            ("en", ["Clear", "Cloudy", "Fog", "Drizzle", "Rain", "Snow", "Thunderstorm", "Unknown condition"]),
            ("es", ["Despejado", "Nublado", "Niebla", "Llovizna", "Lluvia", "Nieve", "Tormenta", "Condición desconocida"])
        ]
        let conditions: [WeatherCondition] = [.clear, .cloudy, .fog, .drizzle, .rain, .snow, .thunderstorm, .unknown]

        for (identifier, expected) in locales {
            let locale = Locale(identifier: identifier)
            XCTAssertEqual(conditions.map { $0.localizedDescription(locale: locale) }, expected, "locale \(identifier)")
        }
    }

    func test_weatherInterfaceAndWidgetStringsExistForAllSupportedLocales() {
        let expectations: [(String, String, String, String)] = [
            ("weather.search.prompt", "Buscar uma cidade", "Search for a city", "Buscar una ciudad"),
            ("weather.detail.feelsLike", "Sensação térmica", "Feels like", "Sensación térmica"),
            ("weather.day.today", "Hoje", "Today", "Hoy"),
            ("widget.forecast.name", "Clima e previsão", "Weather Forecast", "Pronóstico del tiempo"),
            ("weather.error.cityNotFound", "Não encontramos essa cidade. Tente outro nome.", "We couldn't find that city. Try another name.", "No encontramos esa ciudad. Prueba con otro nombre.")
        ]

        for (key, portuguese, english, spanish) in expectations {
            XCTAssertEqual(WeatherLocalization.string(key, locale: Locale(identifier: "pt-BR")), portuguese, key)
            XCTAssertEqual(WeatherLocalization.string(key, locale: Locale(identifier: "en")), english, key)
            XCTAssertEqual(WeatherLocalization.string(key, locale: Locale(identifier: "es")), spanish, key)
        }
    }

    func test_todayWidgetLabelUsesSelectedLocale() {
        let day = WidgetWeatherDayFixture.makeDay()

        XCTAssertEqual(day.weekdayLabel(isToday: true, locale: Locale(identifier: "pt-BR")), "Hoje")
        XCTAssertEqual(day.weekdayLabel(isToday: true, locale: Locale(identifier: "en")), "Today")
        XCTAssertEqual(day.weekdayLabel(isToday: true, locale: Locale(identifier: "es")), "Hoy")
    }

    func test_allCatalogKeysResolveInPortugueseEnglishAndSpanish() {
        let keys = [
            "weather.accessibility.forecast", "weather.accessibility.off", "weather.accessibility.on", "weather.air.index",
            "weather.air.level.extremelyPoor", "weather.air.level.fair", "weather.air.level.good", "weather.air.level.moderate",
            "weather.air.level.poor", "weather.air.level.unknown", "weather.air.level.veryPoor", "weather.air.pm25",
            "weather.air.pm25.detail", "weather.air.title", "weather.chart.accessibility.day", "weather.chart.day",
            "weather.chart.high", "weather.chart.low", "weather.chart.series", "weather.chart.temperature",
            "weather.chart.title", "weather.condition.clear", "weather.condition.cloudy", "weather.condition.drizzle",
            "weather.condition.fog", "weather.condition.rain", "weather.condition.snow", "weather.condition.thunderstorm",
            "weather.condition.unknown", "weather.day.today", "weather.detail.air.comfortable", "weather.detail.air.dry", "weather.detail.air.humid",
            "weather.detail.air.muggy", "weather.detail.air.veryMuggy", "weather.detail.feelsLike", "weather.detail.humidity",
            "weather.detail.wind", "weather.detail.wind.gusts", "weather.reading.sunset", "weather.empty.message", "weather.empty.title", "weather.error.badResponse",
            "weather.error.cityNotFound", "weather.error.emptyCity", "weather.error.invalidURL", "weather.error.locationPermission",
            "weather.error.locationTimedOut", "weather.error.locationUnavailable", "weather.error.offline", "weather.error.timedOut",
            "weather.error.title", "weather.loading", "weather.location.current", "weather.map.pinAccessibility",
            "weather.map.unavailable", "weather.poweredBy", "weather.rain.accessibility.period",
            "weather.rain.alert.enable", "weather.rain.alert.threshold", "weather.rain.alert.title", "weather.rain.confidence.high",
            "weather.rain.confidence.high.detail", "weather.rain.confidence.low", "weather.rain.confidence.low.detail", "weather.rain.confidence.medium",
            "weather.rain.confidence.medium.detail", "weather.rain.headline", "weather.rain.intensity.heavy", "weather.rain.intensity.light",
            "weather.rain.intensity.moderate", "weather.rain.periods", "weather.rain.summary", "weather.rain.title",
            "weather.rain.volume", "weather.rain.widget.chance",
            "weather.reading.title", "weather.retry", "weather.reading.shower", "weather.reading.rain", "weather.reading.storm", "weather.reading.noRain", "weather.reading.refresh", "weather.reading.hot", "weather.reading.muggy", "weather.reading.clears.warm", "weather.reading.clears.pleasant", "weather.reading.clears.cold", "weather.reading.clears.veryCold", "weather.reading.cloudy.warm", "weather.reading.cloudy.pleasant", "weather.reading.cloudy.cold", "weather.reading.cloudy.veryCold", "weather.reading.night.warm", "weather.reading.night.pleasant", "weather.reading.night.cold", "weather.reading.night.veryCold", "weather.inmet.source", "weather.inmet.title", "weather.inmet.until", "weather.inmet.alert.enable", "weather.inmet.alert.detail", "weather.inmet.notification.title", "weather.hourly.accessibility", "weather.hourly.accessibility.unknownRain", "weather.search.button", "weather.search.chooseCity", "weather.search.city",
            "weather.search.clear", "weather.search.prompt", "weather.search.useLocation", "weather.section.details",
            "weather.section.forecast", "weather.section.hourly", "weather.settings.imperial",
            "weather.settings.language", "weather.settings.measurement", "weather.settings.metric", "weather.settings.open",
            "weather.settings.appearance", "weather.settings.appearance.dark", "weather.settings.appearance.light", "weather.settings.appearance.system", "weather.settings.rain.detail", "weather.settings.title", "weather.splash.tagline", "weather.uv.advice.extreme",
            "weather.uv.advice.high", "weather.uv.advice.low", "weather.uv.advice.moderate", "weather.uv.advice.veryHigh",
            "weather.uv.level.extreme", "weather.uv.level.high", "weather.uv.level.low", "weather.uv.level.moderate",
            "weather.uv.level.veryHigh", "weather.uv.title", "widget.current.description", "widget.current.name",
            "widget.empty.current", "widget.empty.forecast", "widget.forecast.description", "widget.forecast.name",
            "widget.updatedAt", "widget.updatedOn",
        ]
        for identifier in ["pt-BR", "en", "es"] {
            let locale = Locale(identifier: identifier)
            for key in keys {
                let value = WeatherLocalization.string(key, locale: locale)
                XCTAssertNotEqual(value, key, "\(identifier) \(key)")
                XCTAssertFalse(value.isEmpty, "\(identifier) \(key)")
            }
        }
    }


    func test_temperatureLabel_clampsCelsiusBeforeFahrenheitConversion() {
        XCTAssertEqual(MeasurementSystem.metric.temperatureLabel(celsius: 100), "100°C")
        XCTAssertEqual(MeasurementSystem.imperial.temperatureLabel(celsius: 100), "212°F")
        XCTAssertEqual(MeasurementSystem.imperial.temperatureLabel(celsius: 500), "212°F")
        XCTAssertEqual(MeasurementSystem.metric.temperatureLabel(celsius: -500), "-100°C")
        XCTAssertEqual(MeasurementSystem.imperial.temperatureLabel(celsius: -500), "-148°F")
        XCTAssertEqual(MeasurementSystem.metric.temperatureLabel(celsius: -40), "-40°C")
        XCTAssertEqual(MeasurementSystem.imperial.temperatureLabel(celsius: -40), "-40°F")
    }

    func test_temperatureLabel_nonFiniteIsNotZero() {
        XCTAssertEqual(MeasurementSystem.metric.temperatureLabel(celsius: .nan), "—")
        XCTAssertEqual(MeasurementSystem.imperial.temperatureLabel(celsius: .infinity), "—")
        XCTAssertEqual(MeasurementSystem.imperial.temperatureLabel(celsius: -.infinity, includeUnit: false), "—")
    }

    func test_chartAccessibilitySummary_includesHighAndLowPerDay() {
        let days = [
            DayForecast(id: "2026-12-26", weekday: "Saturday", condition: .rain, max: 28, min: 18),
            DayForecast(id: "2026-12-27", weekday: "Sunday", condition: .clear, max: 30, min: 19)
        ]
        let summary = TemperatureChartData(days: days, locale: Locale(identifier: "pt-BR"))
            .accessibilitySummary(system: .metric, locale: Locale(identifier: "pt-BR"))
        XCTAssertTrue(summary.contains("Temperaturas"))
        XCTAssertTrue(summary.contains("máxima 28°C"))
        XCTAssertTrue(summary.contains("mínima 18°C"))
        XCTAssertTrue(summary.contains("máxima 30°C"))
        XCTAssertTrue(summary.contains("mínima 19°C"))
    }

    func test_missingKeyReturnsTheKeyItself() {
        XCTAssertEqual(
            WeatherLocalization.string("weather.does.not.exist", locale: Locale(identifier: "pt-BR")),
            "weather.does.not.exist"
        )
    }
}

private enum WidgetWeatherDayFixture {
    static func makeDay() -> WidgetForecastDay {
        WidgetForecastDay(weekday: "Monday", conditionKey: "weather.condition.clear", conditionSymbol: "sun.max.fill", max: 20, min: 10)
    }
}
