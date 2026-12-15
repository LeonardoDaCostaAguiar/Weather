import CarPlay
import CoreLocation
import UIKit

protocol CarPlayInterfaceControlling: AnyObject {
    func setRootTemplate(_ rootTemplate: CPTemplate, animated: Bool, completion: ((Bool, Error?) -> Void)?)
    func pushTemplate(_ templateToPush: CPTemplate, animated: Bool, completion: ((Bool, Error?) -> Void)?)
    func presentTemplate(_ templateToPresent: CPTemplate, animated: Bool, completion: ((Bool, Error?) -> Void)?)
}

@MainActor
final class CarPlayInterfaceControllerAdapter: CarPlayInterfaceControlling {
    private let controller: CPInterfaceController

    init(_ controller: CPInterfaceController) {
        self.controller = controller
    }

    func setRootTemplate(_ rootTemplate: CPTemplate, animated: Bool, completion: ((Bool, Error?) -> Void)?) {
        controller.setRootTemplate(rootTemplate, animated: animated, completion: completion)
    }

    func pushTemplate(_ templateToPush: CPTemplate, animated: Bool, completion: ((Bool, Error?) -> Void)?) {
        controller.pushTemplate(templateToPush, animated: animated, completion: completion)
    }

    func presentTemplate(_ templateToPresent: CPTemplate, animated: Bool, completion: ((Bool, Error?) -> Void)?) {
        controller.presentTemplate(templateToPresent, animated: animated, completion: completion)
    }
}

@MainActor
final class CarPlayWeatherController: NSObject, CPMapTemplateDelegate, CarPlayMapViewControllerDelegate {

    static let refreshInterval: TimeInterval = 15 * 60
    static let movementThresholdMeters: CLLocationDistance = 2_000
    static let minimumMovementFetchInterval: TimeInterval = 60

    private let interfaceController: CarPlayInterfaceControlling
    private let mapViewController: CarPlayMapViewController
    private let locationService: WeatherLocationProviding
    private let weatherService: WeatherServicing
    private let mapTemplate = CPMapTemplate()

    private var refreshTimer: Timer?
    private var refreshTask: Task<Void, Never>?
    private var isRefreshing = false
    private var lastFetchLocation: CLLocation?
    private var lastFetchTime: Date?
    private var lastAttemptTime: Date?
    private var lastWeather: CityWeather?
    private var didPresentInitialError = false

    init(
        interfaceController: CarPlayInterfaceControlling,
        mapViewController: CarPlayMapViewController,
        locationService: (any WeatherLocationProviding)? = nil,
        weatherService: (any WeatherServicing)? = nil
    ) {
        self.interfaceController = interfaceController
        self.mapViewController = mapViewController
        self.locationService = locationService ?? WeatherLocationService()
        self.weatherService = weatherService ?? WeatherService()
        super.init()
        mapViewController.delegate = self
        mapTemplate.mapDelegate = self
    }

    func start() {
        let forecastButton = CPMapButton { [weak self] _ in
            self?.showForecast()
        }
        forecastButton.image = Self.systemImage("list.bullet")

        let chartButton = CPMapButton { [weak self] _ in
            self?.showChart()
        }
        chartButton.image = Self.systemImage("chart.xyaxis.line")

        let refreshButton = CPMapButton { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.refreshWeather()
            }
        }
        refreshButton.image = Self.systemImage("arrow.clockwise")

        let recenterButton = CPMapButton { [weak self] _ in
            self?.mapViewController.recenter()
        }
        recenterButton.image = Self.systemImage("location.fill")

        mapTemplate.mapButtons = [forecastButton, chartButton, refreshButton, recenterButton]
        interfaceController.setRootTemplate(mapTemplate, animated: true, completion: nil)
        refreshTask = Task { @MainActor [weak self] in
            await self?.refreshWeather()
        }
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: Self.refreshInterval, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                await self.refreshWeather()
            }
        }
    }

    func stop() {
        refreshTimer?.invalidate()
        refreshTimer = nil
        refreshTask?.cancel()
        refreshTask = nil
    }

    func refreshWeather() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        lastAttemptTime = Date()
        defer { isRefreshing = false }

        do {
            let location = try await locationService.currentLocation()
            try Task.checkCancellation()
            let name = await locationService.cityName(for: location)
                ?? WeatherLocalization.string("weather.location.current")
            let place = Location(
                name: name,
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude,
                country: nil
            )
            let weather = try await weatherService.fetchWeather(at: place)
            try Task.checkCancellation()
            lastWeather = weather
            lastFetchLocation = location
            lastFetchTime = Date()
            didPresentInitialError = false
            mapViewController.showWeather(
                text: Self.annotationText(for: weather),
                subtitle: weather.cityName,
                at: location.coordinate
            )
        } catch is CancellationError {
            return
        } catch {
            if lastWeather == nil && !didPresentInitialError {
                didPresentInitialError = true
                presentErrorAlert(error)
            }
        }
    }

    func carPlayMapViewController(_ controller: CarPlayMapViewController, didUpdateUserLocation location: CLLocation) {
        guard Self.shouldFetchAfterMove(
            from: lastFetchLocation,
            to: location,
            lastFetchTime: lastAttemptTime ?? lastFetchTime,
            now: Date()
        ) else { return }
        Task { await refreshWeather() }
    }

    func mapTemplateDidBeginPanGesture(_ mapTemplate: CPMapTemplate) {
        mapViewController.stopFollowing()
    }

    static func dayLabel(for day: DayForecast, index: Int, locale: Locale? = nil) -> String {
        index == 0 ? WeatherLocalization.string("weather.day.today", locale: locale) : String(day.weekday.prefix(3))
    }

    static func forecastDetail(for day: DayForecast) -> String {
        "\(Int(day.max.rounded()))°C / \(Int(day.min.rounded()))°C"
    }

    static func annotationText(for weather: CityWeather, locale: Locale? = nil) -> String {
        let condition = WeatherLocalization.string(
            WeatherCondition(code: weather.current.weatherCode).localizationKey,
            locale: locale
        )
        return "\(Int(weather.current.temperature.rounded()))°C • \(condition)"
    }

    static func conditionImage(for condition: WeatherCondition) -> UIImage? {
        UIImage(systemName: condition.symbol)?.withTintColor(condition == .clear ? .systemOrange : .systemBlue, renderingMode: .alwaysOriginal)
    }

    static func shouldRefresh(lastFetch: Date?, now: Date) -> Bool {
        guard let lastFetch else { return true }
        return now.timeIntervalSince(lastFetch) >= refreshInterval
    }

    static func shouldFetchAfterMove(
        from lastLocation: CLLocation?,
        to location: CLLocation,
        lastFetchTime: Date?,
        now: Date
    ) -> Bool {
        guard let lastLocation else { return true }
        guard location.distance(from: lastLocation) >= movementThresholdMeters else { return false }
        guard let lastFetchTime else { return true }
        return now.timeIntervalSince(lastFetchTime) >= minimumMovementFetchInterval
    }

    static func chartImage(for weather: CityWeather) -> UIImage? {
        TemperatureChartImageRenderer.image(for: weather.days)
    }

    private static func systemImage(_ name: String) -> UIImage {
        UIImage(systemName: name) ?? UIImage()
    }

    private func showForecast() {
        guard let weather = lastWeather else {
            presentLoadingAlert()
            return
        }
        let items = weather.days.enumerated().map { index, day in
            let item = CPListItem(
                text: Self.dayLabel(for: day, index: index),
                detailText: "\(WeatherLocalization.string(day.condition.localizationKey)) • \(Self.forecastDetail(for: day))",
                image: Self.conditionImage(for: day.condition),
                accessoryImage: nil,
                accessoryType: .disclosureIndicator
            )
            item.handler = { [weak self] _, completion in
                self?.showDayDetail(day: day, index: index)
                completion()
            }
            return item
        }
        let template = CPListTemplate(
            title: WeatherLocalization.string("weather.carplay.forecast"),
            sections: [CPListSection(items: items)]
        )
        interfaceController.pushTemplate(template, animated: true, completion: nil)
    }

    private func showChart() {
        guard let weather = lastWeather else {
            presentLoadingAlert()
            return
        }
        let items = weather.days.enumerated().map { index, day in
            CPListItem(
                text: Self.dayLabel(for: day, index: index),
                detailText: "\(WeatherLocalization.string(day.condition.localizationKey)) • \(Self.forecastDetail(for: day))",
                image: Self.conditionImage(for: day.condition),
                accessoryImage: nil,
                accessoryType: .none
            )
        }
        let template = CPListTemplate(
            title: WeatherLocalization.string("weather.chart.title"),
            sections: [CPListSection(items: items)]
        )
        interfaceController.pushTemplate(template, animated: true, completion: nil)
    }

    private func showDayDetail(day: DayForecast, index: Int) {
        let city = lastWeather?.cityName ?? ""
        let template = CPInformationTemplate(
            title: city.isEmpty ? Self.dayLabel(for: day, index: index) : "\(city) • \(Self.dayLabel(for: day, index: index))",
            layout: .leading,
            items: [
                CPInformationItem(
                    title: TemperatureChartData.highSeries,
                    detail: "\(Int(day.max.rounded()))°C"
                ),
                CPInformationItem(
                    title: TemperatureChartData.lowSeries,
                    detail: "\(Int(day.min.rounded()))°C"
                ),
                CPInformationItem(
                    title: WeatherLocalization.string("weather.carplay.condition"),
                    detail: WeatherLocalization.string(day.condition.localizationKey)
                )
            ],
            actions: []
        )
        interfaceController.pushTemplate(template, animated: true, completion: nil)
    }

    private func presentLoadingAlert() {
        let ok = CPAlertAction(
            title: WeatherLocalization.string("weather.carplay.ok"),
            style: .default
        ) { _ in }
        let alert = CPAlertTemplate(
            titleVariants: [WeatherLocalization.string("weather.loading")],
            actions: [ok]
        )
        interfaceController.presentTemplate(alert, animated: true, completion: nil)
    }

    private func presentErrorAlert(_ error: Error) {
        let retry = CPAlertAction(
            title: WeatherLocalization.string("weather.carplay.retry"),
            style: .default
        ) { [weak self] _ in
            self?.didPresentInitialError = false
            Task { @MainActor [weak self] in
                await self?.refreshWeather()
            }
        }
        let cancel = CPAlertAction(
            title: WeatherLocalization.string("weather.carplay.cancel"),
            style: .cancel
        ) { _ in }
        let alert = CPAlertTemplate(
            titleVariants: [WeatherError.userMessage(for: error)],
            actions: [retry, cancel]
        )
        interfaceController.presentTemplate(alert, animated: true, completion: nil)
    }
}
