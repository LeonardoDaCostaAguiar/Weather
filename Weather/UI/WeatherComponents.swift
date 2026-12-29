import SwiftUI

extension WeatherCondition {
    var conditionTint: Color { self == .clear ? Neu.sunFill : Neu.cloud }
}

struct SearchBarView: View {
    @Binding var city: String
    var onSearch: () -> Void
    var onLocation: () -> Void
    @FocusState.Binding var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 16) {
            TextField("weather.search.city",
                      text: $city,
                      prompt: Text("weather.search.prompt").font(.ubuntu(.regular, size: 16)).foregroundStyle(Neu.textSecondary))
                .font(.ubuntu(.regular, size: 16))
                .submitLabel(.search)
                .onSubmit(submitSearch)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .foregroundStyle(Neu.textPrimary)
                .focused($isFocused)
                .padding(.leading, 48)
                .padding(.trailing, city.isEmpty ? NeuLayout.cardPadding : 48)
                .frame(minHeight: 52)
                .overlay(alignment: .leading) {
                    Button(action: submitSearch) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Neu.textSecondary : Neu.accentSmallText)
                            .frame(width: 44, height: 44)
                    }
                    .disabled(city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel(WeatherLocalization.string("weather.search.button"))
                }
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
                .neuSurface(.inset, in: .capsule, depth: isFocused ? 10 : 6, intensity: isFocused ? 2.2 : 1)
                .neuContrastBorder(in: .capsule)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: isFocused)

            Button(action: onLocation) {
                Image(systemName: "location.fill")
                    .font(.title3)
                    .foregroundStyle(Neu.accent)
                    .frame(width: 52, height: 52)
            }
            .buttonStyle(NeuButtonStyle(shape: .circle))
            .neuContrastBorder(in: .circle)
            .accessibilityLabel("weather.search.useLocation")
        }
    }

    private func submitSearch() {
        isFocused = false
        onSearch()
    }
}

struct CurrentWeatherView: View {
    let cityName: String
    var placeSubtitle: String? = nil
    let current: ForecastResponse.Current
    var rainProbability: Double? = nil

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(WeatherSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var displayedTemperature: Double?
    @State private var availableWidth: CGFloat = 0

    var body: some View {
        let condition = WeatherCondition(code: current.weatherCode)
        let skyState = SkyState.select(
            condition: condition,
            isDay: current.isDay.map { $0 != 0 },
            rainProbability: rainProbability
        )

        VStack(spacing: 14) {
            Text(cityName)
                .font(.ubuntu(.bold, size: 28))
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

            let diameter = WeatherLayoutMetrics.currentCircleDiameter(
                availableWidth: availableWidth > 0 ? availableWidth : 400,
                isAccessibilitySize: dynamicTypeSize.isAccessibilitySize
            )
            VStack(alignment: .center, spacing: diameter * 0.035) {
                SkyStateView(state: skyState, fallbackSymbol: condition.symbol, fallbackTint: condition.conditionTint)
                    .scaleEffect(dynamicTypeSize.isAccessibilitySize ? 1.05 : 0.95)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .id("\(cityName)-\(skyState)")
                Text(settings.measurementSystem.temperatureLabel(celsius: displayedTemperature ?? current.temperature))
                    .font(.ubuntu(.light, size: Swift.min(47, diameter * 0.235), relativeTo: .largeTitle))
                    .foregroundStyle(Neu.textPrimary)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: diameter * 0.82, alignment: .center)
                    .contentTransition(reduceMotion ? .identity : .numericText(value: displayedTemperature ?? current.temperature))
                Text(condition.description)
                    .font(.ubuntu(.medium, size: 16))
                    .foregroundStyle(Neu.textSecondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .multilineTextAlignment(.center)
                    .frame(width: diameter, alignment: .center)
                    .padding(.horizontal, diameter * 0.14)
                    .padding(.top, diameter * 0.02)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .frame(width: diameter, height: diameter)
            .neuSurface(.inset, in: .circle, depth: 6, intensity: NeuLayout.cardIntensity)
            .padding(dynamicTypeSize.isAccessibilitySize ? 16 : 20)
            .neuSurface(.raised, in: .circle, depth: 6, intensity: NeuLayout.cardIntensity)
            .neuContrastBorder(in: .circle)
        }
        .frame(maxWidth: .infinity)
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { availableWidth = proxy.size.width }
                    .onChange(of: proxy.size.width) { _, width in availableWidth = width }
            }
        }
        .accessibilityElement(children: .combine)
        .onAppear { animateTemperature() }
        .onChange(of: current.temperature) { _, _ in animateTemperature() }
        .onChange(of: cityName) { _, _ in animateTemperature() }
    }

    private func animateTemperature() {
        guard !reduceMotion else {
            displayedTemperature = current.temperature
            return
        }
        displayedTemperature = MicroMotion.countUpStart(target: current.temperature, span: 8)
        withAnimation(.spring(response: 0.9, dampingFraction: 0.85)) {
            displayedTemperature = current.temperature
        }
    }
}

struct DetailCardsView: View {
    let current: ForecastResponse.Current
    var airQuality: AirQuality? = nil

    @Environment(WeatherSettings.self) private var settings

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: NeuLayout.gridSpacing), GridItem(.flexible(), spacing: NeuLayout.gridSpacing)], spacing: NeuLayout.gridSpacing) {
            DetailCard(symbol: "thermometer.medium", value: settings.measurementSystem.temperatureLabel(celsius: current.apparentTemperature), title: WeatherLocalization.string("weather.detail.feelsLike"))
            DetailCard(symbol: "drop.fill", value: "\(current.humidity)%", title: WeatherLocalization.string("weather.detail.humidity"), detail: DewPointFeel.localizationKey(dewPointCelsius: current.dewPoint).map { WeatherLocalization.string($0) })
            DetailCard(symbol: "wind", value: settings.measurementSystem.windLabel(kilometersPerHour: current.windSpeed), title: WeatherLocalization.string("weather.detail.wind"), detail: current.windGusts.map {
                String(format: WeatherLocalization.string("weather.detail.wind.gusts"),
                       locale: WeatherSettingsStore.language.locale,
                       settings.measurementSystem.windLabel(kilometersPerHour: $0))
            })
            DetailCard(symbol: "sun.max.fill",
                       value: airQuality?.uvIndexMax.map {
                           "\(WeatherLocalization.string(airQuality?.uvLevelLocalizationKey ?? "weather.uv.level.low")) · \(String(format: "%.0f", $0))"
                       } ?? "—",
                       title: WeatherLocalization.string("weather.uv.title"),
                       detail: airQuality?.uvIndexMax == nil ? nil : airQuality.map { WeatherLocalization.string($0.uvAdviceLocalizationKey) })
        }
    }
}

private struct DetailCard: View {
    let symbol: String
    let value: String
    let title: String
    var detail: String? = nil

    var body: some View {
        Button {} label: {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 26))
                .foregroundStyle(Neu.accent)
                .accessibilityHidden(true)
            Text(title)
                .font(.ubuntu(.medium, size: 13))
                .foregroundStyle(Neu.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(minHeight: 32, alignment: .top)
            Text(value)
                .font(.ubuntu(.bold, size: 24))
                .foregroundStyle(Neu.textPrimary)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.65)
                .lineLimit(1)
                .frame(minHeight: 30)
            Text(detail ?? " ")
                .font(.ubuntu(.regular, size: 12))
                .foregroundStyle(Neu.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(minHeight: 30, alignment: .top)
        }
        .frame(maxWidth: .infinity, minHeight: NeuLayout.detailCardHeight)
        .padding(.horizontal, 12)
        .padding(.vertical, 18)
        }
        .buttonStyle(NeuPressStyle(depth: 8, intensity: NeuLayout.cardIntensity))
        .neuContrastBorder()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(detail.map { "\(title): \(value), \($0)" } ?? "\(title): \(value)")
        .accessibilityRemoveTraits(.isButton)
    }
}

struct ForecastView: View {
    let days: [DayForecast]

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: NeuLayout.dayCardSpacing) {
                    ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                        DayCard(day: day, isToday: index == 0)
                            .frame(width: 104)
                    }
                }
                .padding(.horizontal, NeuLayout.pagePadding)
                .padding(.vertical, 4)
            }
            .padding(.horizontal, -NeuLayout.pagePadding)
        } else {
            HStack(alignment: .center, spacing: NeuLayout.dayCardSpacing) {
                ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                    DayCard(day: day, isToday: index == 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}

private struct DayCard: View {
    let day: DayForecast
    let isToday: Bool

    @Environment(WeatherSettings.self) private var settings

    private var rainLabel: String {
        day.precipitationProbability.map { "\(Swift.min(Swift.max($0, 0), 100))%" } ?? "—"
    }

    private var rainMillimetersLabel: String {
        day.precipitationMillimeters.map {
            settings.measurementSystem.rainLabel(millimeters: $0, locale: WeatherSettingsStore.language.locale)
        } ?? "—"
    }

    private var uvLabel: String {
        day.uvIndexMax.map { "UV \(Int($0.rounded()))" } ?? "UV —"
    }

    var body: some View {
        Button {} label: {
        VStack(alignment: .center, spacing: 7) {
            Text(isToday ? WeatherLocalization.string("weather.day.today") : String(day.weekday.prefix(3)))
                .font(.ubuntu(.bold, size: 13))
                .foregroundStyle(isToday ? Neu.accentSmallText : Neu.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
            Image(systemName: day.condition.symbol)
                .font(.system(size: 22, weight: .medium))
                .symbolRenderingMode(.multicolor)
                .foregroundStyle(day.condition.conditionTint)
                .frame(height: 26)
                .accessibilityHidden(true)
            Text(settings.measurementSystem.temperatureLabel(celsius: day.max, includeUnit: false))
                .font(.ubuntu(.bold, size: 17))
                .foregroundStyle(Neu.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
            Text(settings.measurementSystem.temperatureLabel(celsius: day.min, includeUnit: false))
                .font(.ubuntu(.regular, size: 14))
                .foregroundStyle(Neu.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
            Text(rainLabel)
                .font(.ubuntu(.bold, size: 13))
                .foregroundStyle(Neu.accentSmallText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
            Text(rainMillimetersLabel)
                .font(.ubuntu(.regular, size: 12))
                .foregroundStyle(Neu.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .multilineTextAlignment(.center)
            Text(uvLabel)
                .font(.ubuntu(.regular, size: 12))
                .foregroundStyle(Neu.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .frame(minHeight: NeuLayout.dayCardAppHeight, alignment: .center)
        }
        .buttonStyle(NeuPressStyle(shape: .dayCard, depth: NeuLayout.dayCardDepth, intensity: NeuLayout.dayCardIntensity))
        .neuContrastBorder(in: .dayCard)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            String(format: WeatherLocalization.string("weather.accessibility.forecast"), locale: WeatherSettingsStore.language.locale,
                   isToday ? WeatherLocalization.string("weather.day.today") : day.weekday,
                   day.condition.description,
                   settings.measurementSystem.temperatureLabel(celsius: day.max), settings.measurementSystem.temperatureLabel(celsius: day.min),
                   rainLabel, rainMillimetersLabel, uvLabel)
        )
        .accessibilityRemoveTraits(.isButton)
    }
}

struct StatusMessageView: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 36))
                .foregroundStyle(Neu.accent)
                .accessibilityHidden(true)
            Text(title)
                .font(.ubuntu(.bold, size: 18))
                .foregroundStyle(Neu.textPrimary)
            Text(message)
                .font(.ubuntu(.regular, size: 14))
                .multilineTextAlignment(.leading)
                .foregroundStyle(Neu.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(NeuLayout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .neuSurface(.inset, depth: 6)
        .neuContrastBorder()
        .accessibilityElement(children: .combine)
    }
}

