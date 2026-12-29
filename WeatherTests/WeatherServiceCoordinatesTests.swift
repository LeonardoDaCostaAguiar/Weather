import XCTest
import CoreLocation
@testable import Weather

@MainActor
final class WeatherServiceCoordinatesTests: XCTestCase {

    private var sut: WeatherService!

    override func setUp() async throws {
        try await super.setUp()
        MockURLProtocol.reset()
        sut = WeatherService(session: .mocked())
    }

    override func tearDown() async throws {
        MockURLProtocol.reset()
        sut = nil
        try await super.tearDown()
    }

    func test_fetchWeatherForCity_carriesCoordinatesFromGeocoding() async throws {
        stubSuccess()

        let weather = try await sut.fetchWeather(for: "Campinas")

        XCTAssertEqual(try XCTUnwrap(weather.latitude), -22.90556, accuracy: 0.00001)
        XCTAssertEqual(try XCTUnwrap(weather.longitude), -47.06083, accuracy: 0.00001)
    }

    func test_fetchWeatherForCity_carriesCityNameAndTemperature() async throws {
        stubSuccess()

        let weather = try await sut.fetchWeather(for: "Campinas")

        XCTAssertEqual(weather.cityName, "Campinas")
        XCTAssertEqual(weather.current.temperature, 24.5)
    }

    func test_fetchWeatherAtLocation_carriesTheGivenCoordinates() async throws {
        stubSuccess()
        let location = Location(name: "Minha localização", latitude: -22.9, longitude: -47.06, country: nil)

        let weather = try await sut.fetchWeather(at: location)

        XCTAssertEqual(try XCTUnwrap(weather.latitude), -22.9, accuracy: 0.00001)
        XCTAssertEqual(try XCTUnwrap(weather.longitude), -47.06, accuracy: 0.00001)

        XCTAssertEqual(weather.cityName, "Minha localização")
    }

    private func stubSuccess() {
        MockURLProtocol.handler = { request in
            let json = request.url?.host == "geocoding-api.open-meteo.com"
                ? Fixtures.geocodingJSON
                : Fixtures.forecastJSON
            return (MockURLProtocol.response(for: request), Data(json.utf8))
        }
    }
}
