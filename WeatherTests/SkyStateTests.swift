import XCTest
@testable import Weather

final class SkyStateTests: XCTestCase {

    func test_skyState_clearDayShowsSun() {
        XCTAssertEqual(SkyState.select(condition: .clear, isDay: true, rainProbability: 0.1), .clearDay)
    }

    func test_skyState_clearNightTurnsSunIntoMoon() {
        XCTAssertEqual(SkyState.select(condition: .clear, isDay: false, rainProbability: 0.1), .clearNight)
    }

    func test_skyState_cloudyDayAndNight() {
        XCTAssertEqual(SkyState.select(condition: .cloudy, isDay: true, rainProbability: 0.2), .cloudy)
        XCTAssertEqual(SkyState.select(condition: .cloudy, isDay: false, rainProbability: 0.2), .cloudyNight)
    }

    func test_skyState_rainingConditionAnimatesCloud() {
        XCTAssertEqual(SkyState.select(condition: .rain, isDay: true, rainProbability: nil), .rain)
        XCTAssertEqual(SkyState.select(condition: .drizzle, isDay: true, rainProbability: 0), .rain)
        XCTAssertEqual(SkyState.select(condition: .thunderstorm, isDay: false, rainProbability: nil), .rainNight)
    }

    func test_skyState_highRainChanceTurnsCloudIntoRain() {
        XCTAssertEqual(SkyState.select(condition: .cloudy, isDay: true, rainProbability: 0.78), .rain)
        XCTAssertEqual(SkyState.select(condition: .cloudy, isDay: true, rainProbability: 0.7), .rain)
        XCTAssertEqual(SkyState.select(condition: .clear, isDay: false, rainProbability: 0.9), .rainNight)
    }

    func test_skyState_belowThresholdKeepsSky() {
        XCTAssertEqual(SkyState.select(condition: .cloudy, isDay: true, rainProbability: 0.69), .cloudy)
        XCTAssertEqual(SkyState.select(condition: .clear, isDay: true, rainProbability: nil), .clearDay)
    }

    func test_skyState_missingIsDayDefaultsToDay() {
        XCTAssertEqual(SkyState.select(condition: .clear, isDay: nil, rainProbability: nil), .clearDay)
        XCTAssertEqual(SkyState.select(condition: .cloudy, isDay: nil, rainProbability: nil), .cloudy)
    }

    func test_skyState_invalidProbabilityIsIgnored() {
        XCTAssertEqual(SkyState.select(condition: .clear, isDay: true, rainProbability: .nan), .clearDay)
        XCTAssertEqual(SkyState.select(condition: .clear, isDay: true, rainProbability: .infinity), .clearDay)
    }

    func test_skyState_fogSnowUnknownKeepSymbol() {
        XCTAssertEqual(SkyState.select(condition: .fog, isDay: true, rainProbability: 0.1), .other)
        XCTAssertEqual(SkyState.select(condition: .snow, isDay: false, rainProbability: 0.1), .other)
        XCTAssertEqual(SkyState.select(condition: .unknown, isDay: true, rainProbability: nil), .other)
    }

    func test_current_decodesIsDayAndToleratesAbsence() throws {
        let json = """
        {"time":"2026-12-20T04:00","temperature_2m":22,"apparent_temperature":22,"relative_humidity_2m":58,"wind_speed_10m":12,"weather_code":2,"is_day":0}
        """
        let current = try JSONDecoder().decode(ForecastResponse.Current.self, from: Data(json.utf8))
        XCTAssertEqual(current.isDay, 0)

        let legacy = """
        {"temperature_2m":22,"apparent_temperature":22,"relative_humidity_2m":58,"wind_speed_10m":12,"weather_code":2}
        """
        let legacyCurrent = try JSONDecoder().decode(ForecastResponse.Current.self, from: Data(legacy.utf8))
        XCTAssertNil(legacyCurrent.isDay)
    }

    func test_skyState_usesCurrentPeriodProbabilityNotFutureSummary() throws {
        let formatter = ISO8601DateFormatter()
        let now = try XCTUnwrap(formatter.date(from: "2026-12-19T14:00:00Z"))
        func makePeriod(_ start: String, _ probability: Double) -> RainConfidencePeriod {
            RainConfidencePeriod(
                start: start,
                probability: probability,
                probabilityOver1mm: probability,
                probabilityOver5mm: 0,
                medianMillimeters: 2,
                lowerMillimeters: 0,
                upperMillimeters: 5,
                confidence: .medium,
                utcOffsetSeconds: 0
            )
        }
        let forecast = RainConfidenceForecast(periods: [
            makePeriod("2026-12-19T12:00", 0.1),
            makePeriod("2026-12-19T18:00", 0.95)
        ], fetchedAt: now, utcOffsetSeconds: 0)
        XCTAssertEqual(forecast.summaryPeriod(now: now)?.probability, 0.95)
        XCTAssertEqual(
            SkyState.select(condition: .clear, isDay: true, rainProbability: forecast.currentPeriodProbability(now: now)),
            .clearDay
        )
        let rainingNow = RainConfidenceForecast(periods: [
            makePeriod("2026-12-19T12:00", 0.9),
            makePeriod("2026-12-19T18:00", 0.1)
        ], fetchedAt: now, utcOffsetSeconds: 0)
        XCTAssertEqual(
            SkyState.select(condition: .cloudy, isDay: true, rainProbability: rainingNow.currentPeriodProbability(now: now)),
            .rain
        )
    }
}
