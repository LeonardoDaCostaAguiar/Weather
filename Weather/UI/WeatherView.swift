import SwiftUI

struct WeatherView: View {
    @State private var viewModel = WeatherViewModel()

    var body: some View {
        ZStack {
            Neu.background.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 28) {
                    SearchBarView(
                        city: $viewModel.city,
                        onSearch: { Task { await viewModel.search() } },
                        onLocation: { Task { await viewModel.searchByCurrentLocation() } }
                    )
                    if !viewModel.suggestions.isEmpty {
                        SuggestionsView(suggestions: viewModel.suggestions) { location in
                            Task { await viewModel.selectSuggestion(location) }
                        }
                    }
                    content
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }
            .refreshable { await viewModel.retry() }
            .scrollDismissesKeyboard(.interactively)
        }
        .task { await viewModel.searchByCurrentLocation() }
    }

    @ViewBuilder
    private var content: some View {
        if let weather = viewModel.weather {
            VStack(spacing: 20) {
                if viewModel.isLoading {
                    ProgressView(WeatherLocalization.string("weather.loading"))
                        .tint(Neu.accent)
                        .foregroundStyle(Neu.textSecondary)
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
                Button(WeatherLocalization.string("weather.carplay.retry")) {
                    Task { await viewModel.retry() }
                }
                .font(.ubuntu(.bold, size: 16))
                .foregroundStyle(Neu.accent)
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
            Button(WeatherLocalization.string("weather.carplay.retry"), action: onRetry)
                .font(.ubuntu(.bold, size: 14))
                .foregroundStyle(Neu.accent)
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .neuSurface(.inset, depth: 4)
    }
}

struct WeatherContentView: View {
    let weather: CityWeather
    var updatedAt: Date?

    private var days: [DayForecast] { Array(weather.days.prefix(5)) }

    var body: some View {
        VStack(spacing: 28) {
            CurrentWeatherView(cityName: weather.cityName, placeSubtitle: weather.placeSubtitle, current: weather.current)
            if let updatedAt {
                Text(updatedLabel(for: updatedAt))
                    .font(.ubuntu(.regular, size: 12))
                    .foregroundStyle(Neu.textSecondary)
            }
            SectionTitleView(title: WeatherLocalization.string("weather.section.details"))
            DetailCardsView(current: weather.current)
            SectionTitleView(title: WeatherLocalization.string("weather.section.forecast"))
            ForecastView(days: days)
            TemperatureChartView(days: days)

            if let target = weather.mapTarget {
                SectionTitleView(title: WeatherLocalization.string("weather.section.map"))
                WeatherMapView(target: target)
            }

            Link(destination: URL(string: "https://open-meteo.com/") ?? URL(fileURLWithPath: "/")) {
                Text("weather.poweredBy")
                    .font(.ubuntu(.regular, size: 12))
                    .foregroundStyle(Neu.textSecondary)
                    .underline()
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .padding(.top, 4)
        }
    }

    private func updatedLabel(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return String(
            format: WeatherLocalization.string("widget.updatedAt"),
            locale: .autoupdatingCurrent,
            formatter.string(from: date)
        )
    }
}


private struct SectionTitleView: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.ubuntu(.bold, size: 18))
            .foregroundStyle(Neu.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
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
                    .padding(.horizontal, 16)
                    .frame(minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .neuSurface(.raised, depth: 4)
            }
        }
    }
}
