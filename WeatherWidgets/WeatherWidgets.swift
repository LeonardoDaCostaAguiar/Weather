import SwiftUI
import WidgetKit

private enum WidgetAccent {
    static let smallText = Color(light: 0x0E6E8C, dark: 0x36C5E0)
}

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
            let service = WeatherService(session: URLSession(configuration: configuration))
            var weather = try await service.fetchWeather(at: place)
            weather.rainConfidence = try? await service.fetchRainConfidence(at: place)
            var snapshot = WidgetWeatherSnapshot(from: weather)
            if weather.rainConfidence == nil {
                snapshot.inheritRainSummary(from: stored)
            }
            let currentStored = WidgetWeatherStore.load()
            guard WidgetWeatherSnapshot.shouldSaveFetchedSnapshot(startingFrom: stored, currentStored: currentStored) else {
                return currentStored
            }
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
            SmallWeatherWidgetView(entry: entry).modifier(AppearanceModifier())
        }
        .configurationDisplayName("widget.current.name")
        .description("widget.current.description")
        .supportedFamilies([.systemSmall])
    }
}

struct WeatherForecastWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetWeatherSnapshot.forecastWidgetKind, provider: WeatherWidgetProvider()) { entry in
            MediumWeatherWidgetView(entry: entry).modifier(AppearanceModifier())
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

private struct AppearanceModifier: ViewModifier {
    func body(content: Content) -> some View {
        if let scheme = WeatherSettingsStore.appearance.colorScheme {
            content.environment(\.colorScheme, scheme)
        } else {
            content
        }
    }
}

private struct SmallWeatherWidgetView: View {
    let entry: WeatherWidgetEntry

    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                GeometryReader { proxy in
                VStack(alignment: .center, spacing: 2) {
                    if showsBackground && renderingMode == .fullColor {
                        TemperatureCircleView(snapshot: snapshot, diameter: smallDiameter(for: snapshot, availableHeight: proxy.size.height), usesThemeSurfaces: true)
                    } else {
                        Image(systemName: snapshot.conditionSymbol)
                            .font(.system(size: 24, weight: .medium))
                            .symbolRenderingMode(.multicolor)
                            .accessibilityHidden(true)
                        Text(snapshot.temperatureLabel)
                            .font(.ubuntuFixed(.light, size: 36))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .widgetAccentable()
                    }
                    Spacer(minLength: 2)
                    Text(snapshot.conditionText)
                        .font(.ubuntuFixed(.medium, size: 12))
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(showsBackground && renderingMode == .fullColor ? Neu.textSecondary : Color.secondary)
                    Text(snapshot.cityName)
                        .font(.ubuntuFixed(.medium, size: 13))
                        .padding(.top, 2)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(showsBackground && renderingMode == .fullColor ? Neu.textPrimary : Color.primary)
                    if let rainSummary = snapshot.usableRainSummary() {
                        Text(rainSummary.widgetSummaryText)
                            .font(.ubuntuFixed(.medium, size: 11))
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.9)
                            .foregroundStyle(showsBackground && renderingMode == .fullColor ? WidgetAccent.smallText : Color.secondary)
                    }
                    if snapshot.isStale(), let updatedLabel = snapshot.updatedLabel() {
                        Text(updatedLabel)
                            .font(.ubuntuFixed(.regular, size: 11))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(showsBackground && renderingMode == .fullColor ? Neu.textSecondary : Color.secondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .containerBackground(for: .widget) { Neu.widgetBackground(for: WeatherSettingsStore.appearance) }
                .accessibilityElement(children: .combine)
                }
            } else {
                emptyState("widget.empty.current")
            }
        }
    }

    private func smallDiameter(for snapshot: WidgetWeatherSnapshot, availableHeight: CGFloat) -> CGFloat {
        WeatherLayoutMetrics.widgetSmallCircleDiameter(
            availableHeight: availableHeight,
            hasRain: snapshot.usableRainSummary() != nil,
            hasLongCity: snapshot.cityName.count > 18,
            isStale: snapshot.isStale()
        )
    }

    private func emptyState(_ key: String) -> some View {
        VStack(alignment: .center, spacing: 8) {
            Image(systemName: "cloud.sun.fill")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(Neu.cloud)
                .accessibilityHidden(true)
            Text(WeatherLocalization.string(key))
            .font(.ubuntuFixed(.medium, size: 13))
            .multilineTextAlignment(.center)
            .foregroundStyle(Neu.textSecondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .containerBackground(for: .widget) { Neu.widgetBackground(for: WeatherSettingsStore.appearance) }
    }
}

private struct MediumWeatherWidgetView: View {
    let entry: WeatherWidgetEntry

    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    private var usesThemeSurfaces: Bool {
        showsBackground && renderingMode == .fullColor
    }

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                GeometryReader { proxy in
                    let cardSize = NeuLayout.mediumDayCardSize(availableWidth: proxy.size.width, availableHeight: proxy.size.height)
                    HStack(alignment: .center, spacing: NeuLayout.dayCardMediumSectionSpacing) {
                        currentWeather(snapshot, availableHeight: proxy.size.height)
                            .frame(width: NeuLayout.dayCardMediumCurrentWidth)
                        HStack(alignment: .center, spacing: NeuLayout.dayCardSpacing) {
                            ForEach(snapshot.forecastsForMediumWidget) { day in
                                forecastColumn(snapshot, day: day, size: cardSize)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .padding(NeuLayout.dayCardMediumPadding)
                }
                .containerBackground(for: .widget) { Neu.widgetBackground(for: WeatherSettingsStore.appearance) }
            } else {
                Text(WeatherLocalization.string("widget.empty.forecast"))
                    .font(.ubuntuFixed(.medium, size: 13))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(usesThemeSurfaces ? Neu.textSecondary : Color.secondary)
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .containerBackground(for: .widget) { Neu.widgetBackground(for: WeatherSettingsStore.appearance) }
            }
        }
    }

    private func currentWeather(_ snapshot: WidgetWeatherSnapshot, availableHeight: CGFloat) -> some View {
        let rainSummary = snapshot.usableRainSummary()
        let diameter = WeatherLayoutMetrics.widgetMediumCircleDiameter(
            availableHeight: availableHeight,
            hasRain: rainSummary != nil,
            hasLongCity: snapshot.cityName.count > 18
        )
        return VStack(alignment: .center, spacing: 2) {
            TemperatureCircleView(snapshot: snapshot, diameter: diameter, usesThemeSurfaces: usesThemeSurfaces)
            Spacer(minLength: 2)
            Text(snapshot.conditionText)
                .font(.ubuntuFixed(.medium, size: 11))
                .padding(.top, 5)
                .lineLimit(1)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.85)
                .foregroundStyle(usesThemeSurfaces ? Neu.textSecondary : Color.secondary)
            Text(snapshot.cityName)
                .font(.ubuntuFixed(.medium, size: 12))
                .padding(.top, 2)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.85)
                .foregroundStyle(usesThemeSurfaces ? Neu.textPrimary : Color.primary)
            if let rainSummary {
                Text(rainSummary.widgetSummaryText)
                    .font(.ubuntuFixed(.medium, size: 11))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.9)
                    .foregroundStyle(usesThemeSurfaces ? WidgetAccent.smallText : Color.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .accessibilityElement(children: .combine)
    }

    private func forecastColumn(_ snapshot: WidgetWeatherSnapshot, day: WidgetForecastDay, size: CGSize) -> some View {
        let metrics = NeuLayout.mediumDayContentMetrics(cardHeight: size.height)
        return VStack(alignment: .center, spacing: metrics.spacing) {
            Text(snapshot.weekdayLabel(for: day, isToday: false))
                .font(.ubuntuFixed(.bold, size: metrics.weekdaySize))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
                .foregroundStyle(usesThemeSurfaces ? Neu.textSecondary : Color.secondary)
            Image(systemName: day.conditionSymbol)
                .font(.system(size: metrics.iconSize, weight: .medium))
                .symbolRenderingMode(.multicolor)
                .foregroundStyle(day.conditionSymbol == "sun.max.fill" ? Neu.sunFill : Neu.cloud)
                .frame(height: metrics.iconHeight)
                .accessibilityHidden(true)
            Text(day.highLabel)
                .font(.ubuntuFixed(.bold, size: metrics.temperatureSize))
                .lineLimit(1)
                .foregroundStyle(usesThemeSurfaces ? Neu.textPrimary : Color.primary)
            Text(day.lowLabel)
                .font(.ubuntuFixed(.regular, size: metrics.temperatureSize))
                .lineLimit(1)
                .foregroundStyle(usesThemeSurfaces ? Neu.textSecondary : Color.secondary)
            Text(day.rainLabel)
                .font(.ubuntuFixed(.bold, size: metrics.rainSize))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
                .foregroundStyle(usesThemeSurfaces ? WidgetAccent.smallText : Color.secondary)
            Text(day.rainMillimetersLabel)
                .font(.ubuntuFixed(.regular, size: metrics.detailSize))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .multilineTextAlignment(.center)
                .foregroundStyle(usesThemeSurfaces ? Neu.textSecondary : Color.secondary)
            Text(day.uvLabel)
                .font(.ubuntuFixed(.regular, size: metrics.detailSize))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
                .foregroundStyle(usesThemeSurfaces ? Neu.textSecondary : Color.secondary)
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 6)
        .frame(width: size.width, height: size.height, alignment: .center)
        .background {
            if usesThemeSurfaces {
                NeuSurface(style: .raised, shape: .dayCard, depth: 6, intensity: NeuLayout.dayCardIntensity)
            }
        }
        .overlay {
            if usesThemeSurfaces && (colorSchemeContrast == .increased || differentiateWithoutColor) {
                AnyShape.dayCard.stroke(
                    colorSchemeContrast == .increased ? Neu.textPrimary.opacity(0.85) : Neu.textSecondary.opacity(0.8),
                    lineWidth: colorSchemeContrast == .increased ? 1.5 : 1
                )
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(format: WeatherLocalization.string("weather.accessibility.forecast"), locale: WeatherSettingsStore.language.locale,
                                   snapshot.weekdayLabel(for: day, isToday: false), day.conditionText, day.highLabel, day.lowLabel, day.rainLabel, day.rainMillimetersLabel, day.uvLabel))
    }
}


private struct TemperatureCircleView: View {
    let snapshot: WidgetWeatherSnapshot
    let diameter: CGFloat
    let usesThemeSurfaces: Bool

    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    var body: some View {
        VStack(spacing: diameter * 0.02) {
            Image(systemName: snapshot.conditionSymbol)
                .font(.system(size: diameter * 0.15, weight: .medium))
                .symbolRenderingMode(.multicolor)
                .foregroundStyle(snapshot.conditionSymbol == "sun.max.fill" ? Neu.sunFill : Neu.cloud)
                .accessibilityHidden(true)
            Text(snapshot.temperatureLabel)
                .font(.ubuntuFixed(.light, size: diameter * 0.24))
                .minimumScaleFactor(0.8)
                .lineLimit(1)
                .frame(maxWidth: diameter * 0.68)
                .offset(x: diameter * 0.038)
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
        .overlay {
            if usesThemeSurfaces && (colorSchemeContrast == .increased || differentiateWithoutColor) {
                Circle().stroke(
                    colorSchemeContrast == .increased ? Neu.textPrimary.opacity(0.85) : Neu.textSecondary.opacity(0.8),
                    lineWidth: colorSchemeContrast == .increased ? 1.5 : 1
                )
            }
        }
    }
}
