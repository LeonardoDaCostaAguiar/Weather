import SwiftUI

extension WeatherCondition {
    var conditionTint: Color { self == .clear ? Neu.sun : Neu.cloud }
}

struct SearchBarView: View {
    @Binding var city: String
    var onSearch: () -> Void
    var onLocation: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            TextField("weather.search.city",
                      text: $city,
                      prompt: Text("weather.search.prompt").font(.ubuntu(.regular, size: 16)).foregroundStyle(Neu.textSecondary))
                .font(.ubuntu(.regular, size: 16))
                .submitLabel(.search)
                .onSubmit(onSearch)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .foregroundStyle(Neu.textPrimary)
                .padding(.leading, 22)
                .padding(.trailing, city.isEmpty ? 22 : 48)
                .frame(minHeight: 52)
                .overlay(alignment: .trailing) {
                    if !city.isEmpty {
                        Button {
                            city = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(Neu.textSecondary)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("weather.search.clear")
                    }
                }
                .neuSurface(.inset, in: .capsule, depth: 6)

            Button(action: onLocation) {
                Image(systemName: "location.fill")
                    .font(.title3)
                    .foregroundStyle(Neu.accent)
                    .frame(width: 52, height: 52)
            }
            .buttonStyle(NeuButtonStyle(shape: .circle))
            .accessibilityLabel("weather.search.useLocation")
        }
    }
}

struct CurrentWeatherView: View {
    let cityName: String
    var placeSubtitle: String? = nil
    let current: ForecastResponse.Current

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let condition = WeatherCondition(code: current.weatherCode)

        VStack(spacing: 14) {
            Text(cityName)
                .font(.ubuntu(.bold, size: 24))
                .foregroundStyle(Neu.textPrimary)
                .multilineTextAlignment(.center)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 2)
                .minimumScaleFactor(0.75)

            if let placeSubtitle {
                Text(placeSubtitle)
                    .font(.ubuntu(.medium, size: 14))
                    .foregroundStyle(Neu.textSecondary)
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 8) {
                Image(systemName: condition.symbol)
                    .font(.system(size: dynamicTypeSize.isAccessibilitySize ? 42 : 35))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(condition.conditionTint)
                    .accessibilityHidden(true)

                Text("\(Int(current.temperature.rounded()))°C")
                    .font(.ubuntu(.bold, size: dynamicTypeSize.isAccessibilitySize ? 53 : 45, relativeTo: .largeTitle))
                    .foregroundStyle(Neu.textPrimary)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
            .frame(
                width: dynamicTypeSize.isAccessibilitySize ? 248 : 188,
                height: dynamicTypeSize.isAccessibilitySize ? 248 : 188
            )
            .neuSurface(.inset, in: .circle, depth: 6)
            .padding(dynamicTypeSize.isAccessibilitySize ? 16 : 24)
            .neuSurface(.raised, in: .circle, depth: 10)

            Text(condition.description)
                .font(.ubuntu(.medium, size: 20))
                .foregroundStyle(Neu.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct DetailCardsView: View {
    let current: ForecastResponse.Current

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 14))
            : AnyLayout(HStackLayout(spacing: 14))
        layout {
            DetailCard(symbol: "thermometer.medium", value: "\(Int(current.apparentTemperature.rounded()))°C", title: WeatherLocalization.string("weather.detail.feelsLike"))
            DetailCard(symbol: "drop.fill", value: "\(current.humidity)%", title: WeatherLocalization.string("weather.detail.humidity"))
            DetailCard(symbol: "wind", value: "\(Int(current.windSpeed.rounded())) km/h", title: WeatherLocalization.string("weather.detail.wind"))
        }
    }
}

private struct DetailCard: View {
    let symbol: String
    let value: String
    let title: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Neu.accent)
                .accessibilityHidden(true)
            Text(value)
                .font(.ubuntu(.bold, size: 20))
                .foregroundStyle(Neu.textPrimary)
                .minimumScaleFactor(0.65)
                .lineLimit(1)
            Text(title)
                .font(.ubuntu(.regular, size: 12))
                .foregroundStyle(Neu.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
        .padding(.vertical, 16)
        .neuSurface(.raised, depth: 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(value)")
    }
}

struct ForecastView: View {
    let days: [DayForecast]

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 10) {
                ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                    DayCard(day: day, isToday: index == 0)
                }
            }
        } else {
            HStack(spacing: 8) {
                ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                    DayCard(day: day, isToday: index == 0)
                }
            }
        }
    }
}

private struct DayCard: View {
    let day: DayForecast
    let isToday: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var dateLabel: String {
        let parts = day.id.split(separator: "-")
        guard parts.count == 3 else { return "" }
        return "\(parts[2])/\(parts[1])"
    }

    var body: some View {
        VStack(spacing: 8) {
            Text(isToday ? WeatherLocalization.string("weather.day.today") : String(day.weekday.prefix(3)))
                .font(.ubuntu(isToday ? .bold : .medium, size: 12))
                .foregroundStyle(isToday ? Neu.accent : Neu.textSecondary)

            Text(dateLabel)
                .font(.ubuntu(.regular, size: 11))
                .foregroundStyle(Neu.textSecondary)

            Image(systemName: day.condition.symbol)
                .font(.title3)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(day.condition.conditionTint)
                .frame(height: 28)

            Text("\(Int(day.max.rounded()))°C")
                .font(.ubuntu(.bold, size: 15))
                .foregroundStyle(Neu.textPrimary)

            Text("\(Int(day.min.rounded()))°C")
                .font(.ubuntu(.regular, size: 12))
                .foregroundStyle(Neu.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .neuSurface(.raised, depth: 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            String(format: WeatherLocalization.string("weather.accessibility.forecast"), locale: .autoupdatingCurrent,
                   isToday ? WeatherLocalization.string("weather.day.today") : day.weekday,
                   day.condition.description,
                   "\(Int(day.max.rounded()))°C", "\(Int(day.min.rounded()))°C")
        )
    }
}

struct StatusMessageView: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 36))
                .foregroundStyle(Neu.accent)
                .accessibilityHidden(true)
            Text(title)
                .font(.ubuntu(.bold, size: 18))
                .foregroundStyle(Neu.textPrimary)
            Text(message)
                .font(.ubuntu(.regular, size: 14))
                .multilineTextAlignment(.center)
                .foregroundStyle(Neu.textSecondary)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .neuSurface(.inset, depth: 6)
        .accessibilityElement(children: .combine)
    }
}

