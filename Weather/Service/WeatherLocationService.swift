import CoreLocation
import Foundation
import MapKit

enum LocationError: LocalizedError {
    case denied
    case timedOut
    case unavailable

    var errorDescription: String? {
        switch self {
        case .denied:
            WeatherLocalization.string("weather.error.locationPermission")
        case .timedOut:
            WeatherLocalization.string("weather.error.locationTimedOut")
        case .unavailable:
            WeatherLocalization.string("weather.error.locationUnavailable")
        }
    }
}

@MainActor
final class WeatherLocationService: NSObject, CLLocationManagerDelegate {

    private let manager = CLLocationManager()
    private var authContinuation: CheckedContinuation<CLAuthorizationStatus, Never>?
    private var authRequestID: UUID?
    private var locationContinuation: CheckedContinuation<CLLocation, Error>?
    private var locationRequestID: UUID?
    private var inFlight: Task<CLLocation, Error>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func currentLocation() async throws -> CLLocation {
        if let inFlight {
            return try await inFlight.value
        }
        let task = Task { @MainActor [weak self] in
            guard let self else { throw LocationError.unavailable }
            return try await self.requestCurrentLocation()
        }
        inFlight = task
        defer { inFlight = nil }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    func cityName(for location: CLLocation) async -> String? {
        if #available(iOS 26, *) {
            guard let request = MKReverseGeocodingRequest(location: location) else { return nil }
            let mapItems = try? await request.mapItems
            return mapItems?.first?.addressRepresentations?.cityName
        }
        let geocoder = CLGeocoder()
        let locale = WeatherSettingsStore.language.locale
        let placemarks = try? await geocoder.reverseGeocodeLocation(location, preferredLocale: locale)
        return placemarks?.first?.locality
    }

    private func requestCurrentLocation() async throws -> CLLocation {
        try await ensureAuthorization()
        let requestID = UUID()
        locationRequestID = requestID

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                locationContinuation = continuation
                manager.requestLocation()
                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .seconds(15))
                    guard let self, self.locationRequestID == requestID else { return }
                    self.finishLocation(with: .failure(LocationError.timedOut))
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                guard let self, self.locationRequestID == requestID else { return }
                self.finishLocation(with: .failure(CancellationError()))
            }
        }
    }

    nonisolated static let authorizationTimeoutSeconds: TimeInterval = 60
    nonisolated static let maximumFixAgeSeconds: TimeInterval = 300
    nonisolated static let maximumHorizontalAccuracyMeters: CLLocationAccuracy = 5_000

    nonisolated static func isAcceptable(_ location: CLLocation, now: Date = Date()) -> Bool {
        let age = now.timeIntervalSince(location.timestamp)
        return age >= -60
            && age <= maximumFixAgeSeconds
            && location.horizontalAccuracy >= 0
            && location.horizontalAccuracy <= maximumHorizontalAccuracyMeters
            && CLLocationCoordinate2DIsValid(location.coordinate)
    }

    private func ensureAuthorization() async throws {
        var status = manager.authorizationStatus

        if status == .notDetermined {
            let requestID = UUID()
            authRequestID = requestID
            status = await withTaskCancellationHandler {
                await withCheckedContinuation { continuation in
                    authContinuation = continuation
                    manager.requestWhenInUseAuthorization()
                    Task { @MainActor [weak self] in
                        try? await Task.sleep(for: .seconds(Self.authorizationTimeoutSeconds))
                        guard let self, self.authRequestID == requestID else { return }
                        let current = self.manager.authorizationStatus
                        self.finishAuthorization(with: current == .notDetermined ? .denied : current)
                    }
                }
            } onCancel: {
                Task { @MainActor [weak self] in
                    guard let self, self.authRequestID == requestID else { return }
                    self.finishAuthorization(with: .denied)
                }
            }
            try Task.checkCancellation()
        }

        guard status == .authorizedWhenInUse || status == .authorizedAlways else {
            throw LocationError.denied
        }
    }

    private func finishAuthorization(with status: CLAuthorizationStatus) {
        guard let continuation = authContinuation else { return }
        authContinuation = nil
        authRequestID = nil
        continuation.resume(returning: status)
    }

    private func finishLocation(with result: Result<CLLocation, Error>) {
        guard let continuation = locationContinuation else { return }
        locationContinuation = nil
        locationRequestID = nil
        continuation.resume(with: result)
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard status != .notDetermined else { return }
            self?.finishAuthorization(with: status)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.reversed().first(where: { Self.isAcceptable($0) }) else { return }
        Task { @MainActor [weak self] in
            self?.finishLocation(with: .success(location))
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if let locationError = error as? CLError, locationError.code == .locationUnknown {
            return
        }
        Task { @MainActor [weak self] in
            if let locationError = error as? CLError, locationError.code == .denied {
                self?.finishLocation(with: .failure(LocationError.denied))
            } else {
                self?.finishLocation(with: .failure(LocationError.unavailable))
            }
        }
    }
}

@MainActor
protocol WeatherLocationProviding {
    func currentLocation() async throws -> CLLocation
    func cityName(for location: CLLocation) async -> String?
}

extension WeatherLocationService: WeatherLocationProviding {}
