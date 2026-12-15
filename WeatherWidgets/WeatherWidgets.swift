import SwiftUI
import WidgetKit

struct WeatherWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetWeatherSnapshot?
}

struct WeatherWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeatherWidgetEntry {
        WeatherWidgetEntry(date: .now, snapshot: .preview)
    }
    func getSnapshot(in context: Context, completion: @escaping (WeatherWidgetEntry) -> Void) {
        completion(WeatherWidgetEntry(date: .now, snapshot: WidgetWeatherStore.load() ?? (context.isPreview ? .preview : nil)))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<WeatherWidgetEntry>) -> Void) {
        Task { @MainActor in
            let stored = WidgetWeatherStore.load()
            let fresh = await Self.fetchFreshSnapshot(fallingBackTo: stored)
            let snapshot = fresh ?? stored
            let entry = WeatherWidgetEntry(date: .now, snapshot: snapshot)
            let interval = WidgetWeatherSnapshot.refreshInterval(
                hasFreshSnapshot: fresh != nil,
                hasCoordinates: stored?.latitude != nil && stored?.longitude != nil
            )
            let refresh = Date.now.addingTimeInterval(interval)
            completion(Timeline(entries: [entry], policy: .after(refresh)))
        }
    }

    private static func fetchFreshSnapshot(fallingBackTo stored: WidgetWeatherSnapshot?) async -> WidgetWeatherSnapshot? {
        guard let stored,
              let latitude = stored.latitude,
              let longitude = stored.longitude else { return nil }
        do {
            let place = Location(name: stored.cityName, latitude: latitude, longitude: longitude, country: nil)
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 10
            configuration.timeoutIntervalForResource = 12
            let weather = try await WeatherService(session: URLSession(configuration: configuration)).fetchWeather(at: place)
            let snapshot = WidgetWeatherSnapshot(from: weather)
            WidgetWeatherStore.save(snapshot, reloadTimelines: false)
            return snapshot
        } catch {
            return nil
        }
    }
}

struct WeatherCurrentWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetWeatherSnapshot.currentWidgetKind, provider: WeatherWidgetProvider()) { entry in
            SmallWeatherWidgetView(entry: entry)
        }
        .configurationDisplayName("widget.current.name")
        .description("widget.current.description")
        .supportedFamilies([.systemSmall])
    }
}

struct WeatherForecastWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetWeatherSnapshot.forecastWidgetKind, provider: WeatherWidgetProvider()) { entry in
            MediumWeatherWidgetView(entry: entry)
        }
        .configurationDisplayName("widget.forecast.name")
        .description("widget.forecast.description")
        .supportedFamilies([.systemMedium])
    }
}

@main
struct WeatherWidgetBundle: WidgetBundle {
    var body: some Widget { WeatherCurrentWidget(); WeatherForecastWidget() }
}

private struct SmallWeatherWidgetView: View {
    let entry: WeatherWidgetEntry

    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                GeometryReader { proxy in
                VStack(spacing: 3) {
                    if showsBackground && renderingMode == .fullColor {
                        TemperatureCircleView(snapshot: snapshot, diameter: smallDiameter(for: snapshot, availableHeight: proxy.size.height), usesThemeSurfaces: true)
                    } else {
                        Image(systemName: snapshot.conditionSymbol)
                            .font(.system(size: 24, weight: .medium))
                            .symbolRenderingMode(.hierarchical)
                            .accessibilityHidden(true)
                        Text(snapshot.temperatureLabel)
                            .font(.ubuntuFixed(.bold, size: 30))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .widgetAccentable()
                    }
                    Text(snapshot.conditionText)
                        .font(.ubuntuFixed(.medium, size: 12))
                        .padding(.top, 10)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(showsBackground && renderingMode == .fullColor ? Neu.textSecondary : Color.secondary)
                    Text(snapshot.cityName)
                        .font(.ubuntuFixed(.medium, size: 13))
                        .padding(.top, 4)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(showsBackground && renderingMode == .fullColor ? Neu.textPrimary : Color.primary)
                    if snapshot.isStale(), let updatedLabel = snapshot.updatedLabel() {
                        Text(updatedLabel)
                            .font(.ubuntuFixed(.regular, size: 11))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(showsBackground && renderingMode == .fullColor ? Neu.textSecondary : Color.secondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(10)
                .containerBackground(for: .widget) { Neu.background }
                .accessibilityElement(children: .combine)
                }
            } else {
                emptyState("widget.empty.current")
            }
        }
    }

    private func smallDiameter(for snapshot: WidgetWeatherSnapshot, availableHeight: CGFloat) -> CGFloat {
        let preferred: CGFloat = snapshot.isStale() || snapshot.cityName.count > 18 ? 76 : 94
        var reservedForText: CGFloat = 49
        if snapshot.cityName.count > 18 { reservedForText += 15 }
        if snapshot.isStale() { reservedForText += 16 }
        return max(52, min(preferred, availableHeight - 20 - reservedForText))
    }

    private func emptyState(_ key: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "cloud.sun.fill")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(Neu.cloud)
                .accessibilityHidden(true)
            Text(LocalizedStringKey(key))
            .font(.ubuntuFixed(.medium, size: 13))
            .multilineTextAlignment(.center)
            .foregroundStyle(Neu.textSecondary)
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .containerBackground(for: .widget) { Neu.background }
        }
    }
}

private struct MediumWeatherWidgetView: View {
    let entry: WeatherWidgetEntry

    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var usesThemeSurfaces: Bool {
        showsBackground && renderingMode == .fullColor
    }

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                GeometryReader { proxy in
                    HStack(spacing: 9) {
                        currentWeather(snapshot)
                            .frame(width: 96)
                        HStack(spacing: 4) {
                            ForEach(Array(snapshot.forecastsForMediumWidget.enumerated()), id: \.element.id) { index, day in
                                forecastColumn(day, isToday: index == 0, width: (proxy.size.width - 153) / 5, height: proxy.size.height - 32)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .padding(10)
                }
                .containerBackground(for: .widget) { Neu.background }
            } else {
                Text("widget.empty.forecast")
                    .font(.ubuntuFixed(.medium, size: 13))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(usesThemeSurfaces ? Neu.textSecondary : Color.secondary)
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .containerBackground(for: .widget) { Neu.background }
            }
        }
    }

    private func currentWeather(_ snapshot: WidgetWeatherSnapshot) -> some View {
        VStack(spacing: 3) {
            TemperatureCircleView(snapshot: snapshot, diameter: 84, usesThemeSurfaces: usesThemeSurfaces)
            Text(snapshot.conditionText)
                .font(.ubuntuFixed(.medium, size: 11))
                .padding(.top, 8)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.85)
                .foregroundStyle(usesThemeSurfaces ? Neu.textSecondary : Color.secondary)
            Text(snapshot.cityName)
                .font(.ubuntuFixed(.medium, size: 12))
                .padding(.top, 3)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.85)
                .foregroundStyle(usesThemeSurfaces ? Neu.textPrimary : Color.primary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func forecastColumn(_ day: WidgetForecastDay, isToday: Bool, width: CGFloat, height: CGFloat) -> some View {
        VStack(spacing: 6) {
            Text(day.weekdayLabel(isToday: isToday))
                .font(.ubuntuFixed(isToday ? .bold : .medium, size: 12))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isToday ? (usesThemeSurfaces ? Neu.accent : Color.primary) : (usesThemeSurfaces ? Neu.textSecondary : Color.secondary))
            Image(systemName: day.conditionSymbol)
                .font(.system(size: 16, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(day.conditionSymbol == "sun.max.fill" ? Neu.sun : Neu.cloud)
                .frame(height: 20)
                .accessibilityHidden(true)
            Text(day.highLabel)
                .font(.ubuntuFixed(.bold, size: 11))
                .foregroundStyle(usesThemeSurfaces ? Neu.textPrimary : Color.primary)
            Text(day.lowLabel)
                .font(.ubuntuFixed(.regular, size: 10))
                .foregroundStyle(usesThemeSurfaces ? Neu.textSecondary : Color.secondary)
        }
        .frame(width: width, height: height)
        .background {
            if usesThemeSurfaces {
                NeuSurface(style: .raised, shape: .card, depth: 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(format: WeatherLocalization.string("weather.accessibility.forecast"), locale: .autoupdatingCurrent,
                                   day.weekdayLabel(isToday: isToday), day.conditionText, day.highLabel, day.lowLabel))
    }
}


private struct TemperatureCircleView: View {
    let snapshot: WidgetWeatherSnapshot
    let diameter: CGFloat
    let usesThemeSurfaces: Bool

    var body: some View {
        VStack(spacing: diameter * 0.02) {
            Image(systemName: snapshot.conditionSymbol)
                .font(.system(size: diameter * 0.15, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(snapshot.conditionSymbol == "sun.max.fill" ? Neu.sun : Neu.cloud)
                .accessibilityHidden(true)
            Text(snapshot.temperatureLabel)
                .font(.ubuntuFixed(.bold, size: diameter * 0.19))
                .minimumScaleFactor(0.8)
                .lineLimit(1)
                .frame(maxWidth: diameter * 0.60)
                .foregroundStyle(usesThemeSurfaces ? Neu.textPrimary : Color.primary)
        }
        .frame(width: diameter * 0.78, height: diameter * 0.78)
        .background {
            if usesThemeSurfaces {
                NeuSurface(style: .inset, shape: .circle, depth: 5)
            }
        }
        .padding(diameter * 0.11)
        .background {
            if usesThemeSurfaces {
                NeuSurface(style: .raised, shape: .circle, depth: 7)
            }
        }
    }
}
