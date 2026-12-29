import XCTest
@testable import Weather

final class WeatherWidgetDataTests: XCTestCase {

    func test_temperatureLabel_roundsToNearestWholeDegree() {
        XCTAssertEqual(WidgetWeatherSnapshot.temperatureLabel(for: 24.4, system: .metric), "24°C")
        XCTAssertEqual(WidgetWeatherSnapshot.temperatureLabel(for: 24.5, system: .metric), "25°C")
        XCTAssertEqual(WidgetWeatherSnapshot.temperatureLabel(for: -2.6, system: .metric), "-3°C")
        XCTAssertEqual(WidgetWeatherSnapshot.temperatureLabel(for: 24.5, system: .imperial), "76°F")
    }

    func test_mediumWidget_showsFourNextDaysWithRain() {
        let snapshot = makeSnapshot()

        XCTAssertEqual(snapshot.forecastsForMediumWidget.count, 4)
        XCTAssertEqual(snapshot.forecastsForMediumWidget.map(\.weekday), [
            "Terça-Feira", "Quarta-Feira", "Quinta-Feira", "Sexta-Feira"
        ])
        XCTAssertEqual(snapshot.forecastsForMediumWidget.map(\.rainLabel), ["64%", "20%", "90%", "42%"])
    }

    func test_forecastDay_rainLabelClampsAndHandlesMissing() {
        var day = makeSnapshot().forecasts[0]
        XCTAssertEqual(day.rainLabel, "78%")
        day.precipitationProbability = 140
        XCTAssertEqual(day.rainLabel, "100%")
        day.precipitationProbability = nil
        XCTAssertEqual(day.rainLabel, "—")
    }

    func test_forecastDay_usesTodayAndThreeLetterWeekdayLabels() {
        let today = makeSnapshot().forecasts[0]
        let tomorrow = makeSnapshot().forecasts[1]

        XCTAssertEqual(today.weekdayLabel(isToday: true, locale: Locale(identifier: "pt-BR")), "Hoje")
        XCTAssertEqual(tomorrow.weekdayLabel(isToday: false, locale: Locale(identifier: "pt-BR")), "Ter")
        XCTAssertEqual(today.highLabel(system: .metric), "28°C")
        XCTAssertEqual(today.lowLabel(system: .metric), "18°C")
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

    func test_mediumDayCards_identicalSizeFitsWidget() {
        let size = NeuLayout.mediumDayCardSize(availableWidth: 364, availableHeight: 170)
        let totalWidth = NeuLayout.dayCardMediumPadding * 2
            + NeuLayout.dayCardMediumCurrentWidth
            + NeuLayout.dayCardMediumSectionSpacing
            + size.width * CGFloat(NeuLayout.dayCardMediumSlots)
            + NeuLayout.dayCardSpacing * CGFloat(NeuLayout.dayCardMediumSlots - 1)
        XCTAssertEqual(totalWidth, 364, accuracy: 0.01)
        XCTAssertEqual(size.height, NeuLayout.dayCardMediumMaxHeight)
        XCTAssertLessThanOrEqual(size.height + NeuLayout.dayCardMediumPadding * 2, 170)

        let small = NeuLayout.mediumDayCardSize(availableWidth: 329, availableHeight: 155)
        XCTAssertGreaterThanOrEqual(small.width, 40)
        XCTAssertLessThanOrEqual(small.height + NeuLayout.dayCardMediumPadding * 2, 155)
    }

    func test_mediumDayContent_fitsCardAtEveryWidgetHeight() {
        for height in [CGFloat(170), 158, 155, 148, 140] {
            let size = NeuLayout.mediumDayCardSize(availableWidth: 329, availableHeight: height)
            let metrics = NeuLayout.mediumDayContentMetrics(cardHeight: size.height)
            XCTAssertLessThanOrEqual(size.height + NeuLayout.dayCardMediumPadding * 2, height)
            XCTAssertLessThanOrEqual(metrics.contentHeight + 12, size.height, "height \(height)")
        }
    }

    func test_widgetBackground_matchesForcedAppearance() {
        XCTAssertNil(Neu.backgroundHex(for: .system))
        XCTAssertEqual(Neu.backgroundHex(for: .light), Neu.backgroundLightHex)
        XCTAssertEqual(Neu.backgroundHex(for: .dark), Neu.backgroundDarkHex)
    }

    func test_widgetStore_roundTripsThroughIsolatedDefaults() {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        let other = TestDefaults.make()
        defer { other.defaults.removePersistentDomain(forName: other.suiteName) }
        let snapshot = makeSnapshot()

        WidgetWeatherStore.save(snapshot, reloadTimelines: false, defaults: isolated.defaults)

        XCTAssertEqual(WidgetWeatherStore.load(defaults: isolated.defaults), snapshot)
        XCTAssertNil(WidgetWeatherStore.load(defaults: other.defaults))
    }

    func test_snapshot_updatedFarInTheFutureIsStale() {
        var snapshot = makeSnapshot()
        let now = Date(timeIntervalSince1970: 1_000_000)
        snapshot.updatedAt = now.addingTimeInterval(3_600)
        XCTAssertTrue(snapshot.isStale(now: now))
        snapshot.updatedAt = now.addingTimeInterval(60)
        XCTAssertFalse(snapshot.isStale(now: now))
    }


    func test_snapshot_newFieldsRoundTripAndLegacyFieldsAreOptional() throws {
        var snapshot = makeSnapshot()
        snapshot.utcOffsetSeconds = -10_800
        let decoded = try JSONDecoder().decode(
            WidgetWeatherSnapshot.self,
            from: JSONEncoder().encode(snapshot)
        )
        XCTAssertEqual(decoded, snapshot)
        XCTAssertEqual(decoded.schemaVersion, WidgetWeatherSnapshot.currentSchemaVersion)
        XCTAssertEqual(decoded.utcOffsetSeconds, -10_800)

        let legacyJSON = """
        {"cityName":"Campinas","temperature":24.5,"conditionKey":"weather.condition.cloudy","conditionSymbol":"cloud.fill","forecasts":[]}
        """
        let legacy = try JSONDecoder().decode(WidgetWeatherSnapshot.self, from: Data(legacyJSON.utf8))
        XCTAssertNil(legacy.schemaVersion)
        XCTAssertNil(legacy.utcOffsetSeconds)
        XCTAssertNil(legacy.rainSummary)
    }

    func test_snapshot_malformedRainSummaryDoesNotDiscardSnapshot() throws {
        let json = """
        {"cityName":"Campinas","temperature":24.5,"conditionKey":"weather.condition.cloudy","conditionSymbol":"cloud.fill","forecasts":[],"rainSummary":{"start":123,"probability":"high"}}
        """
        let decoded = try JSONDecoder().decode(WidgetWeatherSnapshot.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.cityName, "Campinas")
        XCTAssertNil(decoded.rainSummary)

        let stringJSON = """
        {"cityName":"Campinas","temperature":24.5,"conditionKey":"weather.condition.cloudy","conditionSymbol":"cloud.fill","forecasts":[],"rainSummary":"broken"}
        """
        let stringDecoded = try JSONDecoder().decode(WidgetWeatherSnapshot.self, from: Data(stringJSON.utf8))
        XCTAssertEqual(stringDecoded.cityName, "Campinas")
        XCTAssertNil(stringDecoded.rainSummary)
    }

    func test_widgetStore_legacySnapshotLoadsWithCurrentSchemaVersion() {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        let legacyJSON = """
        {"cityName":"Campinas","temperature":24.5,"conditionKey":"weather.condition.cloudy","conditionSymbol":"cloud.fill","forecasts":[]}
        """
        isolated.defaults.set(Data(legacyJSON.utf8), forKey: WidgetWeatherSnapshot.storageKey)

        let loaded = WidgetWeatherStore.load(defaults: isolated.defaults)

        XCTAssertEqual(loaded?.cityName, "Campinas")
        XCTAssertEqual(loaded?.schemaVersion, WidgetWeatherSnapshot.currentSchemaVersion)
        XCTAssertNil(loaded?.utcOffsetSeconds)
    }

    func test_widgetStore_corruptedDataIsRemoved() {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        isolated.defaults.set(Data("not-json".utf8), forKey: WidgetWeatherSnapshot.storageKey)

        XCTAssertNil(WidgetWeatherStore.load(defaults: isolated.defaults))
        XCTAssertNil(isolated.defaults.data(forKey: WidgetWeatherSnapshot.storageKey))
    }

    func test_widgetStore_semanticallyInvalidSnapshotsAreRemoved() throws {
        var invalidSnapshots: [WidgetWeatherSnapshot] = []

        var hot = makeSnapshot()
        hot = WidgetWeatherSnapshot(
            cityName: hot.cityName,
            temperature: 999,
            conditionKey: hot.conditionKey,
            conditionSymbol: hot.conditionSymbol,
            forecasts: hot.forecasts
        )
        invalidSnapshots.append(hot)

        var partialCoordinates = makeSnapshot()
        partialCoordinates.latitude = -22.90556
        invalidSnapshots.append(partialCoordinates)

        var outOfRangeCoordinates = makeSnapshot()
        outOfRangeCoordinates.latitude = -91
        outOfRangeCoordinates.longitude = -47.06083
        invalidSnapshots.append(outOfRangeCoordinates)

        var futureSchema = makeSnapshot()
        futureSchema.schemaVersion = WidgetWeatherSnapshot.currentSchemaVersion + 1
        invalidSnapshots.append(futureSchema)

        var invalidOffset = makeSnapshot()
        invalidOffset.utcOffsetSeconds = 15 * 3_600
        invalidSnapshots.append(invalidOffset)

        var invertedForecast = makeSnapshot()
        invertedForecast = WidgetWeatherSnapshot(
            cityName: invertedForecast.cityName,
            temperature: invertedForecast.temperature,
            conditionKey: invertedForecast.conditionKey,
            conditionSymbol: invertedForecast.conditionSymbol,
            forecasts: [
                WidgetForecastDay(date: "2026-01-15", weekday: "Thursday", conditionKey: "weather.condition.clear", conditionSymbol: "sun.max.fill", max: 18, min: 28)
            ]
        )
        invalidSnapshots.append(invertedForecast)

        var invalidRainProbability = makeSnapshot()
        invalidRainProbability = WidgetWeatherSnapshot(
            cityName: invalidRainProbability.cityName,
            temperature: invalidRainProbability.temperature,
            conditionKey: invalidRainProbability.conditionKey,
            conditionSymbol: invalidRainProbability.conditionSymbol,
            forecasts: [
                WidgetForecastDay(date: "2026-01-15", weekday: "Thursday", conditionKey: "weather.condition.rain", conditionSymbol: "cloud.rain.fill", max: 28, min: 18, precipitationProbability: 140)
            ]
        )
        invalidSnapshots.append(invalidRainProbability)

        var tooManyForecasts = makeSnapshot()
        tooManyForecasts = WidgetWeatherSnapshot(
            cityName: tooManyForecasts.cityName,
            temperature: tooManyForecasts.temperature,
            conditionKey: tooManyForecasts.conditionKey,
            conditionSymbol: tooManyForecasts.conditionSymbol,
            forecasts: (0...31).map { index in
                WidgetForecastDay(weekday: "Day \(index)", conditionKey: "weather.condition.clear", conditionSymbol: "sun.max.fill", max: 28, min: 18)
            }
        )
        invalidSnapshots.append(tooManyForecasts)

        for snapshot in invalidSnapshots {
            let isolated = TestDefaults.make()
            defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
            XCTAssertFalse(snapshot.isSemanticallyValid())
            isolated.defaults.set(try JSONEncoder().encode(snapshot), forKey: WidgetWeatherSnapshot.storageKey)
            XCTAssertNil(WidgetWeatherStore.load(defaults: isolated.defaults))
            XCTAssertNil(isolated.defaults.data(forKey: WidgetWeatherSnapshot.storageKey))
        }
    }

    func test_widgetStore_invalidRainSummaryIsStrippedWithoutDiscardingSnapshot() throws {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        var snapshot = makeSnapshot()
        snapshot.rainSummary = makeRainPeriod(probability: 2)
        isolated.defaults.set(try JSONEncoder().encode(snapshot), forKey: WidgetWeatherSnapshot.storageKey)

        let loaded = WidgetWeatherStore.load(defaults: isolated.defaults)

        XCTAssertEqual(loaded?.cityName, "Campinas")
        XCTAssertNil(loaded?.rainSummary)
    }

    func test_widgetStore_saveInvalidSnapshotKeepsPreviousSnapshot() {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        let valid = makeSnapshot()
        WidgetWeatherStore.save(valid, reloadTimelines: false, defaults: isolated.defaults)

        let invalid = WidgetWeatherSnapshot(
            cityName: "",
            temperature: 24.5,
            conditionKey: "weather.condition.cloudy",
            conditionSymbol: "cloud.fill",
            forecasts: []
        )
        WidgetWeatherStore.save(invalid, reloadTimelines: false, defaults: isolated.defaults)

        XCTAssertEqual(WidgetWeatherStore.load(defaults: isolated.defaults), valid)
    }

    func test_mediumWidget_staleForecastsSkipPastDaysAndToday() {
        let now = Date(timeIntervalSince1970: 1_768_478_400)
        let snapshot = makeDatedSnapshot(dates: [
            "2026-01-13", "2026-01-14", "2026-01-15", "2026-01-16",
            "2026-01-17", "2026-01-18", "2026-01-19", "2026-01-20"
        ], utcOffsetSeconds: 0)

        XCTAssertEqual(
            snapshot.forecastsForMediumWidget(now: now).map(\.date),
            ["2026-01-16", "2026-01-17", "2026-01-18", "2026-01-19"]
        )
    }

    func test_mediumWidget_futureFirstDayIsNotDropped() {
        let now = Date(timeIntervalSince1970: 1_768_478_400)
        let snapshot = makeDatedSnapshot(dates: [
            "2026-01-16", "2026-01-17", "2026-01-18", "2026-01-19", "2026-01-20"
        ], utcOffsetSeconds: 0)

        XCTAssertEqual(
            snapshot.forecastsForMediumWidget(now: now).map(\.date),
            ["2026-01-16", "2026-01-17", "2026-01-18", "2026-01-19"]
        )
    }

    func test_mediumWidget_allForecastsInPastShowsNoDays() {
        let now = Date(timeIntervalSince1970: 1_768_478_400)
        let snapshot = makeDatedSnapshot(dates: [
            "2026-01-11", "2026-01-12", "2026-01-13", "2026-01-14"
        ], utcOffsetSeconds: 0)

        XCTAssertTrue(snapshot.forecastsForMediumWidget(now: now).isEmpty)
    }

    func test_todayLabel_usesSnapshotUTCOffset() {
        let now = Date(timeIntervalSince1970: 1_768_442_400)
        let behindUTC = makeDatedSnapshot(dates: ["2026-01-14", "2026-01-15"], utcOffsetSeconds: -10_800)
        let aheadUTC = makeDatedSnapshot(dates: ["2026-01-14", "2026-01-15"], utcOffsetSeconds: 50_400)
        let locale = Locale(identifier: "pt-BR")
        let today = WeatherLocalization.string("weather.day.today", locale: locale)

        XCTAssertEqual(behindUTC.weekdayLabel(for: behindUTC.forecasts[0], isToday: false, locale: locale, now: now), today)
        XCTAssertNotEqual(behindUTC.weekdayLabel(for: behindUTC.forecasts[1], isToday: true, locale: locale, now: now), today)
        XCTAssertEqual(aheadUTC.weekdayLabel(for: aheadUTC.forecasts[1], isToday: false, locale: locale, now: now), today)
    }

    func test_rainSummaryExpiry_usesSnapshotUTCOffset() {
        var snapshot = makeSnapshot()
        snapshot.utcOffsetSeconds = -10_800
        snapshot.rainSummary = makeRainPeriod(probability: 0.78)

        XCTAssertFalse(snapshot.isRainSummaryExpired(now: Date(timeIntervalSince1970: 1_768_456_740)))
        XCTAssertNotNil(snapshot.usableRainSummary(now: Date(timeIntervalSince1970: 1_768_456_740)))
        XCTAssertTrue(snapshot.isRainSummaryExpired(now: Date(timeIntervalSince1970: 1_768_456_801)))
        XCTAssertNil(snapshot.usableRainSummary(now: Date(timeIntervalSince1970: 1_768_456_801)))

        snapshot.rainSummary = nil
        XCTAssertFalse(snapshot.isRainSummaryExpired(now: Date(timeIntervalSince1970: 1_768_456_801)))
        XCTAssertNil(snapshot.usableRainSummary(now: Date(timeIntervalSince1970: 1_768_456_801)))
    }

    func test_widgetStore_expiredRainSummaryIsStrippedOnLoad() throws {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        var snapshot = makeSnapshot()
        snapshot.utcOffsetSeconds = -10_800
        snapshot.updatedAt = Date(timeIntervalSince1970: 1_768_456_801)
        snapshot.rainSummary = makeRainPeriod(probability: 0.78)
        isolated.defaults.set(try JSONEncoder().encode(snapshot), forKey: WidgetWeatherSnapshot.storageKey)

        let loaded = WidgetWeatherStore.load(
            defaults: isolated.defaults,
            now: Date(timeIntervalSince1970: 1_768_456_801)
        )

        XCTAssertEqual(loaded?.cityName, "Campinas")
        XCTAssertNil(loaded?.rainSummary)
    }

    func test_snapshot_initFromCityWeather_populatesUTCOffsetFromRainConfidence() {
        var weather = Fixtures.cityWeather()
        let period = RainConfidencePeriod(
            start: "2099-01-01T13:00",
            probability: 0.78,
            probabilityOver1mm: 0.5,
            probabilityOver5mm: 0.1,
            medianMillimeters: 2,
            lowerMillimeters: 0.5,
            upperMillimeters: 6,
            confidence: .high,
            utcOffsetSeconds: -10_800
        )
        weather.rainConfidence = RainConfidenceForecast(periods: [period], fetchedAt: Date(), utcOffsetSeconds: -10_800)

        let snapshot = WidgetWeatherSnapshot(from: weather)

        XCTAssertEqual(snapshot.utcOffsetSeconds, -10_800)
        XCTAssertEqual(snapshot.rainSummary?.start, "2099-01-01T13:00")
    }

    func test_inheritRainSummary_neverResurrectsExpiredOrBelowFivePercent() {
        let now = Date(timeIntervalSince1970: 1_768_456_740)
        var previous = makeSnapshot()
        previous.utcOffsetSeconds = -10_800
        previous.rainSummary = makeRainPeriod(probability: 0.78)

        var fresh = makeSnapshot()
        fresh.inheritRainSummary(from: previous, now: now)
        XCTAssertEqual(fresh.rainSummary?.probability, 0.78)
        XCTAssertEqual(fresh.utcOffsetSeconds, -10_800)

        var expiredTarget = makeSnapshot()
        expiredTarget.inheritRainSummary(from: previous, now: Date(timeIntervalSince1970: 1_768_456_801))
        XCTAssertNil(expiredTarget.rainSummary)

        previous.rainSummary = RainConfidencePeriod(
            start: "2026-01-15T00:00",
            probability: 0.04,
            probabilityOver1mm: 0.02,
            probabilityOver5mm: 0,
            medianMillimeters: 0.1,
            lowerMillimeters: 0,
            upperMillimeters: 1,
            confidence: .high
        )
        XCTAssertNil(previous.usableRainSummary(now: now))
        var lowTarget = makeSnapshot()
        lowTarget.inheritRainSummary(from: previous, now: now)
        XCTAssertNil(lowTarget.rainSummary)
    }

    func test_shouldSaveFetchedSnapshot_rejectsCityCoordinateAndNewerStoredChanges() {
        var start = makeSnapshot()
        start.latitude = -22.9
        start.longitude = -47.06
        start.updatedAt = Date(timeIntervalSince1970: 1_000)

        XCTAssertTrue(WidgetWeatherSnapshot.shouldSaveFetchedSnapshot(startingFrom: start, currentStored: start))
        XCTAssertFalse(WidgetWeatherSnapshot.shouldSaveFetchedSnapshot(startingFrom: start, currentStored: nil))

        let otherCity = WidgetWeatherSnapshot(
            cityName: "São Paulo",
            temperature: start.temperature,
            conditionKey: start.conditionKey,
            conditionSymbol: start.conditionSymbol,
            forecasts: start.forecasts,
            latitude: start.latitude,
            longitude: start.longitude,
            updatedAt: start.updatedAt
        )
        XCTAssertFalse(WidgetWeatherSnapshot.shouldSaveFetchedSnapshot(startingFrom: start, currentStored: otherCity))

        var moved = start
        moved.latitude = -23.5
        XCTAssertFalse(WidgetWeatherSnapshot.shouldSaveFetchedSnapshot(startingFrom: start, currentStored: moved))

        var newer = start
        newer.updatedAt = Date(timeIntervalSince1970: 1_001)
        XCTAssertFalse(WidgetWeatherSnapshot.shouldSaveFetchedSnapshot(startingFrom: start, currentStored: newer))
    }

    private func makeDatedSnapshot(dates: [String], utcOffsetSeconds: Int?) -> WidgetWeatherSnapshot {
        WidgetWeatherSnapshot(
            cityName: "Campinas",
            temperature: 24.5,
            conditionKey: "weather.condition.cloudy",
            conditionSymbol: "cloud.fill",
            forecasts: dates.map { date in
                WidgetForecastDay(
                    date: date,
                    weekday: "Thursday",
                    conditionKey: "weather.condition.clear",
                    conditionSymbol: "sun.max.fill",
                    max: 28,
                    min: 18,
                    precipitationProbability: 20
                )
            },
            utcOffsetSeconds: utcOffsetSeconds
        )
    }

    private func makeRainPeriod(probability: Double) -> RainConfidencePeriod {
        RainConfidencePeriod(
            start: "2026-01-15T00:00",
            probability: probability,
            probabilityOver1mm: 0.6,
            probabilityOver5mm: 0.2,
            medianMillimeters: 2,
            lowerMillimeters: 0.5,
            upperMillimeters: 6,
            confidence: .high
        )
    }

    private func makeSnapshot() -> WidgetWeatherSnapshot {
        WidgetWeatherSnapshot(
            cityName: "Campinas",
            temperature: 24.5,
            conditionKey: "weather.condition.cloudy",
            conditionSymbol: "cloud.fill",
            forecasts: [
                WidgetForecastDay(weekday: "Segunda-Feira", conditionKey: "weather.condition.rain", conditionSymbol: "cloud.rain.fill", max: 28, min: 18, precipitationProbability: 78),
                WidgetForecastDay(weekday: "Terça-Feira", conditionKey: "weather.condition.cloudy", conditionSymbol: "cloud.fill", max: 27, min: 19, precipitationProbability: 64),
                WidgetForecastDay(weekday: "Quarta-Feira", conditionKey: "weather.condition.clear", conditionSymbol: "sun.max.fill", max: 30, min: 18, precipitationProbability: 20),
                WidgetForecastDay(weekday: "Quinta-Feira", conditionKey: "weather.condition.drizzle", conditionSymbol: "cloud.drizzle.fill", max: 25, min: 17, precipitationProbability: 90),
                WidgetForecastDay(weekday: "Sexta-Feira", conditionKey: "weather.condition.clear", conditionSymbol: "sun.max.fill", max: 29, min: 18, precipitationProbability: 42),
                WidgetForecastDay(weekday: "Sábado", conditionKey: "weather.condition.clear", conditionSymbol: "sun.max.fill", max: 31, min: 20, precipitationProbability: 10),
            ]
        )
    }
}
