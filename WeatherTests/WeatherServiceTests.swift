import XCTest
@testable import Weather

final class WeatherServiceTests: XCTestCase {
    override func setUp() {
        super.setUp()
        MockURLProtocol.reset()
    }

    override func tearDown() {
        MockURLProtocol.reset()
        super.tearDown()
    }

    func test_fetchWeatherForCity_fetchesLocationAndForecast() async throws {
        MockURLProtocol.handler = { request in
            let url = try XCTUnwrap(request.url)
            if url.host == "geocoding-api.open-meteo.com" {
                let name = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first(where: { $0.name == "name" })?.value
                XCTAssertEqual(name, "Campinas")
                return (MockURLProtocol.response(for: request), Data(Fixtures.geocodingJSON.utf8))
            }
            if url.host == "api.open-meteo.com" {
                return (MockURLProtocol.response(for: request), Data(Fixtures.forecastJSON.utf8))
            }
            throw URLError(.badURL)
        }

        let service = WeatherService(session: .mocked())
        let weather = try await service.fetchWeather(for: "Campinas")

        XCTAssertEqual(weather.cityName, "Campinas")
        XCTAssertEqual(weather.current.temperature, 24.5)
        XCTAssertEqual(weather.days.count, 2)
        XCTAssertEqual(weather.days[0].id, "2026-11-08")
        XCTAssertEqual(weather.days[0].condition, .rain)
        XCTAssertEqual(weather.days[0].max, 28)
        XCTAssertEqual(weather.days[0].min, 18)
        XCTAssertEqual(MockURLProtocol.requests.count, 2)
    }

    func test_fetchWeatherForLocation_fetchesOnlyForecast() async throws {
        MockURLProtocol.handler = { request in
            (MockURLProtocol.response(for: request), Data(Fixtures.forecastJSON.utf8))
        }
        let service = WeatherService(session: .mocked())
        let location = Location(name: "Campinas", latitude: -22.9, longitude: -47.06, country: "Brasil")

        let weather = try await service.fetchWeather(at: location)

        XCTAssertEqual(weather.cityName, "Campinas")
        XCTAssertEqual(MockURLProtocol.requests.count, 1)
        XCTAssertEqual(MockURLProtocol.requests.first?.url?.host, "api.open-meteo.com")
    }

    func test_fetchWeatherForCity_withoutSearchResults_throwsCityNotFound() async {
        MockURLProtocol.handler = { request in
            (MockURLProtocol.response(for: request), Data(#"{"results":[]}"#.utf8))
        }
        let service = WeatherService(session: .mocked())

        do {
            _ = try await service.fetchWeather(for: "Cidade inexistente")
            XCTFail("Esperava WeatherError.cityNotFound")
        } catch {
            guard case WeatherError.cityNotFound = error else {
                return XCTFail("Erro inesperado: \(error)")
            }
        }
        XCTAssertEqual(MockURLProtocol.requests.count, 1)
    }

    func test_fetchWeather_whenServerReturnsError_throwsBadResponse() async {
        MockURLProtocol.handler = { request in
            (MockURLProtocol.response(for: request, status: 500), Data())
        }
        let service = WeatherService(session: .mocked())
        let location = Location(name: "Campinas", latitude: -22.9, longitude: -47.06, country: nil)

        do {
            _ = try await service.fetchWeather(at: location)
            XCTFail("Esperava WeatherError.badResponse")
        } catch {
            guard case WeatherError.badResponse = error else {
                return XCTFail("Erro inesperado: \(error)")
            }
        }
    }

    func test_fetchWeather_whenResponseIsInvalid_throwsBadResponse() async {
        MockURLProtocol.handler = { request in
            (MockURLProtocol.response(for: request), Data("{}".utf8))
        }
        let service = WeatherService(session: .mocked())
        let location = Location(name: "Campinas", latitude: -22.9, longitude: -47.06, country: nil)

        do {
            _ = try await service.fetchWeather(at: location)
            XCTFail("Esperava WeatherError.badResponse")
        } catch {
            guard case WeatherError.badResponse = error else {
                return XCTFail("Erro inesperado: \(error)")
            }
        }
    }

    func test_fetchWeather_whenDailyArraysDiverge_throwsBadResponseInsteadOfCrashing() async {
        let daily = #"{"time":["2026-11-08","2026-11-09"],"weather_code":[61],"temperature_2m_max":[28.0,29.0],"temperature_2m_min":[18.0,19.0]}"#
        MockURLProtocol.handler = { request in
            (MockURLProtocol.response(for: request), Data(Fixtures.makeForecastJSON(daily: daily).utf8))
        }
        let service = WeatherService(session: .mocked())
        let location = Location(name: "Campinas", latitude: -22.9, longitude: -47.06, country: nil)

        do {
            _ = try await service.fetchWeather(at: location)
            XCTFail("Esperava WeatherError.badResponse")
        } catch {
            guard case WeatherError.badResponse = error else {
                return XCTFail("Erro inesperado: \(error)")
            }
        }
    }

    func test_fetchWeather_whenDailyIsEmpty_throwsBadResponse() async {
        let daily = #"{"time":[],"weather_code":[],"temperature_2m_max":[],"temperature_2m_min":[]}"#
        MockURLProtocol.handler = { request in
            (MockURLProtocol.response(for: request), Data(Fixtures.makeForecastJSON(daily: daily).utf8))
        }
        let service = WeatherService(session: .mocked())
        let location = Location(name: "Campinas", latitude: -22.9, longitude: -47.06, country: nil)

        do {
            _ = try await service.fetchWeather(at: location)
            XCTFail("Esperava WeatherError.badResponse")
        } catch {
            guard case WeatherError.badResponse = error else {
                return XCTFail("Erro inesperado: \(error)")
            }
        }
    }

    func test_fetchWeather_whenOffline_throwsOfflineError() async {
        MockURLProtocol.handler = { _ in
            throw URLError(.notConnectedToInternet)
        }
        let service = WeatherService(session: .mocked())
        let location = Location(name: "Campinas", latitude: -22.9, longitude: -47.06, country: nil)

        do {
            _ = try await service.fetchWeather(at: location)
            XCTFail("Esperava WeatherError.offline")
        } catch {
            guard case WeatherError.offline = error else {
                return XCTFail("Erro inesperado: \(error)")
            }
        }
    }

    func test_fetchWeather_whenRequestTimesOut_throwsTimedOutError() async {
        MockURLProtocol.handler = { _ in
            throw URLError(.timedOut)
        }
        let service = WeatherService(session: .mocked())
        let location = Location(name: "Campinas", latitude: -22.9, longitude: -47.06, country: nil)

        do {
            _ = try await service.fetchWeather(at: location)
            XCTFail("Esperava WeatherError.timedOut")
        } catch {
            guard case WeatherError.timedOut = error else {
                return XCTFail("Erro inesperado: \(error)")
            }
        }
    }

    func test_fetchWeather_requestsFiveForecastDays() async throws {
        MockURLProtocol.handler = { request in
            (MockURLProtocol.response(for: request), Data(Fixtures.forecastJSON.utf8))
        }
        let service = WeatherService(session: .mocked())
        let location = Location(name: "Campinas", latitude: -22.9, longitude: -47.06, country: nil)

        _ = try await service.fetchWeather(at: location)

        let queryItems = URLComponents(url: try XCTUnwrap(MockURLProtocol.requests.first?.url), resolvingAgainstBaseURL: false)?.queryItems
        XCTAssertEqual(queryItems?.first(where: { $0.name == "forecast_days" })?.value, "5")
    }

    func test_fetchWeather_clampsHumidityAndNegativeWind() async throws {
        let json = """
        {"current":{"time":"2026-12-19T14:00","temperature_2m":24,"apparent_temperature":25,"relative_humidity_2m":140,"wind_speed_10m":-3,"weather_code":2,"is_day":1},
         "daily":{"time":["2026-12-19"],"weather_code":[2],"temperature_2m_max":[28],"temperature_2m_min":[18],"uv_index_max":[-1]}}
        """
        MockURLProtocol.handler = { request in
            (MockURLProtocol.response(for: request), Data(json.utf8))
        }
        let service = WeatherService(session: .mocked())
        let weather = try await service.fetchWeather(at: Location(name: "Campinas", latitude: -22.9, longitude: -47.06, country: nil))
        XCTAssertEqual(weather.current.humidity, 100)
        XCTAssertEqual(weather.current.windSpeed, 0)
        XCTAssertNil(weather.uvIndexMax)
    }

    func test_fetchRainAndAirQuality_rejectInvalidCoordinatesWithoutRequest() async {
        MockURLProtocol.handler = { request in
            (MockURLProtocol.response(for: request), Data("{}".utf8))
        }
        let service = WeatherService(session: .mocked())
        for location in [
            Location(name: "Inválida", latitude: 91, longitude: 0, country: nil),
            Location(name: "Inválida", latitude: 0, longitude: -181, country: nil),
            Location(name: "Inválida", latitude: .nan, longitude: 0, country: nil)
        ] {
            do {
                _ = try await service.fetchRainConfidence(at: location)
                XCTFail("Esperava WeatherError.badResponse")
            } catch {
                guard case WeatherError.badResponse = error else {
                    return XCTFail("Erro inesperado: \(error)")
                }
            }
            do {
                _ = try await service.fetchAirQuality(at: location)
                XCTFail("Esperava WeatherError.badResponse")
            } catch {
                guard case WeatherError.badResponse = error else {
                    return XCTFail("Erro inesperado: \(error)")
                }
            }
        }
        XCTAssertTrue(MockURLProtocol.requests.isEmpty)
    }
}
