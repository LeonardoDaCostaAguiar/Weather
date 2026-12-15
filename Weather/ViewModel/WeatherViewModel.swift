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

    private let service: WeatherServicing
    private let weatherLocationService: any WeatherLocationProviding
    private var generation = 0
    private var lastAction: Action?

    init(service: WeatherServicing? = nil,
         weatherLocationService: (any WeatherLocationProviding)? = nil) {
        self.service = service ?? WeatherService()
        self.weatherLocationService = weatherLocationService ?? WeatherLocationService()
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
                fetched = try await service.fetchWeather(at: locations[0])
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
            weather = fetched
            suggestions = []
            lastUpdatedAt = Date()
            WidgetWeatherStore.save(WidgetWeatherSnapshot(from: fetched))
            isLoading = false
        } catch is CancellationError {
            guard currentGeneration == generation else { return }
            isLoading = false
        } catch {
            guard currentGeneration == generation else { return }
            errorMessage = WeatherError.userMessage(for: error)
            isLoading = false
        }
    }
}
