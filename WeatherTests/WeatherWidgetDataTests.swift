import XCTest
@testable import Weather

final class WeatherWidgetDataTests: XCTestCase {

    func test_temperatureLabel_roundsToNearestWholeDegree() {
        XCTAssertEqual(WidgetWeatherSnapshot.temperatureLabel(for: 24.4), "24°C")
        XCTAssertEqual(WidgetWeatherSnapshot.temperatureLabel(for: 24.5), "25°C")
        XCTAssertEqual(WidgetWeatherSnapshot.temperatureLabel(for: -2.6), "-3°C")
    }

    func test_mediumWidget_showsFiveForecastDays() {
        let snapshot = makeSnapshot()

        XCTAssertEqual(snapshot.forecastsForMediumWidget.count, 5)
        XCTAssertEqual(snapshot.forecastsForMediumWidget.map(\.weekday), [
            "Segunda-Feira", "Terça-Feira", "Quarta-Feira", "Quinta-Feira", "Sexta-Feira"
        ])
    }

    func test_forecastDay_usesTodayAndThreeLetterWeekdayLabels() {
        let today = makeSnapshot().forecasts[0]
        let tomorrow = makeSnapshot().forecasts[1]

        XCTAssertEqual(today.weekdayLabel(isToday: true, locale: Locale(identifier: "pt-BR")), "Hoje")
        XCTAssertEqual(tomorrow.weekdayLabel(isToday: false, locale: Locale(identifier: "pt-BR")), "Ter")
        XCTAssertEqual(today.highLabel, "28°C")
        XCTAssertEqual(today.lowLabel, "18°C")
    }

    func test_snapshot_roundTripsThroughSharedWidgetEncoding() throws {
        let snapshot = makeSnapshot()
        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(WidgetWeatherSnapshot.self, from: data)

        XCTAssertEqual(decoded, snapshot)
    }

    func test_snapshot_initFromCityWeather_mapsFieldsAndCoordinates() {
        var weather = Fixtures.cityWeather()
        weather.latitude = -22.90556
        weather.longitude = -47.06083

        let snapshot = WidgetWeatherSnapshot(from: weather)

        XCTAssertEqual(snapshot.cityName, "Campinas")
        XCTAssertEqual(snapshot.temperature, 24.5)
        XCTAssertEqual(snapshot.conditionKey, "weather.condition.cloudy")
        XCTAssertEqual(snapshot.conditionSymbol, "cloud.fill")
        XCTAssertEqual(snapshot.forecasts.count, 1)
        XCTAssertEqual(snapshot.forecasts[0].weekday, "Domingo")
        XCTAssertEqual(snapshot.latitude, -22.90556)
        XCTAssertEqual(snapshot.longitude, -47.06083)
    }

    func test_snapshot_roundTrip_preservesCoordinates() throws {
        let snapshot = WidgetWeatherSnapshot(
            cityName: "Campinas",
            temperature: 24.5,
            conditionKey: "weather.condition.cloudy",
            conditionSymbol: "cloud.fill",
            forecasts: [],
            latitude: -22.90556,
            longitude: -47.06083
        )

        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(WidgetWeatherSnapshot.self, from: data)

        XCTAssertEqual(decoded, snapshot)
        XCTAssertEqual(decoded.latitude, -22.90556)
        XCTAssertEqual(decoded.longitude, -47.06083)
    }

    func test_snapshot_decodesLegacyDataWithoutCoordinates() throws {
        let legacyJSON = """
        {"cityName":"Campinas","temperature":24.5,"conditionKey":"weather.condition.cloudy","conditionSymbol":"cloud.fill","forecasts":[]}
        """

        let decoded = try JSONDecoder().decode(WidgetWeatherSnapshot.self, from: Data(legacyJSON.utf8))

        XCTAssertEqual(decoded.cityName, "Campinas")
        XCTAssertNil(decoded.latitude)
        XCTAssertNil(decoded.longitude)
        XCTAssertNil(decoded.updatedAt)
        XCTAssertTrue(decoded.isStale())
    }

    func test_snapshot_staleAfterOneHour() {
        var snapshot = makeSnapshot()
        let now = Date()
        snapshot.updatedAt = now.addingTimeInterval(-3_601)

        XCTAssertTrue(snapshot.isStale(now: now))
        snapshot.updatedAt = now.addingTimeInterval(-3_599)
        XCTAssertFalse(snapshot.isStale(now: now))
    }

    func test_forecastDay_yesterdayIsNotLabeledToday() throws {
        let yesterday = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -1, to: Date()))
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let day = WidgetForecastDay(
            date: formatter.string(from: yesterday),
            weekday: "Monday",
            conditionKey: "weather.condition.clear",
            conditionSymbol: "sun.max.fill",
            max: 28,
            min: 18
        )

        XCTAssertNotEqual(
            day.weekdayLabel(isToday: true, locale: Locale(identifier: "pt-BR")),
            WeatherLocalization.string("weather.day.today", locale: Locale(identifier: "pt-BR"))
        )
    }

    private func makeSnapshot() -> WidgetWeatherSnapshot {
        WidgetWeatherSnapshot(
            cityName: "Campinas",
            temperature: 24.5,
            conditionKey: "weather.condition.cloudy",
            conditionSymbol: "cloud.fill",
            forecasts: [
                WidgetForecastDay(weekday: "Segunda-Feira", conditionKey: "weather.condition.rain", conditionSymbol: "cloud.rain.fill", max: 28, min: 18),
                WidgetForecastDay(weekday: "Terça-Feira", conditionKey: "weather.condition.cloudy", conditionSymbol: "cloud.fill", max: 27, min: 19),
                WidgetForecastDay(weekday: "Quarta-Feira", conditionKey: "weather.condition.clear", conditionSymbol: "sun.max.fill", max: 30, min: 18),
                WidgetForecastDay(weekday: "Quinta-Feira", conditionKey: "weather.condition.drizzle", conditionSymbol: "cloud.drizzle.fill", max: 25, min: 17),
                WidgetForecastDay(weekday: "Sexta-Feira", conditionKey: "weather.condition.clear", conditionSymbol: "sun.max.fill", max: 29, min: 18),
                WidgetForecastDay(weekday: "Sábado", conditionKey: "weather.condition.clear", conditionSymbol: "sun.max.fill", max: 31, min: 20),
            ]
        )
    }
}
