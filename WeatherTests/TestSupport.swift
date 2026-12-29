import XCTest
import CoreLocation
import Foundation
@testable import Weather

enum TestDefaults {
    static func make() -> (defaults: UserDefaults, suiteName: String) {
        let suiteName = "weather-tests-\(UUID().uuidString)"
        return (UserDefaults(suiteName: suiteName)!, suiteName)
    }
}

final class MockURLProtocol: URLProtocol {

    private static let lock = NSLock()
    nonisolated(unsafe) private static var storedHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
    nonisolated(unsafe) private static var storedRequests: [URLRequest] = []

    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return storedHandler
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            storedHandler = newValue
        }
    }

    static var requests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return storedRequests
    }

    static func reset() {
        lock.lock()
        defer { lock.unlock() }
        storedHandler = nil
        storedRequests = []
    }

    private static func record(_ request: URLRequest) {
        lock.lock()
        defer { lock.unlock() }
        storedRequests.append(request)
    }

    static func response(for request: URLRequest, status: Int = 200) -> HTTPURLResponse {
        HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.record(request)

        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }

        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

extension URLSession {

    static func mocked() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: configuration)
    }
}

enum Fixtures {

    static let geocodingJSON = #"""
    {"results":[{"name":"Campinas","latitude":-22.90556,"longitude":-47.06083,"country":"Brasil"}]}
    """#

    static let defaultDailyJSON = #"""
    {"time":["2026-11-08","2026-11-14"],"weather_code":[61,0],"temperature_2m_max":[28.0,30.5],"temperature_2m_min":[18.0,19.5]}
    """#

    static let forecastJSON = makeForecastJSON()

    static func makeForecastJSON(daily: String = defaultDailyJSON) -> String {
        """
        {
          "current": {
            "temperature_2m": 24.5,
            "apparent_temperature": 26.1,
            "relative_humidity_2m": 60,
            "wind_speed_10m": 12.3,
            "weather_code": 2
          },
          "daily": \(daily)
        }
        """
    }

    static let current = ForecastResponse.Current(
        temperature: 24.5,
        apparentTemperature: 26.1,
        humidity: 60,
        windSpeed: 12.3,
        weatherCode: 2
    )

    static func cityWeather(name: String = "Campinas") -> CityWeather {
        CityWeather(
            cityName: name,
            current: current,
            days: [
                DayForecast(id: "2026-11-08", weekday: "Domingo", condition: .rain, max: 28, min: 18)
            ]
        )
    }
}

@MainActor
final class MockWeatherService: WeatherServicing {

    var result: Result<CityWeather, Error> = .failure(WeatherError.badResponse)
    var resultsByCity: [String: Result<CityWeather, Error>] = [:]
    var locationsByCity: [String: [Location]] = [:]
    var suspendedCities: Set<String> = []

    var shouldSuspend = false
    var rainConfidenceResult: Result<RainConfidenceForecast, Error> = .failure(WeatherError.badResponse)
    private(set) var requestedRainConfidenceLocations: [Location] = []

    private(set) var requestedCities: [String] = []
    private(set) var requestedLocations: [Location] = []
    private var pending: [CheckedContinuation<Void, Never>] = []
    private var pendingByCity: [String: [CheckedContinuation<Void, Never>]] = [:]

    var callCount: Int { requestedCities.count + requestedLocations.count }

    func searchLocations(named city: String) async throws -> [Location] {
        requestedCities.append(city)
        if shouldSuspend {
            await withCheckedContinuation { pending.append($0) }
        }
        if suspendedCities.contains(city) {
            await withCheckedContinuation { pendingByCity[city, default: []].append($0) }
        }
        if let locations = locationsByCity[city] {
            return locations
        }
        switch resultsByCity[city] ?? result {
        case .success:
            return [Location(name: city, latitude: -22.9, longitude: -47.06, country: "Brasil", admin1: "São Paulo")]
        case .failure(let error):
            throw error
        }
    }

    func fetchWeather(for city: String) async throws -> CityWeather {
        requestedCities.append(city)
        if suspendedCities.contains(city) {
            await withCheckedContinuation { pendingByCity[city, default: []].append($0) }
        }
        return try (resultsByCity[city] ?? result).get()
    }

    func fetchWeather(at location: Location) async throws -> CityWeather {
        requestedLocations.append(location)
        return try await respond(for: location.name)
    }

    func fetchRainConfidence(at location: Location) async throws -> RainConfidenceForecast {
        requestedRainConfidenceLocations.append(location)
        return try rainConfidenceResult.get()
    }

    var airQualityResult: Result<AirQuality, Error> = .failure(WeatherError.badResponse)

    func fetchAirQuality(at location: Location) async throws -> AirQuality {
        try airQualityResult.get()
    }

    var inmetAlertsResult: Result<[InmetAlert], Error> = .success([])
    private(set) var requestedInmetLocations: [Location] = []

    func fetchInmetAlerts(at location: Location) async throws -> [InmetAlert] {
        requestedInmetLocations.append(location)
        return try inmetAlertsResult.get()
    }

    func resume() {
        shouldSuspend = false
        let waiters = pending
        pending = []
        waiters.forEach { $0.resume() }
    }

    func resume(city: String) {
        suspendedCities.remove(city)
        let waiters = pendingByCity[city] ?? []
        pendingByCity[city] = nil
        waiters.forEach { $0.resume() }
    }

    private func respond(for city: String) async throws -> CityWeather {
        if shouldSuspend {
            await withCheckedContinuation { pending.append($0) }
        }
        return try (resultsByCity[city] ?? result).get()
    }
}

@MainActor
final class MockLocationService: WeatherLocationProviding {

    var locationResult: Result<CLLocation, Error> = .success(CLLocation(latitude: -22.9, longitude: -47.06))
    var cityNameResult: String? = "Campinas"
    var shouldSuspend = false

    private(set) var currentLocationCallCount = 0
    private var pending: [CheckedContinuation<Void, Never>] = []

    func currentLocation() async throws -> CLLocation {
        currentLocationCallCount += 1
        if shouldSuspend {
            await withCheckedContinuation { pending.append($0) }
        }
        return try locationResult.get()
    }

    func cityName(for location: CLLocation) async -> String? {
        cityNameResult
    }

    func resume() {
        shouldSuspend = false
        let waiters = pending
        pending = []
        waiters.forEach { $0.resume() }
    }
}
