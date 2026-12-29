import Foundation
import Observation
import CoreLocation

@MainActor
@Observable
final class WeatherViewModel {

    enum Action {
        case city(String)
        case location(Location)
        case currentLocation
    }

    var city = ""
    private(set) var weather: CityWeather?
    private(set) var errorMessage: String?
    private(set) var isLoading = false
    private(set) var lastUpdatedAt: Date?
    private(set) var suggestions: [Location] = []
    let rainAlerts: RainAlertService

    private let service: WeatherServicing
    private let weatherLocationService: any WeatherLocationProviding
    private let snapshotSaver: @MainActor (WidgetWeatherSnapshot) -> Void
    private var generation = 0
    private var lastAction: Action?

    init(service: WeatherServicing? = nil,
         weatherLocationService: (any WeatherLocationProviding)? = nil,
         rainAlerts: RainAlertService? = nil,
         snapshotSaver: @escaping @MainActor (WidgetWeatherSnapshot) -> Void = { WidgetWeatherStore.save($0) }) {
        self.service = service ?? WeatherService()
        self.weatherLocationService = weatherLocationService ?? WeatherLocationService()
        self.rainAlerts = rainAlerts ?? RainAlertService()
        self.snapshotSaver = snapshotSaver
    }

    func search() async {
        let trimmed = city.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = WeatherLocalization.string("weather.error.emptyCity")
            return
        }
        await perform(.city(trimmed))
    }

    func selectSuggestion(_ location: Location) async {
        suggestions = []
        city = location.name
        await perform(.location(location))
    }

    func searchByCurrentLocation() async {
        await perform(.currentLocation)
    }

    func retry() async {
        guard let lastAction else {
            await searchByCurrentLocation()
            return
        }
        await perform(lastAction)
    }

    private func perform(_ action: Action) async {
        generation += 1
        let currentGeneration = generation
        lastAction = action
        isLoading = true
        errorMessage = nil

        do {
            let fetched: CityWeather
            switch action {
            case .city(let name):
                let locations = try await service.searchLocations(named: name)
                guard currentGeneration == generation else { return }
                if locations.count > 1 {
                    suggestions = locations
                    isLoading = false
                    return
                }
                guard let firstLocation = locations.first else { throw WeatherError.cityNotFound }
                fetched = try await service.fetchWeather(at: firstLocation)
            case .location(let location):
                fetched = try await service.fetchWeather(at: location)
            case .currentLocation:
                let userLocation = try await weatherLocationService.currentLocation()
                let name = await weatherLocationService.cityName(for: userLocation)
                    ?? WeatherLocalization.string("weather.location.current")
                let place = Location(
                    name: name,
                    latitude: userLocation.coordinate.latitude,
                    longitude: userLocation.coordinate.longitude,
                    country: nil
                )
                fetched = try await service.fetchWeather(at: place)
                guard currentGeneration == generation else { return }
                city = name
            }
            guard currentGeneration == generation else { return }
            let previousWeather = weather
            weather = fetched
            suggestions = []
            lastUpdatedAt = Date()
            snapshotSaver(WidgetWeatherSnapshot(from: fetched))
            isLoading = false
            await attachRainConfidence(to: fetched, generation: currentGeneration, previousWeather: previousWeather)
        } catch is CancellationError {
            guard currentGeneration == generation else { return }
            isLoading = false
        } catch {
            guard currentGeneration == generation else { return }
            errorMessage = WeatherError.userMessage(for: error)
            isLoading = false
        }
    }

    private func attachRainConfidence(to fetched: CityWeather, generation currentGeneration: Int, previousWeather: CityWeather?) async {
        guard let latitude = fetched.latitude, let longitude = fetched.longitude else { return }
        let place = Location(name: fetched.cityName, latitude: latitude, longitude: longitude, country: fetched.country, admin1: fetched.region)
        let confidence = try? await service.fetchRainConfidence(at: place)
        guard isCurrent(fetched, generation: currentGeneration) else { return }
        var updated = fetched
        if let confidence {
            updated.rainConfidence = confidence
            weather = updated
            snapshotSaver(WidgetWeatherSnapshot(from: updated))
            await rainAlerts.scheduleAlerts(for: confidence, cityName: fetched.cityName)
        } else if let previousWeather,
                  let previousLatitude = previousWeather.latitude,
                  let previousLongitude = previousWeather.longitude,
                  RainConfidenceCache.key(latitude: previousLatitude, longitude: previousLongitude)
                    == RainConfidenceCache.key(latitude: latitude, longitude: longitude),
                  let previousConfidence = previousWeather.rainConfidence,
                  previousConfidence.hasLivePeriod() {
            updated.rainConfidence = previousConfidence
            weather = updated
            snapshotSaver(WidgetWeatherSnapshot(from: updated))
        }
        await attachAirQuality(to: updated, generation: currentGeneration)
        await attachInmetAlerts(to: updated, generation: currentGeneration)
    }

    private func isCurrent(_ fetched: CityWeather, generation currentGeneration: Int) -> Bool {
        guard currentGeneration == generation, let weather, weather.cityName == fetched.cityName else {
            return false
        }
        guard let weatherLatitude = weather.latitude, let weatherLongitude = weather.longitude,
              let fetchedLatitude = fetched.latitude, let fetchedLongitude = fetched.longitude else {
            return true
        }
        return RainConfidenceCache.key(latitude: weatherLatitude, longitude: weatherLongitude)
            == RainConfidenceCache.key(latitude: fetchedLatitude, longitude: fetchedLongitude)
    }

    private func attachAirQuality(to fetched: CityWeather, generation currentGeneration: Int) async {
        guard let latitude = fetched.latitude, let longitude = fetched.longitude else { return }
        let place = Location(name: fetched.cityName, latitude: latitude, longitude: longitude, country: fetched.country, admin1: fetched.region)
        var air = try? await service.fetchAirQuality(at: place)
        guard isCurrent(fetched, generation: currentGeneration) else { return }
        if air == nil, fetched.uvIndexMax == nil { return }
        air?.uvIndexMax = fetched.uvIndexMax
        var updated = weather ?? fetched
        updated.airQuality = air ?? AirQuality(europeanAQI: nil, pm25: nil, uvIndexMax: fetched.uvIndexMax)
        weather = updated
    }

    private func attachInmetAlerts(to fetched: CityWeather, generation currentGeneration: Int) async {
        guard let latitude = fetched.latitude, let longitude = fetched.longitude,
              InmetAlerts.isInBrazil(latitude: latitude, longitude: longitude) else { return }
        let place = Location(name: fetched.cityName, latitude: latitude, longitude: longitude, country: fetched.country, admin1: fetched.region)
        guard let alerts = try? await service.fetchInmetAlerts(at: place),
              isCurrent(fetched, generation: currentGeneration) else { return }
        var updated = weather ?? fetched
        updated.inmetAlerts = alerts
        weather = updated
        await rainAlerts.notifyInmetAlerts(alerts, cityName: fetched.cityName)
    }
}
