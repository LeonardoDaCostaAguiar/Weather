import CoreLocation
import SwiftUI
import UIKit
import XCTest
@testable import Weather

@MainActor
final class NewFeaturesTests: XCTestCase {

    private func period(start: String, probability: Double) -> RainConfidencePeriod {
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

    func test_rainAlertPlanner_respectsThresholdAndAlreadyAlerted() {
        let forecast = RainConfidenceForecast(periods: [
            period(start: "2026-12-19T15:00", probability: 0.85),
            period(start: "2026-12-19T18:00", probability: 0.5),
            period(start: "2026-12-19T21:00", probability: 0.9)
        ], fetchedAt: Date())
        let selected = RainAlertPlanner.periodsToAlert(
            in: forecast,
            threshold: 0.7,
            alreadyAlerted: ["2026-12-19T21:00"]
        )
        XCTAssertEqual(selected.map(\.start), ["2026-12-19T15:00"])
    }

    func test_makeHours_next24FromCurrentHour() throws {
        let times = (0..<48).map { String(format: "2026-12-%02dT%02d:00", 19 + $0 / 24, $0 % 24) }
        let json = """
        {"current":{"time":"2026-12-19T14:30","temperature_2m":27,"apparent_temperature":28,"relative_humidity_2m":60,"wind_speed_10m":10,"weather_code":2},
         "daily":{"time":["2026-12-19"],"weather_code":[2],"temperature_2m_max":[30],"temperature_2m_min":[20],"uv_index_max":[8.5]},
         "hourly":{"time":\(times),"temperature_2m":\(Array(repeating: 25.0, count: 48)),"weather_code":\(Array(repeating: 61, count: 48)),"precipitation_probability":\(Array(repeating: 40, count: 48))}}
        """
        let forecast = try JSONDecoder().decode(ForecastResponse.self, from: Data(json.utf8))
        let hours = WeatherService().makeHours(from: forecast)
        XCTAssertEqual(hours.count, 24)
        XCTAssertEqual(hours.first?.id, "2026-12-19T14:00")
        XCTAssertEqual(hours.first?.precipitationProbability, 40)
        XCTAssertEqual(forecast.daily.uvIndexMax?.first ?? nil, 8.5)
    }

    func test_airQualityLevels() {
        XCTAssertEqual(AirQuality(europeanAQI: 15, pm25: 5, uvIndexMax: 2).levelLocalizationKey, "weather.air.level.good")
        XCTAssertEqual(AirQuality(europeanAQI: 70, pm25: 30, uvIndexMax: 9).levelLocalizationKey, "weather.air.level.poor")
        XCTAssertEqual(AirQuality(europeanAQI: 70, pm25: 30, uvIndexMax: 9).uvLevelLocalizationKey, "weather.uv.level.veryHigh")
        XCTAssertEqual(AirQuality(europeanAQI: nil, pm25: nil).levelLocalizationKey, "weather.air.level.unknown")
        XCTAssertEqual(AirQuality(europeanAQI: 15, pm25: 5, uvIndexMax: 7).uvAdviceLocalizationKey, "weather.uv.advice.high")
        XCTAssertEqual(AirQuality(europeanAQI: 15, pm25: 5, uvIndexMax: 1).uvAdviceLocalizationKey, "weather.uv.advice.low")
    }

    func test_measurementSystem_convertsTemperatureWindAndRain() {
        XCTAssertEqual(MeasurementSystem.metric.temperatureLabel(celsius: 27), "27°C")
        XCTAssertEqual(MeasurementSystem.imperial.temperatureLabel(celsius: 27), "81°F")
        XCTAssertEqual(MeasurementSystem.imperial.temperatureLabel(celsius: 0, includeUnit: false), "32°")
        XCTAssertEqual(MeasurementSystem.metric.windLabel(kilometersPerHour: 12), "12 km/h")
        XCTAssertEqual(MeasurementSystem.imperial.windLabel(kilometersPerHour: 16.09344), "10 mph")
        XCTAssertEqual(MeasurementSystem.metric.rainLabel(millimeters: 9, locale: Locale(identifier: "en")), "9 mm")
        XCTAssertEqual(MeasurementSystem.imperial.rainLabel(millimeters: 25.4, locale: Locale(identifier: "en")), "1.00 in")
    }

    func test_settingsStore_persistsLanguageAndMeasurement() {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        XCTAssertEqual(WeatherSettingsStore.measurementSystem(from: isolated.defaults), .metric)
        WeatherSettingsStore.save(language: .spanish, to: isolated.defaults)
        WeatherSettingsStore.save(measurementSystem: .imperial, to: isolated.defaults)
        XCTAssertEqual(WeatherSettingsStore.language(from: isolated.defaults), .spanish)
        XCTAssertEqual(WeatherSettingsStore.measurementSystem(from: isolated.defaults), .imperial)
    }

    func test_settingsStore_persistsAppearanceWithSystemDefault() {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        XCTAssertEqual(WeatherSettingsStore.appearance(from: isolated.defaults), .system)
        XCTAssertNil(AppAppearance.system.colorScheme)
        WeatherSettingsStore.save(appearance: .dark, to: isolated.defaults)
        XCTAssertEqual(WeatherSettingsStore.appearance(from: isolated.defaults), .dark)
        XCTAssertEqual(AppAppearance.dark.colorScheme, .dark)
        XCTAssertEqual(AppAppearance.light.colorScheme, .light)
        isolated.defaults.set("invalid", forKey: WeatherSettingsStore.appearanceKey)
        XCTAssertEqual(WeatherSettingsStore.appearance(from: isolated.defaults), .system)
    }

    func test_appLanguage_coversPortugueseEnglishAndSpanish() {
        XCTAssertEqual(AppLanguage.allCases.map(\.rawValue), ["pt-BR", "en", "es"])
        XCTAssertEqual(AppLanguage.portuguese.displayName, "Português")
        XCTAssertEqual(AppLanguage.english.displayName, "English")
        XCTAssertEqual(AppLanguage.spanish.displayName, "Español")
    }

    func test_rainAlertPlanner_defaultThresholdIsSeventyPercent() {
        XCTAssertEqual(RainAlertPlanner.defaultThreshold, 0.7, accuracy: 0.0001)
    }

    func test_rainPeriod_expiresAfterItsBlockEnds() {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        let now = formatter.date(from: "2026-12-19T17:00")!
        XCTAssertTrue(period(start: "2026-12-19T13:00", probability: 0.78).isExpired(now: now))
        XCTAssertFalse(period(start: "2026-12-19T15:00", probability: 0.78).isExpired(now: now))
        XCTAssertTrue(period(start: "invalid", probability: 0.78).isExpired(now: now))
    }

    func test_labels_clampAbsurdValuesInsteadOfCrashing() {
        XCTAssertEqual(MeasurementSystem.metric.temperatureLabel(celsius: 1e30), "100°C")
        XCTAssertEqual(MeasurementSystem.imperial.temperatureLabel(celsius: 1e30), "212°F")
        XCTAssertEqual(MeasurementSystem.metric.windLabel(kilometersPerHour: -50), "0 km/h")
        XCTAssertEqual(period(start: "2026-12-19T13:00", probability: 4).probabilityPercent, 100)
    }

    func test_makeHours_truncatedProbabilityArrayDoesNotCrash() throws {
        let json = """
        {"current":{"time":"2026-12-19T14:30","temperature_2m":27,"apparent_temperature":28,"relative_humidity_2m":60,"wind_speed_10m":10,"weather_code":2},
         "daily":{"time":["2026-12-19"],"weather_code":[2],"temperature_2m_max":[30],"temperature_2m_min":[20]},
         "hourly":{"time":["2026-12-19T14:00","2026-12-19T15:00"],"temperature_2m":[25,26],"weather_code":[61,61],"precipitation_probability":[40]}}
        """
        let forecast = try JSONDecoder().decode(ForecastResponse.self, from: Data(json.utf8))
        let hours = WeatherService().makeHours(from: forecast)
        XCTAssertEqual(hours.count, 2)
        XCTAssertEqual(hours.first?.precipitationProbability, 40)
        XCTAssertNil(hours.last?.precipitationProbability)
    }

    func test_airQualityFailure_doesNotBreakWeather() async {
        let mock = MockWeatherService()
        var weather = Fixtures.cityWeather()
        weather.latitude = -22.9
        weather.longitude = -47.06
        mock.result = .success(weather)
        mock.airQualityResult = .failure(WeatherError.offline)
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        let viewModel = WeatherViewModel(
            service: mock,
            rainAlerts: RainAlertService(defaults: isolated.defaults),
            snapshotSaver: { _ in }
        )
        viewModel.city = "Campinas"
        await viewModel.search()
        XCTAssertNotNil(viewModel.weather)
        XCTAssertNil(viewModel.errorMessage)
    }

    func test_weatherSettings_readsPersistedValuesAndReloadsWidgetsOnChange() {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        WeatherSettingsStore.save(language: .spanish, to: isolated.defaults)
        WeatherSettingsStore.save(measurementSystem: .imperial, to: isolated.defaults)
        var reloadCount = 0
        let settings = WeatherSettings(defaults: isolated.defaults, reloadTimelines: { reloadCount += 1 })

        XCTAssertEqual(settings.language, .spanish)
        XCTAssertEqual(settings.measurementSystem, .imperial)
        XCTAssertEqual(reloadCount, 0)

        settings.language = .english
        XCTAssertEqual(WeatherSettingsStore.language(from: isolated.defaults), .english)
        XCTAssertEqual(reloadCount, 1)

        settings.language = .english
        XCTAssertEqual(reloadCount, 1)

        settings.measurementSystem = .metric
        XCTAssertEqual(WeatherSettingsStore.measurementSystem(from: isolated.defaults), .metric)
        XCTAssertEqual(reloadCount, 2)

        settings.appearance = .dark
        XCTAssertEqual(WeatherSettingsStore.appearance(from: isolated.defaults), .dark)
        XCTAssertEqual(reloadCount, 3)
    }

    func test_rainAlertService_thresholdClampsAndPersistsInIsolatedDefaults() {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        let service = RainAlertService(defaults: isolated.defaults)

        XCTAssertFalse(service.isEnabled)
        XCTAssertEqual(service.threshold, RainAlertPlanner.defaultThreshold, accuracy: 0.0001)

        service.threshold = 0.1
        XCTAssertEqual(service.threshold, 0.3, accuracy: 0.0001)
        service.threshold = 2
        XCTAssertEqual(service.threshold, 0.95, accuracy: 0.0001)
        service.threshold = .nan
        XCTAssertEqual(service.threshold, RainAlertPlanner.defaultThreshold, accuracy: 0.0001)

        service.isEnabled = true
        service.threshold = 0.8
        let reloaded = RainAlertService(defaults: isolated.defaults)
        XCTAssertTrue(reloaded.isEnabled)
        XCTAssertEqual(reloaded.threshold, 0.8, accuracy: 0.0001)
    }

    func test_rainAlertService_requestPermissionStoresGrantResult() async {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        let recorder = RainAlertRecorder()
        recorder.granted = false
        let service = makeRainAlertService(defaults: isolated.defaults, recorder: recorder)

        let denied = await service.requestPermission()
        XCTAssertFalse(denied)
        XCTAssertFalse(service.isEnabled)

        recorder.granted = true
        let granted = await service.requestPermission()
        XCTAssertTrue(granted)
        XCTAssertTrue(service.isEnabled)
    }

    func test_rainAlertService_schedulesAllPeriodsOncePerCity() async {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        let recorder = RainAlertRecorder()
        let service = makeRainAlertService(defaults: isolated.defaults, recorder: recorder)
        service.isEnabled = true
        let forecast = RainConfidenceForecast(periods: [
            period(start: "2099-01-01T16:00", probability: 0.9),
            period(start: "2099-01-01T13:00", probability: 0.85),
            period(start: "2099-01-01T19:00", probability: 0.5)
        ], fetchedAt: Date())

        await service.scheduleAlerts(for: forecast, cityName: "Campinas")
        XCTAssertEqual(recorder.scheduled.map { $0.0 }, [
            "rain-alert-Campinas-2099-01-01T13:00",
            "rain-alert-Campinas-2099-01-01T16:00"
        ])
        XCTAssertTrue(recorder.scheduled.allSatisfy { $0.3 > 60 })

        await service.scheduleAlerts(for: forecast, cityName: "Campinas")
        XCTAssertEqual(recorder.scheduled.count, 2)

        await service.scheduleAlerts(for: forecast, cityName: "São Paulo")
        XCTAssertEqual(recorder.scheduled.count, 4)
        XCTAssertEqual(recorder.scheduled.last?.0, "rain-alert-São Paulo-2099-01-01T16:00")
    }

    func test_rainAlertService_doesNotScheduleWhenDisabledUnauthorizedExpiredOrFailing() async {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        let recorder = RainAlertRecorder()
        let service = makeRainAlertService(defaults: isolated.defaults, recorder: recorder)
        let forecast = RainConfidenceForecast(periods: [
            period(start: "2099-01-01T13:00", probability: 0.85)
        ], fetchedAt: Date())

        await service.scheduleAlerts(for: forecast, cityName: "Campinas")
        XCTAssertTrue(recorder.scheduled.isEmpty)

        service.isEnabled = true
        recorder.authorized = false
        await service.scheduleAlerts(for: forecast, cityName: "Campinas")
        XCTAssertTrue(recorder.scheduled.isEmpty)

        recorder.authorized = true
        recorder.shouldFail = true
        await service.scheduleAlerts(for: forecast, cityName: "Campinas")
        XCTAssertTrue(recorder.scheduled.isEmpty)

        recorder.shouldFail = false
        await service.scheduleAlerts(for: forecast, cityName: "Campinas")
        XCTAssertEqual(recorder.scheduled.count, 1)

        let expired = RainConfidenceForecast(periods: [
            period(start: "2020-01-01T13:00", probability: 0.95)
        ], fetchedAt: Date())
        await service.scheduleAlerts(for: expired, cityName: "Campinas")
        XCTAssertEqual(recorder.scheduled.count, 1)
    }

    func test_ubuntuFonts_areRegisteredInAppBundle() {
        for name in ["Ubuntu-Light", "Ubuntu-Regular", "Ubuntu-Medium", "Ubuntu-Bold"] {
            XCTAssertNotNil(UIFont(name: name, size: 12), name)
            XCTAssertNotNil(Bundle.main.url(forResource: name, withExtension: "ttf"), name)
        }
    }

    func test_mockWeatherService_concurrentSuspendedCallsAllResume() async throws {
        let mock = MockWeatherService()
        mock.shouldSuspend = true
        mock.result = .success(Fixtures.cityWeather())
        let place = Location(name: "Campinas", latitude: -22.9, longitude: -47.06, country: "Brasil")
        let first = Task { try await mock.fetchWeather(at: place) }
        let second = Task { try await mock.fetchWeather(at: place) }
        await waitUntil { mock.callCount == 2 }

        mock.resume()

        let firstWeather = try await first.value
        let secondWeather = try await second.value
        XCTAssertEqual(firstWeather.cityName, "Campinas")
        XCTAssertEqual(secondWeather.cityName, "Campinas")
    }

    func test_mockLocationService_concurrentSuspendedCallsAllResumeAndFlagClears() async throws {
        let mock = MockLocationService()
        mock.shouldSuspend = true
        let first = Task { try await mock.currentLocation() }
        let second = Task { try await mock.currentLocation() }
        await waitUntil { mock.currentLocationCallCount == 2 }

        mock.resume()

        _ = try await first.value
        _ = try await second.value
        _ = try await mock.currentLocation()
        XCTAssertEqual(mock.currentLocationCallCount, 3)
    }

    func test_makeHours_clampsProbabilityAndDeduplicatesTimes() throws {
        let json = """
        {"current":{"time":"2026-12-19T14:30","temperature_2m":27,"apparent_temperature":28,"relative_humidity_2m":60,"wind_speed_10m":10,"weather_code":2},
         "daily":{"time":["2026-12-19"],"weather_code":[2],"temperature_2m_max":[30],"temperature_2m_min":[20]},
         "hourly":{"time":["2026-12-19T14:00","2026-12-19T14:00","2026-12-19T15:00"],"temperature_2m":[25,26,27],"weather_code":[61,61,61],"precipitation_probability":[140,10,-5]}}
        """
        let forecast = try JSONDecoder().decode(ForecastResponse.self, from: Data(json.utf8))
        let hours = WeatherService().makeHours(from: forecast)
        XCTAssertEqual(hours.map(\.id), ["2026-12-19T14:00", "2026-12-19T15:00"])
        XCTAssertEqual(hours.map(\.precipitationProbability), [100, 0])
    }

    func test_labels_nonFiniteValuesDoNotCrash() {
        XCTAssertEqual(MeasurementSystem.metric.temperatureLabel(celsius: .nan), "—")
        XCTAssertEqual(MeasurementSystem.imperial.temperatureLabel(celsius: .infinity), "—")
        XCTAssertEqual(MeasurementSystem.metric.windLabel(kilometersPerHour: .nan), "0 km/h")
        XCTAssertEqual(MeasurementSystem.metric.rainLabel(millimeters: .nan, locale: Locale(identifier: "en")), "0 mm")
        XCTAssertEqual(period(start: "2026-12-19T13:00", probability: .nan).probabilityPercent, 0)
        XCTAssertEqual(period(start: "2026-12-19T99:00", probability: 0.5).clockLabel, "00:00")
    }


    func test_rainAlertPlanner_triggerTimingAndCap() throws {
        let formatter = ISO8601DateFormatter()
        let now = try XCTUnwrap(formatter.date(from: "2026-12-19T14:00:00Z"))
        func utcPeriod(_ start: String, _ probability: Double = 0.9) -> RainConfidencePeriod {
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
            utcPeriod("2026-12-19T13:20"),
            utcPeriod("2026-12-19T13:40"),
            utcPeriod("2026-12-19T14:10"),
            utcPeriod("2026-12-19T15:00")
        ], fetchedAt: now, utcOffsetSeconds: 0)
        let plans = RainAlertPlanner.plans(in: forecast, threshold: 0.7, alreadyAlerted: [], now: now)
        XCTAssertEqual(plans.map(\.period.start), [
            "2026-12-19T13:40",
            "2026-12-19T14:10",
            "2026-12-19T15:00"
        ])
        XCTAssertEqual(plans.map(\.triggerDelay), [60, 60, 1_800])

        let many = RainConfidenceForecast(periods: (0..<10).map { index in
            utcPeriod(String(format: "2026-12-%02lldT%02lld:00", 20 + index / 8, (index % 8) * 3))
        }, fetchedAt: now, utcOffsetSeconds: 0)
        let capped = RainAlertPlanner.plans(in: many, threshold: 0.7, alreadyAlerted: [], now: now)
        XCTAssertEqual(capped.count, RainAlertPlanner.maximumAlertsPerForecast)
        XCTAssertEqual(capped.first?.period.start, "2026-12-20T00:00")
    }

    func test_rainAlertService_prunesOldAlertedEntries() async {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        isolated.defaults.set(["Campinas|2020-01-01T13:00"], forKey: RainAlertService.alertedKey)
        let recorder = RainAlertRecorder()
        let service = makeRainAlertService(defaults: isolated.defaults, recorder: recorder)
        service.isEnabled = true
        let forecast = RainConfidenceForecast(periods: [
            period(start: "2099-01-01T13:00", probability: 0.85)
        ], fetchedAt: Date())
        await service.scheduleAlerts(for: forecast, cityName: "Campinas")
        let stored = isolated.defaults.stringArray(forKey: RainAlertService.alertedKey) ?? []
        XCTAssertEqual(stored, ["Campinas|2099-01-01T13:00"])
    }

    func test_makeHours_missingOrPastCurrentReturnsEmpty() throws {
        let missingCurrent = """
        {"current":{"temperature_2m":27,"apparent_temperature":28,"relative_humidity_2m":60,"wind_speed_10m":10,"weather_code":2},
         "daily":{"time":["2026-12-19"],"weather_code":[2],"temperature_2m_max":[30],"temperature_2m_min":[20]},
         "hourly":{"time":["2026-12-19T08:00","2026-12-19T09:00"],"temperature_2m":[25,26],"weather_code":[61,61]}}
        """
        let missingForecast = try JSONDecoder().decode(ForecastResponse.self, from: Data(missingCurrent.utf8))
        XCTAssertTrue(WeatherService().makeHours(from: missingForecast).isEmpty)

        let pastHourly = """
        {"current":{"time":"2026-12-19T20:00","temperature_2m":27,"apparent_temperature":28,"relative_humidity_2m":60,"wind_speed_10m":10,"weather_code":2},
         "daily":{"time":["2026-12-19"],"weather_code":[2],"temperature_2m_max":[30],"temperature_2m_min":[20]},
         "hourly":{"time":["2026-12-19T08:00","2026-12-19T09:00"],"temperature_2m":[25,26],"weather_code":[61,61]}}
        """
        let pastForecast = try JSONDecoder().decode(ForecastResponse.self, from: Data(pastHourly.utf8))
        XCTAssertTrue(WeatherService().makeHours(from: pastForecast).isEmpty)
    }

    func test_locationService_rejectsStaleAndInaccurateFixes() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        func fix(age: TimeInterval, accuracy: CLLocationAccuracy) -> CLLocation {
            CLLocation(
                coordinate: CLLocationCoordinate2D(latitude: -22.9, longitude: -47.06),
                altitude: 0,
                horizontalAccuracy: accuracy,
                verticalAccuracy: -1,
                timestamp: now.addingTimeInterval(-age)
            )
        }
        XCTAssertTrue(WeatherLocationService.isAcceptable(fix(age: 10, accuracy: 100), now: now))
        XCTAssertFalse(WeatherLocationService.isAcceptable(fix(age: 3_600, accuracy: 100), now: now))
        XCTAssertFalse(WeatherLocationService.isAcceptable(fix(age: 10, accuracy: 20_000), now: now))
        XCTAssertFalse(WeatherLocationService.isAcceptable(fix(age: 10, accuracy: -1), now: now))
        XCTAssertGreaterThan(WeatherLocationService.authorizationTimeoutSeconds, 0)
    }

    private func makeRainAlertService(defaults: UserDefaults, recorder: RainAlertRecorder) -> RainAlertService {
        RainAlertService(
            defaults: defaults,
            requestAuthorization: { recorder.granted },
            isAuthorized: { recorder.authorized },
            scheduleNotification: { identifier, title, body, delay in
                if recorder.shouldFail {
                    throw WeatherError.badResponse
                }
                recorder.scheduled.append((identifier, title, body, delay))
            }
        )
    }

    private func waitUntil(_ condition: () -> Bool,
                           file: StaticString = #filePath,
                           line: UInt = #line) async {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("A condição não foi satisfeita a tempo", file: file, line: line)
    }
}

@MainActor
private final class RainAlertRecorder {
    var granted = true
    var authorized = true
    var shouldFail = false
    var scheduled: [(String, String, String, TimeInterval)] = []
}
