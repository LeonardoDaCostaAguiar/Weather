import SwiftUI
import MapKit

struct MapTarget: Equatable, Hashable {
    let name: String
    let latitude: Double
    let longitude: Double
    let temperature: Double

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

extension CityWeather {
    var mapTarget: MapTarget? {
        guard let latitude, let longitude else { return nil }
        return MapTarget(name: cityName, latitude: latitude, longitude: longitude, temperature: current.temperature)
    }
}

struct WeatherMapView: View {
    let target: MapTarget

    private let frameInset: CGFloat = 12
    private let mapHeight: CGFloat = 240
    private let outerRadius: CGFloat = 30
    private let innerRadius: CGFloat = 18

    var body: some View {
        Map(initialPosition: .region(MKCoordinateRegion(
            center: target.coordinate,
            latitudinalMeters: 35_000,
            longitudinalMeters: 35_000
        )), interactionModes: []) {
            Annotation(target.name, coordinate: target.coordinate, anchor: .bottom) {
                MapPin(temperature: target.temperature, name: target.name)
            }
        }
        .id(target)
        .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
        .frame(height: mapHeight)
        .clipShape(RoundedRectangle(cornerRadius: innerRadius, style: .continuous))
        .overlay { InsetShadow(cornerRadius: innerRadius, depth: 8).allowsHitTesting(false) }
        .padding(frameInset)
        .neuSurface(.raised, in: AnyShape(RoundedRectangle(cornerRadius: outerRadius, style: .continuous)), depth: 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(format: WeatherLocalization.string("weather.map.accessibility"), target.name))
    }
}

private struct MapPin: View {
    let temperature: Double
    let name: String

    var body: some View {
        VStack(spacing: 6) {
            VStack(spacing: 2) {
                Text("\(Int(temperature.rounded()))°C")
                    .font(.ubuntu(.bold, size: 18))
                    .foregroundStyle(Neu.textPrimary)

                Text(name)
                    .font(.ubuntu(.medium, size: 11))
                    .foregroundStyle(Neu.textSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: 190)
            .neuSurface(.raised, in: .card, depth: 4)

            Circle()
                .fill(Neu.accent)
                .frame(width: 10, height: 10)
                .padding(4)
                .neuSurface(.raised, in: .circle, depth: 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(format: WeatherLocalization.string("weather.map.pinAccessibility"), name, Int(temperature.rounded())))
    }
}

private struct InsetShadow: View {
    let cornerRadius: CGFloat
    var depth: CGFloat = 8

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            edge(shape, color: Neu.shadowDark, direction: 1)
            edge(shape, color: Neu.shadowLight, direction: -1)
        }
        .allowsHitTesting(false)
    }

    private func edge(_ shape: RoundedRectangle, color: Color, direction: CGFloat) -> some View {
        shape
            .stroke(color, lineWidth: depth)
            .blur(radius: depth * 0.6)
            .offset(x: direction * depth * 0.6, y: direction * depth * 0.6)
            .mask(shape)
    }
}


private struct MapAccessibilityLabel: ViewModifier {
    let isReady: Bool
    let name: String

    func body(content: Content) -> some View {
        if isReady {
            content.accessibilityLabel(String(format: WeatherLocalization.string("weather.map.accessibility"), name))
        } else {
            content
        }
    }
}
