import SwiftUI

struct RainConfidenceView: View {
    let forecast: RainConfidenceForecast

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(WeatherSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var displayedPercent: Int?
    @State private var badgeShown = false

    var body: some View {
        if let summary = forecast.summaryPeriod {
            VStack(spacing: NeuLayout.sectionSpacing) {
                summaryCard(summary)
                periodsCard
            }
        }
    }

    private func summaryCard(_ summary: RainConfidencePeriod) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(WeatherLocalization.string("weather.rain.title").uppercased())
                .font(.ubuntu(.bold, size: 13))
                .tracking(1.2)
                .foregroundStyle(Neu.textSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Text(headline(summary))
                .font(.ubuntu(.bold, size: dynamicTypeSize.isAccessibilitySize ? 26 : 28, relativeTo: .title))
                .foregroundStyle(Neu.rain)
                .contentTransition(reduceMotion ? .identity : .numericText(value: Double(displayedPercent ?? summary.probabilityPercent)))
                .fixedSize(horizontal: false, vertical: true)

            Text(String(
                format: WeatherLocalization.string("weather.rain.volume"),
                locale: WeatherSettingsStore.language.locale,
                settings.measurementSystem.rainLabel(millimeters: summary.lowerMillimeters, locale: settings.language.locale),
                settings.measurementSystem.rainLabel(millimeters: summary.upperMillimeters, locale: settings.language.locale),
                WeatherLocalization.string(summary.intensityLocalizationKey)
            ))
            .font(.ubuntu(.regular, size: 16))
            .foregroundStyle(Neu.textSecondary)
            .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 8) {
                Text(summary.confidence.label)
                    .font(.ubuntu(.bold, size: 14))
                    .foregroundStyle(confidenceColor(summary.confidence))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .neuSurface(.raised, in: .capsule, depth: 6, intensity: 2)
                    .neuContrastBorder(in: .capsule)
                    .scaleEffect(badgeShown || reduceMotion ? 1 : 0.7)
                    .opacity(badgeShown || reduceMotion ? 1 : 0)
                Text(summary.confidence.detailLabel)
                    .font(.ubuntu(.regular, size: 13))
                    .foregroundStyle(Neu.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
        }
        .padding(NeuLayout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .neuSurface(.raised, depth: 8, intensity: NeuLayout.cardIntensity)
        .neuContrastBorder()
        .onAppear { animate(summary) }
        .onChange(of: summary.probabilityPercent) { _, _ in animate(summary) }
        .accessibilityElement(children: .contain)
    }

    private var periodsCard: some View {
        let visiblePeriods = Array(forecast.periods.filter { !$0.isExpired() }.prefix(4))
        return VStack(alignment: .leading, spacing: 0) {
            Text(WeatherLocalization.string("weather.rain.periods").uppercased())
                .font(.ubuntu(.bold, size: 13))
                .tracking(1.2)
                .foregroundStyle(Neu.textSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)

            ForEach(Array(visiblePeriods.enumerated()), id: \.element.id) { index, period in
                HStack(spacing: 12) {
                    Text(period.hourLabel)
                        .font(.ubuntu(.medium, size: 16))
                        .foregroundStyle(Neu.textPrimary)
                    Spacer()
                    Text(period.rangeLabel)
                        .font(.ubuntu(.regular, size: 15))
                        .foregroundStyle(Neu.textSecondary)
                    Text("\(period.probabilityPercent)%")
                        .font(.ubuntu(.bold, size: 16))
                        .foregroundStyle(Neu.rain)
                        .frame(minWidth: 52, alignment: .trailing)
                }
                .padding(.vertical, 14)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(
                    format: WeatherLocalization.string("weather.rain.accessibility.period"),
                    locale: WeatherSettingsStore.language.locale,
                    period.hourLabel,
                    period.probabilityPercent,
                    period.rangeLabel,
                    period.confidence.label
                ))

                if index < visiblePeriods.count - 1 {
                    Divider()
                        .overlay(Neu.textSecondary.opacity(0.25))
                }
            }
        }
        .padding(NeuLayout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .neuSurface(.raised, depth: 8, intensity: NeuLayout.cardIntensity)
        .neuContrastBorder()
    }

    private func headline(_ summary: RainConfidencePeriod) -> String {
        String(
            format: WeatherLocalization.string("weather.rain.headline"),
            locale: WeatherSettingsStore.language.locale,
            displayedPercent ?? summary.probabilityPercent,
            summary.clockLabel
        )
    }

    private func animate(_ summary: RainConfidencePeriod) {
        guard !reduceMotion else {
            displayedPercent = summary.probabilityPercent
            badgeShown = true
            return
        }
        displayedPercent = 0
        badgeShown = false
        withAnimation(.spring(response: 0.9, dampingFraction: 0.85)) {
            displayedPercent = summary.probabilityPercent
        }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.55).delay(0.35)) {
            badgeShown = true
        }
    }

    private func confidenceColor(_ confidence: ForecastConfidence) -> Color {
        switch confidence {
        case .high: Color(light: 0x087A55, dark: 0x3DD6A4)
        case .medium: Neu.sun
        case .low: Color(light: 0xB23A48, dark: 0xFF8A94)
        }
    }
}
