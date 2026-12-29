import CoreLocation
import MapKit
import SwiftUI

struct MapTarget: Equatable, Hashable {
    let latitude: Double
    let longitude: Double

    init?(latitude: Double?, longitude: Double?) {
        guard let latitude, let longitude,
              latitude.isFinite, longitude.isFinite,
              (-90...90).contains(latitude),
              (-180...180).contains(longitude) else {
            return nil
        }
        self.latitude = latitude
        self.longitude = longitude
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var region: MKCoordinateRegion {
        MKCoordinateRegion(
            center: coordinate,
            latitudinalMeters: 35_000,
            longitudinalMeters: 35_000
        )
    }
}

struct WeatherMapView: View {
    let cityName: String
    let temperature: Double
    let target: MapTarget?

    @Environment(WeatherSettings.self) private var settings

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let target {
                Map(initialPosition: .region(target.region)) {
                    Annotation(cityName, coordinate: target.coordinate) {
                        pin
                    }
                }
                .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
                .id(target)
                .frame(height: 240)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Neu.shadowDark.opacity(Neu.shadowOpacity * NeuLayout.cardIntensity), lineWidth: 3)
                        .blur(radius: 2)
                        .offset(x: 2, y: 2)
                        .mask(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Neu.shadowLight.opacity(Neu.shadowOpacity * NeuLayout.cardIntensity), lineWidth: 3)
                        .blur(radius: 2)
                        .offset(x: -2, y: -2)
                        .mask(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .padding(10)
                .neuSurface(.inset, in: AnyShape(RoundedRectangle(cornerRadius: 24, style: .continuous)), depth: 10, intensity: NeuLayout.cardIntensity)
                .neuContrastBorder(in: AnyShape(RoundedRectangle(cornerRadius: 24, style: .continuous)))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilityLabel)
            } else {
                Text("weather.map.unavailable")
                    .font(.ubuntu(.regular, size: 14))
                    .foregroundStyle(Neu.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(NeuLayout.cardPadding)
        .neuSurface(.raised, depth: 8, intensity: NeuLayout.cardIntensity)
        .neuContrastBorder()
    }

    private var pin: some View {
        VStack(spacing: 4) {
            Image(systemName: "mappin.circle.fill")
                .font(.system(size: 34))
                .symbolRenderingMode(.multicolor)
            Text("\(cityName) · \(settings.measurementSystem.temperatureLabel(celsius: temperature))")
                .font(.ubuntu(.bold, size: 13))
                .foregroundStyle(Neu.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: 220)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background { NeuSurface(style: .raised, shape: .capsule, depth: 8, intensity: NeuLayout.cardIntensity) }
        }
        .accessibilityHidden(true)
    }

    private var accessibilityLabel: String {
        String(
            format: WeatherLocalization.string("weather.map.pinAccessibility"),
            cityName,
            settings.measurementSystem.temperatureLabel(celsius: temperature)
        )
    }
}
