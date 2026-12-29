import XCTest
@testable import Weather

final class DayReadingTests: XCTestCase {

    private func hours(_ entries: [(Int, Double, WeatherCondition, Int?)]) -> [HourForecast] {
        entries.map { entry in
            HourForecast(
                id: String(format: "2026-12-22T%02lld:00", entry.0),
                temperature: entry.1,
                condition: entry.2,
                precipitationProbability: entry.3
            )
        }
    }

    private func showerHours() -> [HourForecast] {
        hours([
            (14, 31, .clear, 10),
            (15, 32, .clear, 20),
            (16, 31, .cloudy, 40),
            (17, 29, .rain, 78),
            (18, 24, .cloudy, 30),
            (19, 24, .clear, 10),
            (20, 24, .clear, 5),
            (21, 24, .clear, 5),
            (22, 24, .clear, 5),
            (23, 24, .clear, 5)
        ])
    }

    func test_dayReading_showerRefreshesAndClearsWarmNight() {
        let reading = DayReading.make(hours: showerHours())

        XCTAssertEqual(reading?.rainKind, .shower)
        XCTAssertEqual(reading?.rainStartHour, 17)
        XCTAssertEqual(reading?.rainEndHour, 18)
        XCTAssertEqual(reading?.refreshHour, 18)
        XCTAssertEqual(reading?.refreshTemperature, 24)
        XCTAssertEqual(reading?.after, .clears)
        XCTAssertEqual(reading.flatMap(\.night), .warm)
        XCTAssertEqual(
            reading?.sentence(language: .portuguese, system: .metric),
            "Pancada entre 17h e 18h. Refresca às 18h, cai para 24°C. Depois o céu limpa, noite morna."
        )
    }

    func test_dayReading_showerSentenceInEnglishSpanishAndImperial() {
        let reading = DayReading.make(hours: showerHours())

        XCTAssertEqual(
            reading?.sentence(language: .english, system: .imperial),
            "A shower between 5 PM and 6 PM. It cools down at 6 PM, dropping to 75°F. Then the sky clears, warm night."
        )
        XCTAssertEqual(
            reading?.sentence(language: .spanish, system: .metric),
            "Chubasco entre 17 h y 18 h. Refresca a las 18 h, baja a 24°C. Después el cielo despeja, noche cálida."
        )
    }

    func test_dayReading_firmHotDaySaysNoRainAndNoRefresh() {
        let reading = DayReading.make(hours: hours([
            (12, 30, .clear, 0),
            (14, 32, .clear, 0),
            (16, 33, .clear, 5),
            (18, 32, .clear, 5),
            (20, 31, .clear, 0),
            (22, 30, .clear, 0),
            (23, 30, .clear, 0)
        ]))

        XCTAssertEqual(reading?.rainKind, .some(.none))
        XCTAssertNil(reading?.refreshHour)
        XCTAssertEqual(
            reading?.sentence(language: .portuguese, system: .metric),
            "Sem chuva hoje. Calor firme, máxima de 33°C. Noite morna."
        )
    }

    func test_dayReading_coldFrontWithoutRainRefreshes() {
        let reading = DayReading.make(hours: hours([
            (14, 28, .cloudy, 20),
            (16, 27, .cloudy, 30),
            (18, 26, .cloudy, 30),
            (19, 21, .cloudy, 20),
            (20, 19, .clear, 10),
            (21, 18, .clear, 5),
            (22, 17, .clear, 5),
            (23, 16, .clear, 5)
        ]))

        XCTAssertEqual(reading?.rainKind, .some(.none))
        XCTAssertEqual(reading?.refreshHour, 19)
        XCTAssertEqual(reading?.refreshTemperature, 21)
        XCTAssertEqual(reading.flatMap(\.night), .cold)
        XCTAssertEqual(
            reading?.sentence(language: .portuguese, system: .metric),
            "Sem chuva hoje. Refresca às 19h, cai para 21°C. Noite fria."
        )
    }

    func test_dayReading_longRainColdNight() {
        let reading = DayReading.make(hours: hours([
            (14, 26, .cloudy, 40),
            (15, 25, .rain, 80),
            (16, 24, .rain, 85),
            (17, 20, .rain, 90),
            (18, 18, .rain, 80),
            (19, 16, .cloudy, 40),
            (20, 15, .cloudy, 30),
            (22, 13, .cloudy, 10),
            (23, 13, .clear, 10)
        ]))

        XCTAssertEqual(reading?.rainKind, .rain)
        XCTAssertEqual(reading?.rainStartHour, 15)
        XCTAssertEqual(reading?.rainEndHour, 19)
        XCTAssertEqual(reading?.refreshHour, 17)
        XCTAssertEqual(reading.flatMap(\.night), .cold)
        XCTAssertEqual(
            reading?.sentence(language: .portuguese, system: .metric),
            "Chuva entre 15h e 19h. Refresca às 17h, cai para 20°C. Depois segue nublado, noite fria."
        )
    }

    func test_dayReading_smallDropAfterRainPromisesNoRefresh() {
        let reading = DayReading.make(hours: hours([
            (15, 30, .clear, 10),
            (16, 30, .cloudy, 40),
            (17, 29, .rain, 70),
            (18, 28, .cloudy, 30),
            (20, 28, .cloudy, 20),
            (22, 27, .cloudy, 10),
            (23, 26, .cloudy, 10)
        ]))

        XCTAssertEqual(reading?.rainKind, .shower)
        XCTAssertNil(reading?.refreshHour)
        XCTAssertEqual(
            reading?.sentence(language: .portuguese, system: .metric),
            "Pancada entre 17h e 18h. Segue abafado. Depois segue nublado, noite morna."
        )
    }

    func test_dayReading_probabilityAloneMarksRainWindow() {
        let reading = DayReading.make(hours: hours([
            (15, 29, .cloudy, 20),
            (16, 28, .cloudy, 55),
            (17, 25, .cloudy, 60),
            (18, 24, .clear, 10),
            (20, 22, .clear, 5),
            (22, 21, .clear, 5)
        ]))

        XCTAssertEqual(reading?.rainKind, .shower)
        XCTAssertEqual(reading?.rainStartHour, 16)
        XCTAssertEqual(reading?.refreshHour, 17)
    }

    func test_dayReading_thunderstormIsStorm() {
        let reading = DayReading.make(hours: hours([
            (16, 30, .cloudy, 40),
            (17, 27, .thunderstorm, 90),
            (18, 23, .cloudy, 30),
            (20, 22, .clear, 10),
            (22, 21, .clear, 5)
        ]))

        XCTAssertEqual(reading?.rainKind, .storm)
        XCTAssertTrue(reading?.sentence(language: .portuguese, system: .metric).hasPrefix("Temporal entre 17h e 18h.") == true)
    }

    func test_dayReading_tooFewHoursReturnsNil() {
        XCTAssertNil(DayReading.make(hours: hours([(12, 25, .clear, 0), (13, 26, .clear, 0)])))
        XCTAssertNil(DayReading.make(hours: []))
    }

    func test_dayReading_nonFiniteTemperaturesAreIgnored() {
        let reading = DayReading.make(hours: hours([
            (14, .nan, .clear, 0),
            (15, 30, .clear, 0),
            (17, 31, .clear, 0),
            (20, 27, .clear, 0),
            (22, 26, .clear, 0)
        ]))

        XCTAssertEqual(reading?.maxTemperature, 31)
        XCTAssertEqual(reading?.rainKind, .some(.none))
    }

    private func datedHours(_ entries: [(String, Int, Double, WeatherCondition, Int?)]) -> [HourForecast] {
        entries.map { entry in
            HourForecast(
                id: String(format: "%@T%02lld:00", entry.0, entry.1),
                temperature: entry.2,
                condition: entry.3,
                precipitationProbability: entry.4
            )
        }
    }

    func test_dayReading_clipsToFirstLocalDate() {
        var entries: [(String, Int, Double, WeatherCondition, Int?)] = (14...23).map {
            ("2026-12-22", $0, 25, .clear, 0)
        }
        entries += (0...5).map { hour -> (String, Int, Double, WeatherCondition, Int?) in ("2026-12-23", hour, 20, .rain, 90) }
        let reading = DayReading.make(hours: datedHours(entries))
        XCTAssertEqual(reading?.rainKind, .some(.none))
        XCTAssertTrue(reading?.sentence(language: .portuguese, system: .metric).hasPrefix("Sem chuva hoje.") == true)
    }

    func test_dayReading_unknownConditionWithoutProbabilityIsNotNoRain() {
        let reading = DayReading.make(hours: hours([
            (14, 28, .clear, 0),
            (15, 29, .clear, 0),
            (16, 29, .unknown, nil),
            (20, 24, .clear, 0),
            (21, 24, .clear, 0)
        ]))
        XCTAssertEqual(reading?.rainKind, .unknown)
        XCTAssertFalse(reading?.sentence(language: .portuguese, system: .metric).contains("Sem chuva") == true)
    }

    func test_dayReading_nonConsecutiveRainyHoursBreakWindow() {
        let reading = DayReading.make(hours: hours([
            (14, 28, .cloudy, 20),
            (15, 26, .rain, 80),
            (16, 25, .rain, 80),
            (18, 24, .rain, 80),
            (19, 23, .rain, 80),
            (20, 22, .clear, 0),
            (21, 22, .clear, 0)
        ]))
        XCTAssertEqual(reading?.rainKind, .shower)
        XCTAssertEqual(reading?.rainStartHour, 15)
        XCTAssertEqual(reading?.rainEndHour, 17)
        XCTAssertEqual(reading?.after, .cloudy)
    }

    func test_dayReading_noNightHoursInventsNoNight() {
        let reading = DayReading.make(hours: hours([
            (10, 25, .clear, 0),
            (12, 26, .clear, 0),
            (14, 26, .clear, 0),
            (16, 25, .clear, 0),
            (17, 24, .clear, 0)
        ]))
        XCTAssertEqual(reading?.rainKind, .some(.none))
        XCTAssertNil(reading.flatMap(\.night))
        XCTAssertEqual(reading?.sentence(language: .portuguese, system: .metric), "Sem chuva hoje.")
    }

    func test_dayReading_singleNightSegmentIsTonight() {
        let reading = DayReading.make(hours: hours([
            (2, 10, .clear, 0),
            (3, 10, .clear, 0),
            (4, 10, .clear, 0),
            (5, 10, .clear, 0),
            (12, 28, .clear, 0),
            (20, 24, .clear, 0),
            (21, 24, .clear, 0),
            (22, 24, .clear, 0),
            (23, 24, .clear, 0)
        ]))
        XCTAssertEqual(reading.flatMap(\.night), .warm)
    }

    func test_dayReading_nightSegmentBreaksOnGap() {
        let reading = DayReading.make(hours: hours([
            (14, 28, .clear, 0),
            (15, 28, .clear, 0),
            (16, 27, .clear, 0),
            (20, 24, .clear, 0),
            (22, 10, .clear, 0),
            (23, 10, .clear, 0)
        ]))
        XCTAssertEqual(reading.flatMap(\.night), .warm)
    }

    func test_dayReading_lateEveningClippedBelowFourHoursReturnsNil() {
        var entries: [(String, Int, Double, WeatherCondition, Int?)] = [
            ("2026-12-22", 22, 24, .clear, 0),
            ("2026-12-22", 23, 24, .clear, 0)
        ]
        entries += (0...9).map { hour -> (String, Int, Double, WeatherCondition, Int?) in ("2026-12-23", hour, 24, .clear, 0) }
        XCTAssertNil(DayReading.make(hours: datedHours(entries)))
    }
}
