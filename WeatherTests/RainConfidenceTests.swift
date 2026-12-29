import XCTest
@testable import Weather

final class RainConfidenceTests: XCTestCase {
    override func setUp() {
        super.setUp()
        MockURLProtocol.reset()
    }

    override func tearDown() {
        MockURLProtocol.reset()
        super.tearDown()
    }

    func test_analyzer_parsesRealCampinasFixture() throws {
        let formatter = ISO8601DateFormatter()
        let now = try XCTUnwrap(formatter.date(from: "2026-12-18T10:00:00-03:00"))
        let forecast = try RainConfidenceAnalyzer.makeForecast(from: Data(Self.realCampinasJSON.utf8), now: now)
        let period = try XCTUnwrap(forecast.periods.first)

        XCTAssertEqual(forecast.periods.count, 1)
        XCTAssertEqual(period.start, "2026-12-18T12:00")
        XCTAssertEqual(period.utcOffsetSeconds, -10_800)
        XCTAssertEqual(forecast.utcOffsetSeconds, -10_800)
        XCTAssertGreaterThan(period.probability, 0.9)
        XCTAssertGreaterThan(period.medianMillimeters, 0.5)
        XCTAssertLessThanOrEqual(period.lowerMillimeters, period.medianMillimeters)
        XCTAssertLessThanOrEqual(period.medianMillimeters, period.upperMillimeters)
    }

    func test_percentile_interpolates() {
        XCTAssertEqual(RainConfidenceAnalyzer.percentile(0.1, of: [0, 10, 20, 30]), 3, accuracy: 0.001)
        XCTAssertEqual(RainConfidenceAnalyzer.percentile(0.5, of: [0, 10, 20, 30]), 15, accuracy: 0.001)
        XCTAssertEqual(RainConfidenceAnalyzer.percentile(0.9, of: [0, 10, 20, 30]), 27, accuracy: 0.001)
    }

    func test_confidence_usesAgreementAndSpread() {
        XCTAssertEqual(RainConfidenceAnalyzer.confidence(probability: 0.9, lower: 1, upper: 4), .high)
        XCTAssertEqual(RainConfidenceAnalyzer.confidence(probability: 0.1, lower: 0, upper: 0.5), .high)
        XCTAssertEqual(RainConfidenceAnalyzer.confidence(probability: 0.7, lower: 0, upper: 5), .medium)
        XCTAssertEqual(RainConfidenceAnalyzer.confidence(probability: 0.5, lower: 0, upper: 8), .low)
    }

    func test_fetchRainConfidence_requestsECMWFEnsemble() async throws {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let json = Self.realCampinasJSON.replacingOccurrences(of: "2026-12-18", with: formatter.string(from: tomorrow))
        MockURLProtocol.handler = { request in
            (MockURLProtocol.response(for: request), Data(json.utf8))
        }
        var service = WeatherService(session: .mocked())
        service.usesRainConfidenceCache = false
        let location = Location(name: "Campinas", latitude: -22.9056, longitude: -47.0608, country: "Brasil")

        _ = try await service.fetchRainConfidence(at: location)

        let url = try XCTUnwrap(MockURLProtocol.requests.first?.url)
        XCTAssertEqual(url.host, "ensemble-api.open-meteo.com")
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        XCTAssertEqual(query?.first(where: { $0.name == "models" })?.value, "ecmwf_ifs025")
        XCTAssertEqual(query?.first(where: { $0.name == "hourly" })?.value, "precipitation")
    }

    func test_ensembleFailure_doesNotBreakMainForecast() async throws {
        MockURLProtocol.handler = { request in
            if request.url?.host == "ensemble-api.open-meteo.com" {
                return (MockURLProtocol.response(for: request, status: 500), Data())
            }
            return (MockURLProtocol.response(for: request), Data(Fixtures.forecastJSON.utf8))
        }
        var service = WeatherService(session: .mocked())
        service.usesRainConfidenceCache = false
        let location = Location(name: "Campinas", latitude: -22.9056, longitude: -47.0608, country: "Brasil")

        let weather = try await service.fetchWeather(at: location)
        XCTAssertEqual(weather.cityName, "Campinas")
        do {
            _ = try await service.fetchRainConfidence(at: location)
            XCTFail("Esperava falha do ensemble")
        } catch {
            guard case WeatherError.badResponse = error else {
                return XCTFail("Erro inesperado: \(error)")
            }
        }
    }

    func test_cacheFreshness_sixHours() {
        let fetchedAt = Date(timeIntervalSince1970: 1_000_000)
        let forecast = RainConfidenceForecast(periods: [], fetchedAt: fetchedAt)
        XCTAssertTrue(forecast.isFresh(now: fetchedAt.addingTimeInterval(6 * 3_600)))
        XCTAssertFalse(forecast.isFresh(now: fetchedAt.addingTimeInterval(6 * 3_600 + 1)))
    }

    func test_headlineText_usesChanceAndClockFormat() {
        func period(_ probability: Double) -> RainConfidencePeriod {
            RainConfidencePeriod(
                start: "2026-12-19T13:00",
                probability: probability,
                probabilityOver1mm: probability,
                probabilityOver5mm: 0,
                medianMillimeters: 4,
                lowerMillimeters: 2,
                upperMillimeters: 6,
                confidence: .high
            )
        }
        XCTAssertEqual(period(0.78).clockLabel, "13:00")
        XCTAssertEqual(period(0.78).headlineText(language: .portuguese), "Chances de chuva: 78% às 13:00 horas")
        XCTAssertEqual(period(0.45).headlineText(language: .portuguese), "Chances de chuva: 45% às 13:00 horas")
        XCTAssertEqual(period(0.12).headlineText(language: .portuguese), "Chances de chuva: 12% às 13:00 horas")
        XCTAssertEqual(period(0.78).headlineText(language: .english), "Rain chances: 78% at 13:00")
        XCTAssertEqual(period(0.78).headlineText(language: .spanish), "Probabilidad de lluvia: 78% a las 13:00 horas")
        XCTAssertEqual(period(0.78).widgetSummaryText(language: .portuguese, system: .metric), "Chuva 78%\n13:00 · 2–6 mm")
    }

    func test_summaryPeriod_skipsExpiredPeriods() {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        let now = formatter.date(from: "2026-12-19T17:00")!
        func makePeriod(_ start: String, _ probability: Double) -> RainConfidencePeriod {
            RainConfidencePeriod(
                start: start,
                probability: probability,
                probabilityOver1mm: probability,
                probabilityOver5mm: 0,
                medianMillimeters: 2,
                lowerMillimeters: 0,
                upperMillimeters: 5,
                confidence: .medium
            )
        }
        let forecast = RainConfidenceForecast(periods: [
            makePeriod("2026-12-19T12:00", 0.95),
            makePeriod("2026-12-19T18:00", 0.6)
        ], fetchedAt: now)

        XCTAssertEqual(forecast.summaryPeriod(now: now)?.start, "2026-12-19T18:00")
        let expired = RainConfidenceForecast(periods: [makePeriod("2026-12-19T12:00", 0.95)], fetchedAt: now)
        XCTAssertNil(expired.summaryPeriod(now: now))
    }

    func test_isFresh_rejectsForecastFetchedFarInTheFuture() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let skewed = RainConfidenceForecast(periods: [], fetchedAt: now.addingTimeInterval(60))
        let future = RainConfidenceForecast(periods: [], fetchedAt: now.addingTimeInterval(3_600))
        XCTAssertTrue(skewed.isFresh(now: now))
        XCTAssertFalse(future.isFresh(now: now))
    }

    func test_rainConfidenceCache_roundTripsThroughIsolatedDefaults() {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        let now = Date(timeIntervalSince1970: 1_000_000)
        let period = RainConfidencePeriod(
            start: "2026-12-19T13:00",
            probability: 0.78,
            probabilityOver1mm: 0.5,
            probabilityOver5mm: 0.1,
            medianMillimeters: 4,
            lowerMillimeters: 2,
            upperMillimeters: 6,
            confidence: .high,
            utcOffsetSeconds: -10_800
        )
        let forecast = RainConfidenceForecast(periods: [period], fetchedAt: now, utcOffsetSeconds: -10_800)
        RainConfidenceCache.save(forecast, latitude: -22.9056, longitude: -47.0608, defaults: isolated.defaults)

        XCTAssertEqual(
            RainConfidenceCache.load(latitude: -22.9056, longitude: -47.0608, now: now, defaults: isolated.defaults),
            forecast
        )
        XCTAssertNil(RainConfidenceCache.load(latitude: 0, longitude: 0, now: now, defaults: isolated.defaults))
        let sevenHoursLater = now.addingTimeInterval(7 * 3_600)
        XCTAssertNil(RainConfidenceCache.load(latitude: -22.9056, longitude: -47.0608, now: sevenHoursLater, defaults: isolated.defaults))
        XCTAssertNotNil(RainConfidenceCache.loadStale(latitude: -22.9056, longitude: -47.0608, now: sevenHoursLater, defaults: isolated.defaults))
        XCTAssertNil(RainConfidenceCache.loadStale(latitude: -22.9056, longitude: -47.0608, now: now.addingTimeInterval(25 * 3_600), defaults: isolated.defaults))
    }

    func test_periodExpiry_usesCityOffsetNotDeviceTimezone() throws {
        let formatter = ISO8601DateFormatter()
        func makePeriod(offset: Int?) -> RainConfidencePeriod {
            RainConfidencePeriod(
                start: "2026-12-19T13:00",
                probability: 0.9,
                probabilityOver1mm: 0.9,
                probabilityOver5mm: 0,
                medianMillimeters: 4,
                lowerMillimeters: 2,
                upperMillimeters: 6,
                confidence: .high,
                utcOffsetSeconds: offset
            )
        }
        let campinas = makePeriod(offset: -10_800)
        XCTAssertFalse(campinas.isExpired(now: try XCTUnwrap(formatter.date(from: "2026-12-19T17:30:00Z"))))
        XCTAssertTrue(campinas.isExpired(now: try XCTUnwrap(formatter.date(from: "2026-12-19T19:00:00Z"))))
        let tokyo = makePeriod(offset: 32_400)
        XCTAssertTrue(tokyo.isExpired(now: try XCTUnwrap(formatter.date(from: "2026-12-19T07:00:00Z"))))
    }

    func test_periodDecoding_legacyPayloadWithoutOffsetStillDecodes() throws {
        let legacy = """
        {"start":"2026-12-19T13:00","probability":0.78,"probabilityOver1mm":0.5,"probabilityOver5mm":0.1,"medianMillimeters":4,"lowerMillimeters":2,"upperMillimeters":6,"confidence":"high"}
        """
        let period = try JSONDecoder().decode(RainConfidencePeriod.self, from: Data(legacy.utf8))
        XCTAssertNil(period.utcOffsetSeconds)
        let forecastLegacy = """
        {"periods":[\(legacy)],"fetchedAt":1000000}
        """
        let forecast = try JSONDecoder().decode(RainConfidenceForecast.self, from: Data(forecastLegacy.utf8))
        XCTAssertNil(forecast.utcOffsetSeconds)
        XCTAssertEqual(forecast.periods.count, 1)
    }

    func test_summaryAndCurrentPeriod_futureHeadlineCurrentBlockForSky() throws {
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
            makePeriod("2026-12-19T12:00", 0.95),
            makePeriod("2026-12-19T15:00", 0.6),
            makePeriod("2026-12-19T18:00", 0.7)
        ], fetchedAt: now, utcOffsetSeconds: 0)
        XCTAssertEqual(forecast.summaryPeriod(now: now)?.start, "2026-12-19T18:00")
        XCTAssertEqual(forecast.currentPeriod(now: now)?.start, "2026-12-19T12:00")
        XCTAssertEqual(forecast.currentPeriodProbability(now: now), 0.95)

        let nextOnly = RainConfidenceForecast(periods: [
            makePeriod("2026-12-19T15:00", 0.6),
            makePeriod("2026-12-19T18:00", 0.7)
        ], fetchedAt: now, utcOffsetSeconds: 0)
        XCTAssertEqual(nextOnly.currentPeriodProbability(now: now), 0.6)

        let expired = RainConfidenceForecast(periods: [
            makePeriod("2026-12-19T09:00", 0.95)
        ], fetchedAt: now, utcOffsetSeconds: 0)
        XCTAssertNil(expired.currentPeriodProbability(now: now))
        XCTAssertNil(expired.summaryPeriod(now: now))
        XCTAssertFalse(expired.hasLivePeriod(now: now))

        let onlyCurrent = RainConfidenceForecast(periods: [
            makePeriod("2026-12-19T12:00", 0.95)
        ], fetchedAt: now, utcOffsetSeconds: 0)
        XCTAssertEqual(onlyCurrent.summaryPeriod(now: now)?.start, "2026-12-19T12:00")
    }

    func test_summaryPeriod_hiddenBelowFivePercentButCurrentProbabilityExposed() throws {
        let formatter = ISO8601DateFormatter()
        let now = try XCTUnwrap(formatter.date(from: "2026-12-19T14:00:00Z"))
        let period = RainConfidencePeriod(
            start: "2026-12-19T15:00",
            probability: 0.04,
            probabilityOver1mm: 0,
            probabilityOver5mm: 0,
            medianMillimeters: 0,
            lowerMillimeters: 0,
            upperMillimeters: 0,
            confidence: .high,
            utcOffsetSeconds: 0
        )
        let forecast = RainConfidenceForecast(periods: [period], fetchedAt: now, utcOffsetSeconds: 0)
        XCTAssertNil(forecast.summaryPeriod(now: now))
        XCTAssertEqual(forecast.currentPeriodProbability(now: now), 0.04)
    }

    func test_percentile_nonFiniteInputsDoNotCrash() {
        XCTAssertEqual(RainConfidenceAnalyzer.percentile(.nan, of: [0, 10]), 5, accuracy: 0.001)
        XCTAssertEqual(RainConfidenceAnalyzer.percentile(0.5, of: [.nan, 10]), 10, accuracy: 0.001)
        XCTAssertEqual(RainConfidenceAnalyzer.percentile(0.5, of: [.nan]), 0, accuracy: 0.001)
        XCTAssertEqual(RainConfidenceAnalyzer.confidence(probability: .nan, lower: 0, upper: 1), .low)
    }

    func test_memberSeries_collectsMembersAfterGap() {
        let values: [String: [Double?]] = [
            "precipitation": [0, 0, 0],
            "precipitation_member02": [1, 1, 1],
            "precipitation_member03": [2, 2, 2],
            "temperature_2m_member01": [20, 20, 20]
        ]
        XCTAssertEqual(RainConfidenceAnalyzer.memberSeries(named: "precipitation", in: values).count, 3)
    }

    func test_analyzer_gapMembersAndInfiniteTotals() throws {
        let formatter = ISO8601DateFormatter()
        let now = try XCTUnwrap(formatter.date(from: "2026-12-19T10:00:00Z"))
        var hourly = "\"time\":[\"2026-12-19T13:00\",\"2026-12-19T14:00\",\"2026-12-19T15:00\"]"
        hourly += ",\"precipitation\":[1,1,1]"
        for member in 2...12 {
            let value = member == 2 ? "1e308" : "1"
            hourly += ",\"precipitation_member\(String(format: "%02lld", member))\":[\(value),\(value),\(value)]"
        }
        let json = "{\"utc_offset_seconds\":0,\"hourly\":{\(hourly)}}"
        let forecast = try RainConfidenceAnalyzer.makeForecast(from: Data(json.utf8), now: now)
        XCTAssertEqual(forecast.periods.first?.start, "2026-12-19T12:00")
        XCTAssertEqual(forecast.periods.first?.probability, 1)
        XCTAssertEqual(forecast.periods.first?.medianMillimeters, 3)
    }

    func test_analyzer_tinyNegativePrecipitationClampsToZeroInsteadOfDroppingMember() throws {
        let formatter = ISO8601DateFormatter()
        let now = try XCTUnwrap(formatter.date(from: "2026-12-26T18:00:00-03:00"))
        var hourly = "\"time\":[\"2026-12-26T19:00\",\"2026-12-26T20:00\",\"2026-12-26T21:00\"]"
        hourly += ",\"precipitation\":[-0.03,-0.03,-0.03]"
        for member in 1...10 {
            hourly += ",\"precipitation_member\(String(format: "%02lld", member))\":[0,0,0]"
        }
        let json = "{\"utc_offset_seconds\":-10800,\"hourly\":{\(hourly)}}"
        let forecast = try RainConfidenceAnalyzer.makeForecast(from: Data(json.utf8), now: now)
        XCTAssertEqual(forecast.periods.first?.probability, 0)
        XCTAssertEqual(forecast.periods.first?.medianMillimeters, 0)
    }

    func test_cache_requiresLivePeriodAndNormalizesNegativeZeroKey() {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        XCTAssertEqual(
            RainConfidenceCache.key(latitude: -0.001, longitude: 0.001),
            RainConfidenceCache.key(latitude: 0.001, longitude: -0.001)
        )
        let now = Date(timeIntervalSince1970: 1_000_000)
        let expiredPeriod = RainConfidencePeriod(
            start: "1970-01-01T00:00",
            probability: 0.9,
            probabilityOver1mm: 0.9,
            probabilityOver5mm: 0,
            medianMillimeters: 4,
            lowerMillimeters: 2,
            upperMillimeters: 6,
            confidence: .high,
            utcOffsetSeconds: 0
        )
        let expired = RainConfidenceForecast(periods: [expiredPeriod], fetchedAt: now, utcOffsetSeconds: 0)
        RainConfidenceCache.save(expired, latitude: -22.9, longitude: -47.06, defaults: isolated.defaults)
        XCTAssertNil(RainConfidenceCache.load(latitude: -22.9, longitude: -47.06, now: now, defaults: isolated.defaults))
        XCTAssertNil(RainConfidenceCache.loadStale(latitude: -22.9, longitude: -47.06, now: now, defaults: isolated.defaults))
    }

    func test_fetchRainConfidence_cancellationDoesNotFallBackToStaleCache() async throws {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        let period = RainConfidencePeriod(
            start: "2099-01-01T13:00",
            probability: 0.9,
            probabilityOver1mm: 0.9,
            probabilityOver5mm: 0,
            medianMillimeters: 4,
            lowerMillimeters: 2,
            upperMillimeters: 6,
            confidence: .high,
            utcOffsetSeconds: 0
        )
        let stale = RainConfidenceForecast(
            periods: [period],
            fetchedAt: Date().addingTimeInterval(-7 * 3_600),
            utcOffsetSeconds: 0
        )
        RainConfidenceCache.save(stale, latitude: -22.9056, longitude: -47.0608, defaults: isolated.defaults)
        var service = WeatherService(session: .mocked())
        service.rainConfidenceCacheDefaults = isolated.defaults
        let location = Location(name: "Campinas", latitude: -22.9056, longitude: -47.0608, country: "Brasil")

        MockURLProtocol.handler = { _ in throw URLError(.cancelled) }
        do {
            _ = try await service.fetchRainConfidence(at: location)
            XCTFail("Esperava CancellationError")
        } catch is CancellationError {
        } catch {
            XCTFail("Erro inesperado: \(error)")
        }

        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        let fallback = try await service.fetchRainConfidence(at: location)
        XCTAssertEqual(fallback.periods, stale.periods)
    }

    func test_rainConfidenceCache_savePrunesOldCorruptAndExcessEntries() throws {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        let now = Date(timeIntervalSince1970: 2_000_000)
        func forecast(fetchedAt: Date) -> RainConfidenceForecast {
            RainConfidenceForecast(periods: [], fetchedAt: fetchedAt, utcOffsetSeconds: 0)
        }
        let encoder = JSONEncoder()
        isolated.defaults.set(
            try encoder.encode(forecast(fetchedAt: now.addingTimeInterval(-25 * 3_600))),
            forKey: RainConfidenceCache.key(latitude: 1, longitude: 1)
        )
        isolated.defaults.set(Data("broken".utf8), forKey: RainConfidenceCache.key(latitude: 2, longitude: 2))
        for index in 0..<25 {
            isolated.defaults.set(
                try encoder.encode(forecast(fetchedAt: now.addingTimeInterval(-Double(index) * 60))),
                forKey: RainConfidenceCache.key(latitude: Double(index) + 10, longitude: 0)
            )
        }
        isolated.defaults.set("keep", forKey: "unrelated-key")

        RainConfidenceCache.save(forecast(fetchedAt: now), latitude: -22.9, longitude: -47.06, defaults: isolated.defaults)

        let keys = isolated.defaults.dictionaryRepresentation().keys.filter {
            $0.hasPrefix(RainConfidenceCache.keyPrefix)
        }
        XCTAssertEqual(keys.count, RainConfidenceCache.maximumEntries)
        XCTAssertNil(isolated.defaults.data(forKey: RainConfidenceCache.key(latitude: 1, longitude: 1)))
        XCTAssertNil(isolated.defaults.data(forKey: RainConfidenceCache.key(latitude: 2, longitude: 2)))
        XCTAssertNotNil(isolated.defaults.data(forKey: RainConfidenceCache.key(latitude: -22.9, longitude: -47.06)))
        XCTAssertEqual(isolated.defaults.string(forKey: "unrelated-key"), "keep")
    }

    private static let realCampinasJSON = #"""
    {"utc_offset_seconds":-10800,"hourly":{"time":["2026-12-18T13:00","2026-12-18T14:00","2026-12-18T15:00"],"precipitation":[0.87,0.87,0.87],"precipitation_member01":[1.03,1.03,1.03],"precipitation_member02":[0.4,0.4,0.4],"precipitation_member03":[1.1,1.1,1.1],"precipitation_member04":[2.07,2.07,2.07],"precipitation_member05":[0.87,0.87,0.87],"precipitation_member06":[0.4,0.4,0.4],"precipitation_member07":[0.93,0.93,0.93],"precipitation_member08":[0.07,0.07,0.07],"precipitation_member09":[1.07,1.07,1.07],"precipitation_member10":[0.4,0.4,0.4],"precipitation_member11":[0.23,0.23,0.23],"precipitation_member12":[0.13,0.13,0.13],"precipitation_member13":[0.2,0.2,0.2],"precipitation_member14":[0.93,0.93,0.93],"precipitation_member15":[0.5,0.5,0.5],"precipitation_member16":[1.4,1.4,1.4],"precipitation_member17":[0.6,0.6,0.6],"precipitation_member18":[1.07,1.07,1.07],"precipitation_member19":[0.07,0.07,0.07],"precipitation_member20":[1.8,1.8,1.8],"precipitation_member21":[0.5,0.5,0.5],"precipitation_member22":[0.17,0.17,0.17],"precipitation_member23":[0.9,0.9,0.9],"precipitation_member24":[0.5,0.5,0.5],"precipitation_member25":[1.23,1.23,1.23],"precipitation_member26":[0.4,0.4,0.4],"precipitation_member27":[0.57,0.57,0.57],"precipitation_member28":[0.07,0.07,0.07],"precipitation_member29":[0.13,0.13,0.13],"precipitation_member30":[0.17,0.17,0.17],"precipitation_member31":[1.13,1.13,1.13],"precipitation_member32":[0.57,0.57,0.57],"precipitation_member33":[0.07,0.07,0.07],"precipitation_member34":[0.13,0.13,0.13],"precipitation_member35":[0.73,0.73,0.73],"precipitation_member36":[0.33,0.33,0.33],"precipitation_member37":[2.03,2.03,2.03],"precipitation_member38":[0.97,0.97,0.97],"precipitation_member39":[0.17,0.17,0.17],"precipitation_member40":[1.43,1.43,1.43],"precipitation_member41":[0.17,0.17,0.17],"precipitation_member42":[0.53,0.53,0.53],"precipitation_member43":[0.73,0.73,0.73],"precipitation_member44":[0.9,0.9,0.9],"precipitation_member45":[1.43,1.43,1.43],"precipitation_member46":[2.77,2.77,2.77],"precipitation_member47":[0.0,0.0,0.0],"precipitation_member48":[0.53,0.53,0.53],"precipitation_member49":[0.23,0.23,0.23],"precipitation_member50":[0.23,0.23,0.23],"temperature_2m":[27.2,24.6,22.7],"temperature_2m_member01":[27.3,24.6,22.6],"temperature_2m_member02":[27.5,25.8,24.4],"temperature_2m_member03":[26.1,24.9,23.8],"temperature_2m_member04":[27.8,25.8,24.0],"temperature_2m_member05":[24.1,24.2,24.1],"temperature_2m_member06":[23.5,23.7,23.9],"temperature_2m_member07":[27.1,24.5,22.7],"temperature_2m_member08":[28.0,26.7,25.5],"temperature_2m_member09":[27.9,27.1,26.2],"temperature_2m_member10":[28.5,27.8,27.0],"temperature_2m_member11":[29.4,29.4,29.0],"temperature_2m_member12":[25.0,24.8,24.5],"temperature_2m_member13":[26.2,24.9,23.7],"temperature_2m_member14":[27.0,24.7,23.0],"temperature_2m_member15":[26.8,23.9,21.8],"temperature_2m_member16":[27.2,25.4,24.0],"temperature_2m_member17":[24.8,22.7,21.3],"temperature_2m_member18":[27.0,25.8,24.7],"temperature_2m_member19":[29.7,29.8,29.2],"temperature_2m_member20":[27.7,25.2,23.5],"temperature_2m_member21":[26.7,24.6,23.0],"temperature_2m_member22":[27.1,24.2,22.3],"temperature_2m_member23":[27.3,25.1,23.6],"temperature_2m_member24":[27.8,27.0,26.1],"temperature_2m_member25":[26.7,24.0,22.0],"temperature_2m_member26":[27.5,25.5,23.8],"temperature_2m_member27":[27.0,24.3,22.3],"temperature_2m_member28":[28.0,26.4,25.1],"temperature_2m_member29":[26.9,24.5,22.8],"temperature_2m_member30":[26.9,24.8,23.2],"temperature_2m_member31":[28.9,28.6,27.8],"temperature_2m_member32":[27.6,26.3,25.0],"temperature_2m_member33":[26.4,23.8,21.9],"temperature_2m_member34":[28.3,26.3,24.7],"temperature_2m_member35":[28.0,27.3,26.5],"temperature_2m_member36":[26.0,24.1,22.7],"temperature_2m_member37":[26.8,24.8,23.2],"temperature_2m_member38":[27.7,25.7,24.2],"temperature_2m_member39":[28.2,26.9,25.7],"temperature_2m_member40":[27.2,24.6,22.8],"temperature_2m_member41":[27.2,24.8,23.1],"temperature_2m_member42":[26.7,23.5,21.3],"temperature_2m_member43":[28.5,27.5,26.6],"temperature_2m_member44":[29.1,27.5,26.1],"temperature_2m_member45":[27.9,26.0,24.7],"temperature_2m_member46":[27.8,25.5,23.7],"temperature_2m_member47":[27.3,24.4,22.3],"temperature_2m_member48":[25.7,26.8,27.2],"temperature_2m_member49":[26.8,24.3,22.5],"temperature_2m_member50":[27.4,25.5,23.9]}}
    """#
}
