import SwiftUI

struct HourlyForecastView: View {
    let hours: [HourForecast]

    @Environment(WeatherSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var shown = false

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: NeuLayout.gridSpacing) {
                ForEach(Array(hours.enumerated()), id: \.element.id) { index, hour in
                    VStack(spacing: 8) {
                        Text(hour.hourLabel)
                            .font(.ubuntu(.medium, size: 13))
                            .foregroundStyle(Neu.textSecondary)
                            .lineLimit(1)
                        Image(systemName: hour.condition.symbol)
                                .symbolRenderingMode(.multicolor)
                            .font(.title3)
                            .foregroundStyle(hour.condition.conditionTint)
                            .accessibilityHidden(true)
                        Text(settings.measurementSystem.temperatureLabel(celsius: hour.temperature))
                            .font(.ubuntu(.bold, size: 15))
                            .foregroundStyle(Neu.textPrimary)
                        Text(hour.precipitationProbability.map { "\(Swift.min(Swift.max($0, 0), 100))%" } ?? "—")
                            .font(.ubuntu(.regular, size: 12))
                            .foregroundStyle(Neu.accentSmallText)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .frame(minWidth: WeatherLayoutMetrics.hourlyChipMinWidth(isAccessibilitySize: dynamicTypeSize.isAccessibilitySize))
                    .padding(.vertical, 14)
                    .neuSurface(.raised, depth: 6, intensity: 1.8)
                    .neuContrastBorder()
                    .opacity(shown || reduceMotion ? 1 : 0)
                    .offset(y: shown || reduceMotion ? 0 : 14)
                    .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.8).delay(MicroMotion.staggerDelay(index: index)), value: shown)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(hourAccessibilityLabel(hour))
                }
            }
            .padding(.horizontal, NeuLayout.pagePadding)
            .padding(.vertical, 4)
        }
        .onAppear { shown = true }
        .padding(.horizontal, -NeuLayout.pagePadding)
    }

    private func hourAccessibilityLabel(_ hour: HourForecast) -> String {
        let temperature = settings.measurementSystem.temperatureLabel(celsius: hour.temperature)
        if let probability = hour.precipitationProbability {
            return String(
                format: WeatherLocalization.string("weather.hourly.accessibility"),
                locale: WeatherSettingsStore.language.locale,
                hour.hourLabel,
                hour.condition.description,
                temperature,
                "\(Swift.min(Swift.max(probability, 0), 100))%"
            )
        }
        return String(
            format: WeatherLocalization.string("weather.hourly.accessibility.unknownRain"),
            locale: WeatherSettingsStore.language.locale,
            hour.hourLabel,
            hour.condition.description,
            temperature
        )
    }
}

struct AirQualityView: View {
    let air: AirQuality

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: NeuLayout.gridSpacing), GridItem(.flexible(), spacing: NeuLayout.gridSpacing)], spacing: NeuLayout.gridSpacing) {
            card(title: "weather.air.title",
                 value: WeatherLocalization.string(air.levelLocalizationKey),
                 detail: air.europeanAQI.map {
                     String(format: WeatherLocalization.string("weather.air.index"),
                            locale: WeatherSettingsStore.language.locale, "\($0)")
                 } ?? "—",
                 symbol: "leaf.fill")
            card(title: "weather.air.pm25",
                 value: air.pm25.map { String(format: "%.0f", $0) } ?? "—",
                 detail: air.pm25.map {
                     String(format: WeatherLocalization.string("weather.air.pm25.detail"),
                            locale: WeatherSettingsStore.language.locale, String(format: "%.0f", $0))
                 } ?? "—",
                 symbol: "wind")
        }
    }

    private func card(title: LocalizedStringKey, value: String, detail: String, symbol: String) -> some View {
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
                .font(.ubuntu(.bold, size: 22))
                .lineLimit(1)
                .frame(minHeight: 30)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
                .foregroundStyle(Neu.textPrimary)
            Text(detail)
                .font(.ubuntu(.regular, size: 12))
                .foregroundStyle(Neu.textSecondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
                .frame(minHeight: 30, alignment: .top)
        }
        .frame(maxWidth: .infinity, minHeight: NeuLayout.detailCardHeight)
        .padding(.horizontal, 12)
        .padding(.vertical, 18)
        }
        .buttonStyle(NeuPressStyle(depth: 8, intensity: NeuLayout.cardIntensity))
        .neuContrastBorder()
        .accessibilityElement(children: .combine)
        .accessibilityRemoveTraits(.isButton)
    }
}

struct SettingsView: View {
    let service: RainAlertService
    @State private var isEnabled: Bool
    @State private var isInmetEnabled: Bool
    @State private var thresholdPercent: Double
    @State private var isRequestingPermission = false
    @State private var isRequestingInmetPermission = false

    @Environment(WeatherSettings.self) private var settings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(service: RainAlertService) {
        self.service = service
        _isEnabled = State(initialValue: service.isEnabled)
        _isInmetEnabled = State(initialValue: service.isInmetEnabled)
        _thresholdPercent = State(initialValue: service.threshold * 100)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NeuLayout.sectionSpacing) {
                languageCard
                measurementCard
                appearanceCard
                rainAlertCard
                inmetAlertCard
            }
            .padding(.horizontal, NeuLayout.pagePadding)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Neu.background.ignoresSafeArea())
        .navigationTitle(WeatherLocalization.string("weather.settings.title"))
        .navigationBarTitleDisplayMode(.large)
    }

    private var languageCard: some View {
        VStack(alignment: .leading, spacing: NeuLayout.settingsCardSpacing) {
            Text("weather.settings.language")
                .font(.ubuntu(.medium, size: 15))
                .foregroundStyle(Neu.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Picker(WeatherLocalization.string("weather.settings.language"), selection: Binding(
                get: { settings.language },
                set: { settings.language = $0 }
            )) {
                ForEach(AppLanguage.allCases) { language in
                    Text(language.displayName).tag(language)
                }
            }
            .pickerStyle(.segmented)
            .frame(minHeight: 44)
        }
        .padding(NeuLayout.cardPadding)
        .neuSurface(.raised, depth: 8, intensity: NeuLayout.cardIntensity)
        .neuContrastBorder()
    }

    private var measurementCard: some View {
        VStack(alignment: .leading, spacing: NeuLayout.settingsCardSpacing) {
            Text("weather.settings.measurement")
                .font(.ubuntu(.medium, size: 15))
                .foregroundStyle(Neu.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Picker(WeatherLocalization.string("weather.settings.measurement"), selection: Binding(
                get: { settings.measurementSystem },
                set: { settings.measurementSystem = $0 }
            )) {
                Text("weather.settings.metric").tag(MeasurementSystem.metric)
                Text("weather.settings.imperial").tag(MeasurementSystem.imperial)
            }
            .pickerStyle(.segmented)
            .frame(minHeight: 44)
        }
        .padding(NeuLayout.cardPadding)
        .neuSurface(.raised, depth: 8, intensity: NeuLayout.cardIntensity)
        .neuContrastBorder()
    }

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: NeuLayout.settingsCardSpacing) {
            Text("weather.settings.appearance")
                .font(.ubuntu(.medium, size: 15))
                .foregroundStyle(Neu.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Picker(WeatherLocalization.string("weather.settings.appearance"), selection: Binding(
                get: { settings.appearance },
                set: { settings.appearance = $0 }
            )) {
                Text("weather.settings.appearance.system").tag(AppAppearance.system)
                Text("weather.settings.appearance.light").tag(AppAppearance.light)
                Text("weather.settings.appearance.dark").tag(AppAppearance.dark)
            }
            .pickerStyle(.segmented)
            .frame(minHeight: 44)
        }
        .padding(NeuLayout.cardPadding)
        .neuSurface(.raised, depth: 8, intensity: NeuLayout.cardIntensity)
        .neuContrastBorder()
    }

    private var rainAlertCard: some View {
        VStack(alignment: .leading, spacing: NeuLayout.settingsCardSpacing) {
            Toggle(isOn: $isEnabled) {
                Text("weather.rain.alert.enable")
                    .font(.ubuntu(.medium, size: 15))
                    .foregroundStyle(Neu.textPrimary)
                    .multilineTextAlignment(.leading)
            }
            .toggleStyle(NeuToggleStyle())
            .onChange(of: isEnabled) { _, enabled in
                guard !isRequestingPermission else { return }
                if enabled {
                    Task {
                        isRequestingPermission = true
                        isEnabled = await service.requestPermission()
                        isRequestingPermission = false
                    }
                } else {
                    service.isEnabled = false
                }
            }
            Text(WeatherLocalization.string("weather.settings.rain.detail"))
                .font(.ubuntu(.regular, size: 13))
                .foregroundStyle(Neu.textSecondary)
                .multilineTextAlignment(.leading)
                .lineSpacing(NeuLayout.settingsDetailLineSpacing)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            if isEnabled {
                thresholdRow
            }
        }
        .padding(NeuLayout.cardPadding)
        .neuSurface(.raised, depth: 8, intensity: NeuLayout.cardIntensity)
        .neuContrastBorder()
    }

    private var inmetAlertCard: some View {
        VStack(alignment: .leading, spacing: NeuLayout.settingsCardSpacing) {
            Toggle(isOn: $isInmetEnabled) {
                Text("weather.inmet.alert.enable")
                    .font(.ubuntu(.medium, size: 15))
                    .foregroundStyle(Neu.textPrimary)
                    .multilineTextAlignment(.leading)
            }
            .toggleStyle(NeuToggleStyle())
            .onChange(of: isInmetEnabled) { _, enabled in
                guard !isRequestingInmetPermission else { return }
                if enabled {
                    Task {
                        isRequestingInmetPermission = true
                        isInmetEnabled = await service.requestInmetPermission()
                        isRequestingInmetPermission = false
                    }
                } else {
                    service.isInmetEnabled = false
                }
            }
            Text(WeatherLocalization.string("weather.inmet.alert.detail"))
                .font(.ubuntu(.regular, size: 13))
                .foregroundStyle(Neu.textSecondary)
                .multilineTextAlignment(.leading)
                .lineSpacing(NeuLayout.settingsDetailLineSpacing)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(NeuLayout.cardPadding)
        .neuSurface(.raised, depth: 8, intensity: NeuLayout.cardIntensity)
        .neuContrastBorder()
    }

    private var thresholdRow: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Text("weather.rain.alert.threshold")
                .font(.ubuntu(.regular, size: 13))
                .foregroundStyle(Neu.textSecondary)
                .accessibilityHidden(true)
            Slider(value: $thresholdPercent, in: 30...95, step: 5) {
                Text("weather.rain.alert.threshold")
            }
            .tint(Neu.accent)
            .frame(minHeight: 44)
            .accessibilityValue("\(Int(thresholdPercent.rounded()))%")
            .onChange(of: thresholdPercent) { _, value in
                service.threshold = value / 100
            }
            Text("\(Int(thresholdPercent.rounded()))%")
                .font(.ubuntu(.bold, size: 14))
                .foregroundStyle(Neu.textPrimary)
                .frame(minWidth: 44, alignment: .trailing)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
    }
}

struct DayReadingView: View {
    let reading: DayReading

    @Environment(WeatherSettings.self) private var settings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                Image(systemName: "sun.horizon.fill")
                    .symbolRenderingMode(.multicolor)
                    .foregroundStyle(Neu.sunFill)
                    .accessibilityHidden(true)
                Text(WeatherLocalization.string("weather.reading.title").uppercased())
                    .font(.ubuntu(.bold, size: 13))
                    .tracking(1.2)
                    .foregroundStyle(Neu.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(sentence)
                .font(.ubuntu(.medium, size: dynamicTypeSize.isAccessibilitySize ? 22 : 20, relativeTo: .title3))
                .foregroundStyle(Neu.textPrimary)
                .lineSpacing(7)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, NeuLayout.cardPadding)
        .padding(.vertical, 30)
        .frame(maxWidth: .infinity, alignment: .leading)
        .neuSurface(.raised, depth: 8, intensity: NeuLayout.cardIntensity)
        .neuContrastBorder()
        .accessibilityElement(children: .contain)
    }

    private var sentence: String {
        reading.sentence(language: settings.language, system: settings.measurementSystem)
    }
}

struct InmetAlertView: View {
    let alert: InmetAlert

    private var severityColor: Color {
        switch alert.severityRank {
        case 3: Color(red: 0.85, green: 0.15, blue: 0.12)
        case 2: Color(red: 0.92, green: 0.45, blue: 0.05)
        default: Color(red: 0.85, green: 0.65, blue: 0.05)
        }
    }

    private var validity: String {
        let formatter = DateFormatter()
        formatter.locale = WeatherSettingsStore.language.locale
        formatter.timeZone = TimeZone(identifier: "America/Sao_Paulo")
        formatter.dateFormat = "dd/MM HH:mm"
        return String(format: WeatherLocalization.string("weather.inmet.until"),
                      locale: WeatherSettingsStore.language.locale,
                      formatter.string(from: alert.endsAt))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(severityColor)
                    .accessibilityHidden(true)
                Text(String(format: WeatherLocalization.string("weather.inmet.title"),
                            locale: WeatherSettingsStore.language.locale, alert.event))
                    .font(.ubuntu(.bold, size: 16))
                    .foregroundStyle(Neu.textPrimary)
            }
            VStack(alignment: .center, spacing: 6) {
                Text(alert.severity)
                    .font(.ubuntu(.bold, size: 13))
                    .foregroundStyle(severityColor)
                    .multilineTextAlignment(.center)
                Text(validity)
                    .font(.ubuntu(.bold, size: 12))
                    .foregroundStyle(severityColor)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            if let risk = alert.risks.first, !risk.isEmpty {
                Text(risk)
                    .font(.ubuntu(.regular, size: 14))
                    .foregroundStyle(Neu.textPrimary)
                    .lineSpacing(6)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let instruction = alert.instructions.first, !instruction.isEmpty {
                Text(instruction.trimmingCharacters(in: .whitespaces))
                    .font(.ubuntu(.regular, size: 13))
                    .foregroundStyle(Neu.textSecondary)
                    .lineSpacing(6)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let url = alert.sourceURL {
                Link(destination: url) {
                    Text("weather.inmet.source")
                        .font(.ubuntu(.regular, size: 11))
                        .foregroundStyle(Neu.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .multilineTextAlignment(.center)
                        .underline()
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, NeuLayout.cardPadding)
        .padding(.vertical, 28)
        .neuSurface(.raised, depth: 8, intensity: NeuLayout.cardIntensity)
        .neuContrastBorder()
        .accessibilityElement(children: .combine)
    }
}
