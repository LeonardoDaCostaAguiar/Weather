import Foundation
import SwiftUI
import Observation
import WidgetKit

enum AppLanguage: String, CaseIterable, Identifiable {
    case portuguese = "pt-BR"
    case english = "en"
    case spanish = "es"

    nonisolated var id: String { rawValue }

    nonisolated var displayName: String {
        switch self {
        case .portuguese: "Português"
        case .english: "English"
        case .spanish: "Español"
        }
    }

    nonisolated var locale: Locale { Locale(identifier: rawValue) }

    nonisolated var localizationIdentifiers: [String] {
        switch self {
        case .portuguese: ["pt-BR", "pt"]
        case .english: ["en"]
        case .spanish: ["es"]
        }
    }

    nonisolated static var systemDefault: AppLanguage {
        for identifier in Locale.preferredLanguages {
            let code = Locale(identifier: identifier).language.languageCode?.identifier
            switch code {
            case "pt": return .portuguese
            case "es": return .spanish
            case "en": return .english
            default: continue
            }
        }
        return .portuguese
    }
}

enum MeasurementSystem: String, CaseIterable, Identifiable {
    case metric
    case imperial

    nonisolated var id: String { rawValue }

    nonisolated func temperatureLabel(celsius: Double, includeUnit: Bool = true) -> String {
        guard celsius.isFinite else { return "—" }
        let clampedCelsius = Swift.min(Swift.max(celsius, -100), 100)
        let value = self == .metric ? clampedCelsius : clampedCelsius * 9 / 5 + 32
        let rounded = Int(value.rounded())
        return includeUnit ? "\(rounded)°\(self == .metric ? "C" : "F")" : "\(rounded)°"
    }

    nonisolated func windLabel(kilometersPerHour: Double) -> String {
        let clamped = Swift.min(Swift.max(kilometersPerHour.isFinite ? kilometersPerHour : 0, 0), 500)
        return self == .metric
            ? "\(Int(clamped.rounded())) km/h"
            : "\(Int((clamped / 1.609344).rounded())) mph"
    }

    nonisolated var rainUnit: String {
        self == .metric ? "mm" : "in"
    }

    nonisolated func rainValueLabel(millimeters: Double, locale: Locale) -> String {
        let safeMillimeters = millimeters.isFinite ? Swift.max(millimeters, 0) : 0
        if self == .metric {
            return RainConfidencePeriod.millimetersLabel(safeMillimeters, locale: locale)
        }
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: safeMillimeters / 25.4)) ?? "0"
    }

    nonisolated func rainLabel(millimeters: Double, locale: Locale) -> String {
        "\(rainValueLabel(millimeters: millimeters, locale: locale)) \(rainUnit)"
    }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    nonisolated var id: String { rawValue }

    nonisolated var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

enum WeatherSettingsStore {
    nonisolated static let languageKey = "settings-language"
    nonisolated static let measurementKey = "settings-measurement-system"
    nonisolated static let appearanceKey = "settings-appearance"

    private nonisolated static var defaults: UserDefaults? {
        UserDefaults(suiteName: WidgetWeatherSnapshot.appGroupIdentifier)
    }

    nonisolated static var language: AppLanguage {
        get { language(from: defaults) }
        set { save(language: newValue, to: defaults) }
    }

    nonisolated static var measurementSystem: MeasurementSystem {
        get { measurementSystem(from: defaults) }
        set { save(measurementSystem: newValue, to: defaults) }
    }

    nonisolated static var appearance: AppAppearance {
        get { appearance(from: defaults) }
        set { save(appearance: newValue, to: defaults) }
    }

    nonisolated static func language(from defaults: UserDefaults?) -> AppLanguage {
        guard let raw = defaults?.string(forKey: languageKey),
              let language = AppLanguage(rawValue: raw) else {
            return .systemDefault
        }
        return language
    }

    nonisolated static func measurementSystem(from defaults: UserDefaults?) -> MeasurementSystem {
        guard let raw = defaults?.string(forKey: measurementKey),
              let system = MeasurementSystem(rawValue: raw) else {
            return .metric
        }
        return system
    }

    nonisolated static func appearance(from defaults: UserDefaults?) -> AppAppearance {
        guard let raw = defaults?.string(forKey: appearanceKey),
              let appearance = AppAppearance(rawValue: raw) else {
            return .system
        }
        return appearance
    }

    nonisolated static func save(appearance: AppAppearance, to defaults: UserDefaults?) {
        defaults?.set(appearance.rawValue, forKey: appearanceKey)
    }

    nonisolated static func save(language: AppLanguage, to defaults: UserDefaults?) {
        defaults?.set(language.rawValue, forKey: languageKey)
    }

    nonisolated static func save(measurementSystem: MeasurementSystem, to defaults: UserDefaults?) {
        defaults?.set(measurementSystem.rawValue, forKey: measurementKey)
    }
}

@MainActor
@Observable
final class WeatherSettings {
    private let defaults: UserDefaults?
    private let reloadTimelines: @MainActor () -> Void

    var language: AppLanguage {
        didSet {
            guard language != oldValue else { return }
            WeatherSettingsStore.save(language: language, to: defaults)
            reloadTimelines()
        }
    }

    var measurementSystem: MeasurementSystem {
        didSet {
            guard measurementSystem != oldValue else { return }
            WeatherSettingsStore.save(measurementSystem: measurementSystem, to: defaults)
            reloadTimelines()
        }
    }

    var appearance: AppAppearance {
        didSet {
            guard appearance != oldValue else { return }
            WeatherSettingsStore.save(appearance: appearance, to: defaults)
            reloadTimelines()
        }
    }

    init(defaults: UserDefaults? = UserDefaults(suiteName: WidgetWeatherSnapshot.appGroupIdentifier),
         reloadTimelines: @escaping @MainActor () -> Void = { WidgetCenter.shared.reloadAllTimelines() }) {
        self.defaults = defaults
        self.reloadTimelines = reloadTimelines
        language = WeatherSettingsStore.language(from: defaults)
        measurementSystem = WeatherSettingsStore.measurementSystem(from: defaults)
        appearance = WeatherSettingsStore.appearance(from: defaults)
    }
}

enum WeatherLocalization {
    nonisolated static func string(_ key: String, locale: Locale? = nil, bundle: Bundle = .main) -> String {
        let identifiers: [String]
        if let locale {
            identifiers = [locale.identifier, locale.language.languageCode?.identifier].compactMap { $0 }
        } else {
            identifiers = WeatherSettingsStore.language.localizationIdentifiers
        }
        for identifier in identifiers {
            guard let path = bundle.path(forResource: identifier, ofType: "lproj"),
                  let localizedBundle = Bundle(path: path) else { continue }
            let value = localizedBundle.localizedString(forKey: key, value: key, table: nil)
            if value != key {
                return value
            }
        }
        return String(localized: String.LocalizationValue(key), bundle: bundle)
    }
}

enum WeatherLayoutMetrics {
    nonisolated static let staleRefreshThreshold: TimeInterval = 30 * 60

    nonisolated static func shouldRefreshOnForeground(updatedAt: Date?, now: Date) -> Bool {
        guard let updatedAt else { return false }
        let age = now.timeIntervalSince(updatedAt)
        return age < -300 || age > staleRefreshThreshold
    }

    nonisolated static func currentCircleDiameter(availableWidth: CGFloat, isAccessibilitySize: Bool) -> CGFloat {
        let preferred: CGFloat = isAccessibilitySize ? 248 : 200
        let outerPadding: CGFloat = isAccessibilitySize ? 32 : 40
        return Swift.min(preferred, Swift.max(120, availableWidth - outerPadding))
    }

    nonisolated static func hourlyChipMinWidth(isAccessibilitySize: Bool) -> CGFloat {
        isAccessibilitySize ? 88 : 64
    }

    nonisolated static func widgetSmallCircleDiameter(availableHeight: CGFloat, hasRain: Bool, hasLongCity: Bool, isStale: Bool) -> CGFloat {
        let preferred: CGFloat = isStale || hasLongCity || hasRain ? 84 : 100
        var reservedForText: CGFloat = 42
        if hasRain { reservedForText += 28 }
        if hasLongCity { reservedForText += 15 }
        if isStale { reservedForText += 16 }
        return Swift.max(36, Swift.min(preferred, availableHeight - 16 - reservedForText))
    }

    nonisolated static func widgetMediumCircleDiameter(availableHeight: CGFloat, hasRain: Bool, hasLongCity: Bool) -> CGFloat {
        let preferred: CGFloat = hasRain ? 80 : 102
        var reservedForText: CGFloat = 38
        if hasRain { reservedForText += 26 }
        if hasLongCity { reservedForText += 14 }
        return Swift.max(36, Swift.min(preferred, availableHeight - 24 - reservedForText))
    }
}
