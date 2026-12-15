import CarPlay
import CoreLocation
import XCTest
@testable import Weather

@MainActor
final class CarPlayWeatherControllerTests: XCTestCase {

    final class FakeInterfaceController: CarPlayInterfaceControlling {
        private(set) var rootTemplates: [CPTemplate] = []
        private(set) var pushedTemplates: [CPTemplate] = []
        private(set) var presentedTemplates: [CPTemplate] = []

        func setRootTemplate(_ rootTemplate: CPTemplate, animated: Bool, completion: ((Bool, Error?) -> Void)?) {
            rootTemplates.append(rootTemplate)
            completion?(true, nil)
        }

        func pushTemplate(_ templateToPush: CPTemplate, animated: Bool, completion: ((Bool, Error?) -> Void)?) {
            pushedTemplates.append(templateToPush)
            completion?(true, nil)
        }

        func presentTemplate(_ templateToPresent: CPTemplate, animated: Bool, completion: ((Bool, Error?) -> Void)?) {
            presentedTemplates.append(templateToPresent)
            completion?(true, nil)
        }
    }

    private var locale: Locale { Locale(identifier: "pt-BR") }

    private func day(_ id: String, _ weekday: String, max: Double, min: Double, condition: WeatherCondition = .clear) -> DayForecast {
        DayForecast(id: id, weekday: weekday, condition: condition, max: max, min: min)
    }

    private func makeController(
        interfaceController: FakeInterfaceController? = nil,
        locationService: MockLocationService? = nil,
        weatherService: MockWeatherService? = nil
    ) -> (CarPlayWeatherController, FakeInterfaceController, MockLocationService, MockWeatherService, CarPlayMapViewController) {
        let interfaceController = interfaceController ?? FakeInterfaceController()
        let locationService = locationService ?? MockLocationService()
        let weatherService = weatherService ?? MockWeatherService()
        let mapViewController = CarPlayMapViewController()
        let controller = CarPlayWeatherController(
            interfaceController: interfaceController,
            mapViewController: mapViewController,
            locationService: locationService,
            weatherService: weatherService
        )
        return (controller, interfaceController, locationService, weatherService, mapViewController)
    }

    func test_dayLabel_firstDayIsTodayAndOthersAreThreeLetters() {
        let days = [
            day("2026-11-08", "Domingo", max: 28, min: 18),
            day("2026-11-09", "Segunda-Feira", max: 29, min: 18)
        ]

        XCTAssertEqual(CarPlayWeatherController.dayLabel(for: days[0], index: 0, locale: locale), "Hoje")
        XCTAssertEqual(CarPlayWeatherController.dayLabel(for: days[1], index: 1, locale: locale), "Seg")
    }

    func test_forecastDetail_showsMaxAndMinRounded() {
        let forecast = day("2026-11-08", "Domingo", max: 32.4, min: 23.6)

        XCTAssertEqual(CarPlayWeatherController.forecastDetail(for: forecast), "32°C / 24°C")
    }

    func test_annotationText_showsTemperatureAndCondition() {
        XCTAssertEqual(
            CarPlayWeatherController.annotationText(for: Fixtures.cityWeather(), locale: locale),
            "25°C • Nublado"
        )
    }

    func test_conditionImage_returnsSymbolImage() {
        XCTAssertNotNil(CarPlayWeatherController.conditionImage(for: .rain))
    }

    func test_chartImage_isNotNilForWeatherWithDays() {
        XCTAssertNotNil(CarPlayWeatherController.chartImage(for: Fixtures.cityWeather()))
    }

    func test_shouldRefresh_requiresFifteenMinutes() {
        let now = Date()

        XCTAssertTrue(CarPlayWeatherController.shouldRefresh(lastFetch: nil, now: now))
        XCTAssertFalse(CarPlayWeatherController.shouldRefresh(lastFetch: now.addingTimeInterval(-14 * 60), now: now))
        XCTAssertTrue(CarPlayWeatherController.shouldRefresh(lastFetch: now.addingTimeInterval(-15 * 60), now: now))
        XCTAssertTrue(CarPlayWeatherController.shouldRefresh(lastFetch: now.addingTimeInterval(-16 * 60), now: now))
    }

    func test_shouldFetchAfterMove_requiresTwoKilometersAndOneMinute() {
        let now = Date()
        let origin = CLLocation(latitude: -22.9, longitude: -47.06)
        let near = CLLocation(latitude: -22.9, longitude: -47.05)
        let far = CLLocation(latitude: -22.9, longitude: -47.03)

        XCTAssertTrue(CarPlayWeatherController.shouldFetchAfterMove(from: nil, to: far, lastFetchTime: nil, now: now))
        XCTAssertFalse(CarPlayWeatherController.shouldFetchAfterMove(from: origin, to: near, lastFetchTime: now, now: now))
        XCTAssertTrue(CarPlayWeatherController.shouldFetchAfterMove(from: origin, to: far, lastFetchTime: now.addingTimeInterval(-61), now: now))
        XCTAssertFalse(CarPlayWeatherController.shouldFetchAfterMove(from: origin, to: far, lastFetchTime: now.addingTimeInterval(-30), now: now))
    }

    func test_refreshWeather_fetchesAndShowsAnnotationOnMap() async {
        let (controller, _, _, weatherService, mapViewController) = makeController()
        weatherService.result = .success(Fixtures.cityWeather())

        await controller.refreshWeather()

        XCTAssertEqual(weatherService.callCount, 1)
        XCTAssertEqual(weatherService.requestedLocations.first?.latitude, -22.9)
        let title = mapViewController.currentWeatherAnnotation?.title
        XCTAssertNotNil(title)
        XCTAssertTrue(title?.hasPrefix("25°C • ") ?? false)
    }

    func test_refreshWeather_showsAlertWhenInitialFetchFails() async {
        let fake = FakeInterfaceController()
        let weatherService = MockWeatherService()
        weatherService.result = .failure(WeatherError.badResponse)
        let controller = CarPlayWeatherController(
            interfaceController: fake,
            mapViewController: CarPlayMapViewController(),
            locationService: MockLocationService(),
            weatherService: weatherService
        )

        await controller.refreshWeather()

        XCTAssertEqual(fake.presentedTemplates.count, 1)
        XCTAssertTrue(fake.presentedTemplates.first is CPAlertTemplate)
    }

    func test_refreshWeather_concurrentCallsFetchOnlyOnce() async {
        let (controller, _, _, weatherService, _) = makeController()
        weatherService.shouldSuspend = true
        weatherService.result = .success(Fixtures.cityWeather())

        let first = Task { await controller.refreshWeather() }
        for _ in 0..<1_000 where weatherService.callCount == 0 {
            await Task.yield()
        }
        await controller.refreshWeather()
        XCTAssertEqual(weatherService.callCount, 1)

        weatherService.resume()
        await first.value
        XCTAssertEqual(weatherService.callCount, 1)
    }

    func test_refreshWeather_repeatedInitialFailurePresentsOneAlert() async {
        let (controller, fake, _, weatherService, _) = makeController()
        weatherService.result = .failure(WeatherError.offline)

        await controller.refreshWeather()
        await controller.refreshWeather()

        XCTAssertEqual(fake.presentedTemplates.count, 1)
    }

    func test_start_setsMapTemplateAsRoot() {
        let (controller, fake, _, _, _) = makeController()

        controller.start()
        controller.stop()

        XCTAssertEqual(fake.rootTemplates.count, 1)
        XCTAssertTrue(fake.rootTemplates.first is CPMapTemplate)
    }
}
