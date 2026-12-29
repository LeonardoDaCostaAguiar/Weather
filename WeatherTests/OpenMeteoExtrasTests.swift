import XCTest
@testable import Weather

final class OpenMeteoExtrasTests: XCTestCase {

    private func hours(startingAt start: Int) -> [HourForecast] {
        (start..<Swift.min(start + 8, 24)).map { hour in
            HourForecast(
                id: String(format: "2026-12-26T%02lld:00", hour),
                temperature: 28,
                condition: .clear,
                precipitationProbability: 5
            )
        }
    }

    func test_sunsetAppearsInReadingWhenStillAhead() {
        let reading = DayReading.make(hours: hours(startingAt: 14), sunset: "2026-12-26T18:42")
        XCTAssertEqual(reading?.sunsetTime, "18:42")
        XCTAssertTrue(reading?.sentence(language: .portuguese, system: .metric).hasSuffix("Escurece às 18:42.") == true)
        XCTAssertTrue(reading?.sentence(language: .english, system: .metric).hasSuffix("It gets dark at 18:42.") == true)
        XCTAssertTrue(reading?.sentence(language: .spanish, system: .metric).hasSuffix("Oscurece a las 18:42.") == true)
    }

    func test_sunsetOmittedWhenPastOrInvalid() {
        XCTAssertNil(DayReading.make(hours: hours(startingAt: 20), sunset: "2026-12-26T18:42")?.sunsetTime)
        XCTAssertNil(DayReading.make(hours: hours(startingAt: 14), sunset: "banana")?.sunsetTime)
        XCTAssertNil(DayReading.make(hours: hours(startingAt: 14), sunset: "2026-12-26T25:99")?.sunsetTime)
        XCTAssertNil(DayReading.make(hours: hours(startingAt: 14), sunset: nil)?.sunsetTime)
    }

    func test_dewPointFeelThresholds() {
        XCTAssertEqual(DewPointFeel.localizationKey(dewPointCelsius: 5), "weather.detail.air.dry")
        XCTAssertEqual(DewPointFeel.localizationKey(dewPointCelsius: 12), "weather.detail.air.comfortable")
        XCTAssertEqual(DewPointFeel.localizationKey(dewPointCelsius: 17), "weather.detail.air.humid")
        XCTAssertEqual(DewPointFeel.localizationKey(dewPointCelsius: 19), "weather.detail.air.muggy")
        XCTAssertEqual(DewPointFeel.localizationKey(dewPointCelsius: 23), "weather.detail.air.veryMuggy")
        XCTAssertNil(DewPointFeel.localizationKey(dewPointCelsius: nil))
        XCTAssertNil(DewPointFeel.localizationKey(dewPointCelsius: .nan))
    }

    func test_widgetDayRainAndUVLabels() {
        let day = WidgetForecastDay(
            weekday: "Saturday",
            conditionKey: "weather.condition.rain",
            conditionSymbol: "cloud.rain.fill",
            max: 28,
            min: 18,
            precipitationProbability: 78,
            precipitationMillimeters: 8,
            uvIndexMax: 8.4
        )
        XCTAssertEqual(day.uvLabel, "UV 8")
        XCTAssertFalse(day.rainMillimetersLabel.isEmpty)
        XCTAssertTrue(day.isSemanticallyValid)
    }

    func test_widgetDayRejectsInvalidRainAndUV() {
        var day = WidgetForecastDay(
            weekday: "Saturday",
            conditionKey: "weather.condition.rain",
            conditionSymbol: "cloud.rain.fill",
            max: 28,
            min: 18,
            precipitationMillimeters: -1
        )
        XCTAssertFalse(day.isSemanticallyValid)
        day.precipitationMillimeters = 8
        day.uvIndexMax = 99
        XCTAssertFalse(day.isSemanticallyValid)
    }

    func test_forecastDecodesGustsDewPointSunsetAndRainSum() throws {
        let json = """
        {"current":{"time":"2026-12-26T14:00","temperature_2m":31,"apparent_temperature":34,"relative_humidity_2m":58,"wind_speed_10m":12,"wind_gusts_10m":28,"dew_point_2m":19,"weather_code":2,"is_day":1},
         "daily":{"time":["2026-12-26"],"weather_code":[61],"temperature_2m_max":[31],"temperature_2m_min":[20],"uv_index_max":[8.5],"precipitation_probability_max":[78],"precipitation_sum":[8.2],"sunset":["2026-12-26T18:42"]},
         "hourly":{"time":["2026-12-26T14:00"],"temperature_2m":[31],"weather_code":[2],"precipitation_probability":[10]}}
        """
        let forecast = try JSONDecoder().decode(ForecastResponse.self, from: Data(json.utf8))
        XCTAssertEqual(forecast.current.windGusts, 28)
        XCTAssertEqual(forecast.current.dewPoint, 19)
        XCTAssertEqual(forecast.daily.precipitationSum?.first ?? nil, 8.2)
        XCTAssertEqual(forecast.daily.sunset?.first ?? nil, "2026-12-26T18:42")
    }
}
