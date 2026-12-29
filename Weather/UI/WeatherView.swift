import SwiftUI

struct WeatherView: View {
    @State private var viewModel = WeatherViewModel()
    @State private var settings = WeatherSettings()
    @State private var gearTurns = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        NavigationStack {
            ZStack {
                Neu.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: NeuLayout.sectionSpacing) {
                        SearchBarView(
                            city: $viewModel.city,
                            onSearch: { Task { await viewModel.search() } },
                            onLocation: { Task { await viewModel.searchByCurrentLocation() } },
                            isFocused: $isSearchFocused
                        )
                        if !viewModel.suggestions.isEmpty {
                            SuggestionsView(suggestions: viewModel.suggestions) { location in
                                isSearchFocused = false
                                Task { await viewModel.selectSuggestion(location) }
                            }
                        }
                        content
                    }
                    .padding(.horizontal, NeuLayout.pagePadding)
                    .padding(.vertical, 16)
                }
                .refreshable { await viewModel.retry() }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("Weather")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        SettingsView(service: viewModel.rainAlerts)
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .rotationEffect(.degrees(gearTurns))
                    }
                    .simultaneousGesture(TapGesture().onEnded {
                        guard !reduceMotion else { return }
                        withAnimation(.spring(response: 0.55, dampingFraction: 0.7)) { gearTurns += 90 }
                    })
                    .accessibilityLabel(WeatherLocalization.string("weather.settings.open"))
                }
            }
            .task { await viewModel.searchByCurrentLocation() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background, viewModel.rainAlerts.isInmetEnabled {
                    RainAlertService.scheduleInmetBackgroundRefresh()
                }
                guard phase == .active,
                      !viewModel.isLoading,
                      WeatherLayoutMetrics.shouldRefreshOnForeground(updatedAt: viewModel.lastUpdatedAt, now: Date()) else { return }
                Task { await viewModel.retry() }
            }
        }
        .environment(settings)
        .environment(\.locale, settings.language.locale)
        .preferredColorScheme(settings.appearance.colorScheme)
    }

    @ViewBuilder
    private var content: some View {
        if let weather = viewModel.weather {
            VStack(spacing: 20) {
                if viewModel.isLoading {
                    RefreshSpinView()
                }
                if let errorMessage = viewModel.errorMessage {
                    ErrorBannerView(message: errorMessage) {
                        Task { await viewModel.retry() }
                    }
                }
                WeatherContentView(weather: weather, updatedAt: viewModel.lastUpdatedAt)
            }
        } else if viewModel.isLoading {
            ProgressView(WeatherLocalization.string("weather.loading"))
                .tint(Neu.accent)
                .foregroundStyle(Neu.textSecondary)
                .padding(.top, 60)
        } else if let errorMessage = viewModel.errorMessage {
            VStack(spacing: 16) {
                StatusMessageView(symbol: "exclamationmark.triangle",
                                  title: WeatherLocalization.string("weather.error.title"),
                                  message: errorMessage)
                Button(WeatherLocalization.string("weather.retry")) {
                    Task { await viewModel.retry() }
                }
                .font(.ubuntu(.bold, size: 16))
                .foregroundStyle(Neu.accentSmallText)
                .frame(minHeight: 44)
            }
        } else {
            StatusMessageView(symbol: "magnifyingglass",
                              title: WeatherLocalization.string("weather.empty.title"),
                              message: WeatherLocalization.string("weather.empty.message"))
        }
    }
}

private struct ErrorBannerView: View {
    let message: String
    var onRetry: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(Neu.accent)
                .accessibilityHidden(true)
            Text(message)
                .font(.ubuntu(.medium, size: 14))
                .foregroundStyle(Neu.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(WeatherLocalization.string("weather.retry"), action: onRetry)
                .font(.ubuntu(.bold, size: 14))
                .foregroundStyle(Neu.accentSmallText)
                .frame(minHeight: 44)
        }
        .padding(.horizontal, NeuLayout.cardPadding)
        .padding(.vertical, 14)
        .neuSurface(.inset, depth: 4)
        .neuContrastBorder()
    }
}

struct WeatherContentView: View {
    let weather: CityWeather
    var updatedAt: Date?

    private var days: [DayForecast] { Array(weather.days.prefix(5)) }

    var body: some View {
        VStack(alignment: .leading, spacing: NeuLayout.sectionSpacing) {
            CurrentWeatherView(cityName: weather.cityName, placeSubtitle: weather.placeSubtitle, current: weather.current, rainProbability: weather.rainConfidence?.currentPeriodProbability)
            if let updatedAt {
                Text(updatedLabel(for: updatedAt))
                    .font(.ubuntu(.regular, size: 12))
                    .foregroundStyle(Neu.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            if let rainConfidence = weather.rainConfidence {
                RainConfidenceView(forecast: rainConfidence)
            }
            if let reading = DayReading.make(hours: weather.hours, sunset: weather.sunset) {
                DayReadingView(reading: reading)
            }
            ForEach(weather.inmetAlerts) { alert in
                InmetAlertView(alert: alert)
            }
            if !weather.hours.isEmpty {
                SectionTitleView(title: WeatherLocalization.string("weather.section.hourly"))
                HourlyForecastView(hours: weather.hours)
            }
            SectionTitleView(title: WeatherLocalization.string("weather.section.details"))
            DetailCardsView(current: weather.current, airQuality: weather.airQuality)
            if let airQuality = weather.airQuality {
                AirQualityView(air: airQuality)
            }
            SectionTitleView(title: WeatherLocalization.string("weather.section.forecast"))
            ForecastView(days: days)
            TemperatureChartView(days: days)
            WeatherMapView(
                cityName: weather.cityName,
                temperature: weather.current.temperature,
                target: MapTarget(latitude: weather.latitude, longitude: weather.longitude)
            )
            Link(destination: URL(string: "https://open-meteo.com/") ?? URL(fileURLWithPath: "/")) {
                Text("weather.poweredBy")
                    .font(.ubuntu(.regular, size: 12))
                    .foregroundStyle(Neu.textSecondary)
                    .underline()
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
            }
            .padding(.top, 4)

        }
    }

    private func updatedLabel(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = WeatherSettingsStore.language.locale
        formatter.timeStyle = .short
        let isToday = Calendar.current.isDateInToday(date)
        formatter.dateStyle = isToday ? .none : .short
        return String(
            format: WeatherLocalization.string(isToday ? "widget.updatedAt" : "widget.updatedOn"),
            locale: WeatherSettingsStore.language.locale,
            formatter.string(from: date)
        )
    }
}


private struct SectionTitleView: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.ubuntu(.bold, size: 20))
            .foregroundStyle(Neu.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct SuggestionsView: View {
    let suggestions: [Location]
    var onSelect: (Location) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("weather.search.chooseCity")
                .font(.ubuntu(.bold, size: 16))
                .foregroundStyle(Neu.textPrimary)
            ForEach(suggestions) { location in
                Button {
                    onSelect(location)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "mappin.and.ellipse")
                            .foregroundStyle(Neu.accent)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(location.name)
                                .font(.ubuntu(.bold, size: 16))
                                .foregroundStyle(Neu.textPrimary)
                            if let subtitle = location.subtitle {
                                Text(subtitle)
                                    .font(.ubuntu(.regular, size: 13))
                                    .foregroundStyle(Neu.textSecondary)
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .foregroundStyle(Neu.textSecondary)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, NeuLayout.cardPadding)
                    .frame(minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .neuSurface(.raised, depth: 4)
                .neuContrastBorder()
            }
        }
    }
}

private struct RefreshSpinView: View {
    @State private var spinning = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Neu.accent)
                .rotationEffect(.degrees(spinning && !reduceMotion ? 360 : 0))
                .animation(reduceMotion ? nil : .linear(duration: 0.9).repeatForever(autoreverses: false), value: spinning)
            Text(WeatherLocalization.string("weather.loading"))
                .font(.ubuntu(.medium, size: 14))
                .foregroundStyle(Neu.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { spinning = true }
        .accessibilityElement(children: .combine)
    }
}
