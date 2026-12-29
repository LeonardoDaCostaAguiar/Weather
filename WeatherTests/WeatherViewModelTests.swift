import XCTest
import CoreLocation
@testable import Weather

@MainActor
final class WeatherViewModelTests: XCTestCase {

    private var service: MockWeatherService!
    private var locationService: MockLocationService!
    private var sut: WeatherViewModel!
    private var suiteName: String!
    private(set) var savedSnapshots: [WidgetWeatherSnapshot] = []

    override func setUp() async throws {
        try await super.setUp()

        let service = MockWeatherService()
        let locationService = MockLocationService()
        let isolated = TestDefaults.make()
        suiteName = isolated.suiteName
        savedSnapshots = []

        self.service = service
        self.locationService = locationService
        sut = WeatherViewModel(
            service: service,
            weatherLocationService: locationService,
            rainAlerts: RainAlertService(defaults: isolated.defaults),
            snapshotSaver: { [weak self] snapshot in self?.savedSnapshots.append(snapshot) }
        )
    }

    override func tearDown() async throws {
        sut = nil
        locationService = nil
        service = nil
        if let suiteName {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }
        suiteName = nil
        try await super.tearDown()
    }


    func test_initialState_isIdleWithEmptyCity() {
        XCTAssertNil(sut.weather)
        XCTAssertFalse(sut.isLoading)
        XCTAssertEqual(sut.city, "")
    }

    func test_search_withEmptyCity_showsFeedbackAndDoesNotCallService() async {
        sut.city = ""

        await sut.search()

        XCTAssertNil(sut.weather)
        XCTAssertFalse(sut.isLoading)
        XCTAssertEqual(sut.errorMessage, WeatherLocalization.string("weather.error.emptyCity"))
        XCTAssertTrue(service.requestedCities.isEmpty)
    }

    func test_search_withWhitespaceOnlyCity_showsFeedbackAndDoesNotCallService() async {
        sut.city = "   \n  "

        await sut.search()

        XCTAssertNil(sut.weather)
        XCTAssertFalse(sut.isLoading)
        XCTAssertEqual(sut.errorMessage, WeatherLocalization.string("weather.error.emptyCity"))
        XCTAssertTrue(service.requestedCities.isEmpty)
    }

    func test_search_trimsCityBeforeCallingService() async {
        service.result = .success(Fixtures.cityWeather())
        sut.city = "  Campinas \n"

        await sut.search()

        XCTAssertEqual(service.requestedCities, ["Campinas"])
    }

    func test_search_onSuccess_setsLoadedState() async throws {
        service.result = .success(Fixtures.cityWeather(name: "Campinas"))
        sut.city = "Campinas"

        await sut.search()

        let weather = try XCTUnwrap(sut.weather)
        XCTAssertEqual(weather.cityName, "Campinas")
        XCTAssertEqual(weather.days.count, 1)
    }

    func test_search_onFailure_setsFailedStateWithLocalizedMessage() async {
        service.result = .failure(WeatherError.cityNotFound)
        sut.city = "Xyzzy"

        await sut.search()

        XCTAssertEqual(sut.errorMessage, WeatherLocalization.string("weather.error.cityNotFound"))
    }

    func test_search_setsLoadingWhileRequestIsInFlight() async {
        service.shouldSuspend = true
        service.result = .success(Fixtures.cityWeather())
        sut.city = "Campinas"

        let task = Task { await sut.search() }
        await waitUntil { service.callCount == 1 }

        XCTAssertTrue(sut.isLoading)

        service.resume()
        await task.value

        XCTAssertNotNil(sut.weather)
    }

    func test_search_afterFailure_canSucceedOnNextAttempt() async {
        sut.city = "Campinas"

        service.result = .failure(WeatherError.badResponse)
        await sut.search()
        XCTAssertNotNil(sut.errorMessage)

        service.result = .success(Fixtures.cityWeather())
        await sut.search()
        XCTAssertNotNil(sut.weather)
        XCTAssertNil(sut.errorMessage)
    }

    func test_searchByCurrentLocation_onSuccess_usesCoordinatesAndCityName() async throws {
        locationService.locationResult = .success(CLLocation(latitude: -22.9, longitude: -47.06))
        locationService.cityNameResult = "Campinas"
        service.result = .success(Fixtures.cityWeather())

        await sut.searchByCurrentLocation()

        let place = try XCTUnwrap(service.requestedLocations.first)
        XCTAssertEqual(place.name, "Campinas")
        XCTAssertEqual(place.latitude, -22.9, accuracy: 0.0001)
        XCTAssertEqual(place.longitude, -47.06, accuracy: 0.0001)
        XCTAssertNil(place.country)

        XCTAssertEqual(sut.city, "Campinas")
        XCTAssertNotNil(sut.weather)
    }

    func test_searchByCurrentLocation_whenCityNameIsUnavailable_usesFallbackName() async throws {
        locationService.cityNameResult = nil
        let fallbackName = WeatherLocalization.string("weather.location.current")
        service.result = .success(Fixtures.cityWeather(name: fallbackName))

        await sut.searchByCurrentLocation()

        let place = try XCTUnwrap(service.requestedLocations.first)
        XCTAssertEqual(place.name, fallbackName)
        XCTAssertEqual(sut.city, fallbackName)
        XCTAssertNotNil(sut.weather)
    }

    func test_searchByCurrentLocation_whenPermissionDenied_setsFailedAndSkipsService() async {
        locationService.locationResult = .failure(LocationError.denied)

        await sut.searchByCurrentLocation()

        XCTAssertEqual(sut.errorMessage, LocationError.denied.errorDescription)
        XCTAssertEqual(service.callCount, 0)
        XCTAssertEqual(sut.city, "")
    }

    func test_searchByCurrentLocation_whenWeatherServiceFails_setsFailedAndKeepsCity() async {
        service.result = .failure(WeatherError.badResponse)

        await sut.searchByCurrentLocation()

        XCTAssertEqual(sut.errorMessage, WeatherError.badResponse.errorDescription)
        XCTAssertEqual(sut.city, "", "a cidade só deve ser preenchida quando a busca dá certo")
    }

    func test_searchByCurrentLocation_secondCallSupersedesFirst() async {
        locationService.shouldSuspend = true
        service.result = .success(Fixtures.cityWeather())

        let first = Task { await sut.searchByCurrentLocation() }
        await waitUntil { locationService.currentLocationCallCount == 1 }
        XCTAssertTrue(sut.isLoading)

        locationService.shouldSuspend = false
        await sut.searchByCurrentLocation()
        XCTAssertEqual(locationService.currentLocationCallCount, 2)
        XCTAssertNotNil(sut.weather)

        locationService.resume()
        await first.value
        XCTAssertNotNil(sut.weather)
    }

    func test_search_rapidCityChange_lastRequestWins() async {
        service.suspendedCities = ["São Paulo"]
        service.resultsByCity = [
            "São Paulo": .success(Fixtures.cityWeather(name: "São Paulo")),
            "Campinas": .success(Fixtures.cityWeather(name: "Campinas"))
        ]

        sut.city = "São Paulo"
        let slow = Task { await sut.search() }
        await waitUntil { service.requestedCities == ["São Paulo"] }

        sut.city = "Campinas"
        await sut.search()
        XCTAssertEqual(sut.weather?.cityName, "Campinas")

        service.resume(city: "São Paulo")
        await slow.value
        XCTAssertEqual(sut.weather?.cityName, "Campinas")
        XCTAssertFalse(sut.isLoading)
    }

    func test_search_failureAfterSuccess_keepsLastWeatherAndShowsError() async {
        service.result = .success(Fixtures.cityWeather(name: "Campinas"))
        sut.city = "Campinas"
        await sut.search()

        service.result = .failure(WeatherError.offline)
        await sut.search()

        XCTAssertEqual(sut.weather?.cityName, "Campinas")
        XCTAssertEqual(sut.errorMessage, WeatherError.offline.errorDescription)
        XCTAssertFalse(sut.isLoading)
    }

    func test_search_withHomonymousCities_showsSuggestionsAndSelectionFetchesChosenCity() async {
        service.locationsByCity["Springfield"] = [
            Location(name: "Springfield", latitude: 39.78, longitude: -89.65, country: "United States", admin1: "Illinois"),
            Location(name: "Springfield", latitude: 37.21, longitude: -93.29, country: "United States", admin1: "Missouri")
        ]
        service.result = .success(Fixtures.cityWeather(name: "Springfield"))
        sut.city = "Springfield"

        await sut.search()

        XCTAssertEqual(sut.suggestions.count, 2)
        XCTAssertNil(sut.weather)
        await sut.selectSuggestion(sut.suggestions[1])
        XCTAssertTrue(sut.suggestions.isEmpty)
        XCTAssertEqual(service.requestedLocations.last?.latitude, 37.21)
        XCTAssertEqual(sut.weather?.cityName, "Springfield")
    }

    func test_retry_repeatsLastCitySearch() async {
        service.result = .failure(WeatherError.offline)
        sut.city = "Campinas"
        await sut.search()

        service.result = .success(Fixtures.cityWeather(name: "Campinas"))
        await sut.retry()

        XCTAssertEqual(service.requestedCities, ["Campinas", "Campinas"])
        XCTAssertEqual(sut.weather?.cityName, "Campinas")
        XCTAssertNil(sut.errorMessage)
    }


    func test_search_rainFailureReusesPreviousConfidenceOnlyForSameCoordinates() async {
        func weather(latitude: Double, longitude: Double) -> CityWeather {
            var value = Fixtures.cityWeather(name: "Campinas")
            value.latitude = latitude
            value.longitude = longitude
            return value
        }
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
        let confidence = RainConfidenceForecast(periods: [period], fetchedAt: Date(), utcOffsetSeconds: 0)
        service.result = .success(weather(latitude: -22.9, longitude: -47.06))
        service.rainConfidenceResult = .success(confidence)
        sut.city = "Campinas"
        await sut.search()
        XCTAssertEqual(sut.weather?.rainConfidence?.periods, [period])

        service.rainConfidenceResult = .failure(WeatherError.offline)
        await sut.search()
        XCTAssertEqual(sut.weather?.rainConfidence?.periods, [period])

        service.result = .success(weather(latitude: 39.78, longitude: -89.65))
        await sut.search()
        XCTAssertNil(sut.weather?.rainConfidence)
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

