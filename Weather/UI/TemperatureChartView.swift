import SwiftUI
import Charts

struct TemperatureChartData: Equatable {
    static var highSeries: String { highSeries(locale: nil) }
    static var lowSeries: String { lowSeries(locale: nil) }

    static func highSeries(locale: Locale?) -> String {
        WeatherLocalization.string("weather.chart.high", locale: locale)
    }

    static func lowSeries(locale: Locale?) -> String {
        WeatherLocalization.string("weather.chart.low", locale: locale)
    }

    struct Point: Identifiable, Equatable {
        let id: String
        let dayIndex: Int
        let isHigh: Bool
        let label: String
        let series: String
        let value: Double
    }

    let points: [Point]
    let yDomain: ClosedRange<Double>
    let highSeriesName: String
    let lowSeriesName: String

    init(days: [DayForecast], locale: Locale? = nil) {
        highSeriesName = Self.highSeries(locale: locale)
        lowSeriesName = Self.lowSeries(locale: locale)
        points = days.enumerated().flatMap { index, day -> [Point] in
            let label = index == 0 ? WeatherLocalization.string("weather.day.today", locale: locale) : String(day.weekday.prefix(3))
            return [
                Point(id: "max-\(day.id)", dayIndex: index, isHigh: true, label: label, series: Self.highSeries(locale: locale), value: day.max),
                Point(id: "min-\(day.id)", dayIndex: index, isHigh: false, label: label, series: Self.lowSeries(locale: locale), value: day.min)
            ]
        }

        let values = days.flatMap { [$0.min, $0.max] }.filter { $0.isFinite }
        if let low = values.min(), let high = values.max() {
            yDomain = (low - Self.verticalPadding)...(high + Self.verticalPadding)
        } else {
            yDomain = 0...30
        }
    }

    private nonisolated static let verticalPadding = 4.0

    func accessibilitySummary(system: MeasurementSystem, locale: Locale? = nil) -> String {
        let title = WeatherLocalization.string("weather.chart.title", locale: locale)
        let daySummaries = Dictionary(grouping: points, by: \.dayIndex)
            .sorted { $0.key < $1.key }
            .compactMap { _, dayPoints -> String? in
                guard let high = dayPoints.first(where: \.isHigh),
                      let low = dayPoints.first(where: { !$0.isHigh }) else { return nil }
                return String(
                    format: WeatherLocalization.string("weather.chart.accessibility.day", locale: locale),
                    locale: locale ?? WeatherSettingsStore.language.locale,
                    high.label,
                    system.temperatureLabel(celsius: high.value),
                    system.temperatureLabel(celsius: low.value)
                )
            }
        return ([title] + daySummaries).joined(separator: ". ")
    }
}

struct TemperatureChartView: View {
    let days: [DayForecast]

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(WeatherSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn = false

    var body: some View {
        let data = TemperatureChartData(days: days)

        if !data.points.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                header(for: data)
                chart(for: data)
                    .opacity(drawn || reduceMotion ? 1 : 0)
                    .scaleEffect(y: drawn || reduceMotion ? 1 : 0.6, anchor: .bottom)
                    .animation(reduceMotion ? nil : .spring(response: 0.9, dampingFraction: 0.85), value: drawn)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(data.accessibilitySummary(system: settings.measurementSystem))
            }
            .padding(NeuLayout.cardPadding)
            .neuSurface(.raised, depth: 8, intensity: NeuLayout.cardIntensity)
            .neuContrastBorder()
            .accessibilityElement(children: .contain)
            .onAppear { drawn = true }
            .onChange(of: days.map(\.id)) { _, _ in drawn = false; DispatchQueue.main.async { drawn = true } }
        }
    }

    private func header(for data: TemperatureChartData) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("weather.chart.title")
                .font(.ubuntu(.bold, size: 18))
                .foregroundStyle(Neu.textPrimary)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: 16) {
                LegendItem(title: data.highSeriesName, color: Neu.sun, isHigh: true)
                LegendItem(title: data.lowSeriesName, color: Neu.cloud, isHigh: false)
            }
        }
    }

    private func chart(for data: TemperatureChartData) -> some View {
        Chart(data.points) { point in
            LineMark(
                x: .value(WeatherLocalization.string("weather.chart.day"), point.label),
                y: .value(WeatherLocalization.string("weather.chart.temperature"), point.value)
            )
            .foregroundStyle(by: .value(WeatherLocalization.string("weather.chart.series"), point.series))
            .interpolationMethod(.catmullRom)
            .lineStyle(StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round, dash: point.isHigh ? [] : [7, 5]))

            PointMark(
                x: .value(WeatherLocalization.string("weather.chart.day"), point.label),
                y: .value(WeatherLocalization.string("weather.chart.temperature"), point.value)
            )
            .foregroundStyle(by: .value(WeatherLocalization.string("weather.chart.series"), point.series))
            .symbol(point.isHigh ? .circle : .diamond)
            .symbolSize(64)
            .annotation(position: point.isHigh ? .top : .bottom,
                        spacing: 6) {
                Text(settings.measurementSystem.temperatureLabel(celsius: point.value))
                    .font(.ubuntu(.bold, size: 12))
                    .foregroundStyle(Neu.textPrimary)
            }
        }
        .chartForegroundStyleScale([
            data.highSeriesName: Neu.sun,
            data.lowSeriesName: Neu.cloud
        ])
        .chartLegend(.hidden)
        .chartYScale(domain: data.yDomain)
        .chartYAxis(.hidden)
        .chartXScale(range: .plotDimension(padding: 22))
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel()
                    .font(.ubuntu(.medium, size: 12))
                    .foregroundStyle(Neu.textSecondary)
            }
        }
        .chartPlotStyle { plot in
            plot.background {
                NeuSurface(style: .inset,
                           shape: AnyShape(RoundedRectangle(cornerRadius: 16, style: .continuous)),
                           depth: 8, intensity: 2)
            }
        }
        .frame(height: dynamicTypeSize.isAccessibilitySize ? 280 : 190)
    }
}

private struct LegendItem: View {
    let title: String
    let color: Color
    let isHigh: Bool

    var body: some View {
        HStack(spacing: 6) {
            ZStack {
                LegendLine(isHigh: isHigh)
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: isHigh ? [] : [5, 4]))
                    .frame(width: 22, height: 3)
                Group {
                    if isHigh {
                        Circle().fill(color)
                    } else {
                        DiamondShape().fill(color)
                    }
                }
                .frame(width: 8, height: 8)
            }
            Text(title)
                .font(.ubuntu(.regular, size: 12))
                .foregroundStyle(Neu.textSecondary)
        }
        .accessibilityHidden(true)
    }
}


private struct LegendLine: Shape {
    let isHigh: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

private struct DiamondShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}
