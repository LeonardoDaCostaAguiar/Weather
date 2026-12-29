import BackgroundTasks
import Foundation
import UserNotifications

@MainActor
final class RainAlertService {
    nonisolated static let thresholdKey = "rain-alert-threshold"
    nonisolated static let enabledKey = "rain-alert-enabled"
    nonisolated static let alertedKey = "rain-alert-alerted-periods"
    nonisolated static let inmetEnabledKey = "inmet-alert-enabled"
    nonisolated static let inmetNotifiedKey = "inmet-alert-notified"
    nonisolated static let inmetBackgroundTaskIdentifier = "weather.br.com.Weather.inmet-refresh"
    nonisolated static let maximumInmetNotificationsPerFetch = 3

    private let defaults: UserDefaults?
    private let requestAuthorization: @MainActor () async -> Bool
    private let isAuthorized: @MainActor () async -> Bool
    private let scheduleNotification: @MainActor (String, String, String, TimeInterval) async throws -> Void

    init(defaults: UserDefaults? = UserDefaults(suiteName: WidgetWeatherSnapshot.appGroupIdentifier),
         requestAuthorization: @escaping @MainActor () async -> Bool = {
             (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
         },
         isAuthorized: @escaping @MainActor () async -> Bool = {
             let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
             return status == .authorized || status == .provisional
         },
         scheduleNotification: @escaping @MainActor (String, String, String, TimeInterval) async throws -> Void = { identifier, title, body, delay in
             let content = UNMutableNotificationContent()
             content.title = title
             content.body = body
             content.sound = .default
             let trigger = UNTimeIntervalNotificationTrigger(timeInterval: Swift.max(delay, 1), repeats: false)
             let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
             try await UNUserNotificationCenter.current().add(request)
         }) {
        self.defaults = defaults
        self.requestAuthorization = requestAuthorization
        self.isAuthorized = isAuthorized
        self.scheduleNotification = scheduleNotification
    }

    var isEnabled: Bool {
        get { defaults?.bool(forKey: Self.enabledKey) ?? false }
        set { defaults?.set(newValue, forKey: Self.enabledKey) }
    }

    var threshold: Double {
        get {
            let stored = defaults?.double(forKey: Self.thresholdKey) ?? 0
            return stored > 0 ? Swift.min(Swift.max(stored, 0.3), 0.95) : RainAlertPlanner.defaultThreshold
        }
        set {
            let clamped = newValue.isFinite ? Swift.min(Swift.max(newValue, 0.3), 0.95) : RainAlertPlanner.defaultThreshold
            defaults?.set(clamped, forKey: Self.thresholdKey)
        }
    }

    func requestPermission() async -> Bool {
        let granted = await requestAuthorization()
        isEnabled = granted
        return granted
    }

    var isInmetEnabled: Bool {
        get { defaults?.bool(forKey: Self.inmetEnabledKey) ?? false }
        set { defaults?.set(newValue, forKey: Self.inmetEnabledKey) }
    }

    func requestInmetPermission() async -> Bool {
        let granted = await requestAuthorization()
        isInmetEnabled = granted
        if granted {
            Self.scheduleInmetBackgroundRefresh()
        }
        return granted
    }

    static func inmetNotificationKey(cityName: String, alertID: Int) -> String {
        "\(cityName)|\(alertID)"
    }

    static func inmetAlertsToNotify(_ alerts: [InmetAlert], cityName: String,
                                    alreadyNotified: Set<String>, now: Date) -> [InmetAlert] {
        alerts
            .filter { $0.severityRank >= 1 && $0.endsAt > now }
            .filter { !alreadyNotified.contains(inmetNotificationKey(cityName: cityName, alertID: $0.id)) }
            .sorted { ($0.severityRank, $0.endsAt) > ($1.severityRank, $1.endsAt) }
            .prefix(maximumInmetNotificationsPerFetch)
            .map { $0 }
    }

    func notifyInmetAlerts(_ alerts: [InmetAlert], cityName: String, now: Date = Date()) async {
        guard isInmetEnabled else { return }
        guard await isAuthorized() else { return }
        let notified = Set(defaults?.stringArray(forKey: Self.inmetNotifiedKey) ?? [])
        let pending = Self.inmetAlertsToNotify(alerts, cityName: cityName, alreadyNotified: notified, now: now)
        guard !pending.isEmpty else { return }
        var updated = notified
        for alert in pending {
            let title = String(
                format: WeatherLocalization.string("weather.inmet.notification.title"),
                locale: WeatherSettingsStore.language.locale,
                cityName, alert.event
            )
            let risk = alert.risks.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let body = risk.isEmpty ? alert.severity : "\(alert.severity). \(risk)"
            do {
                try await scheduleNotification(
                    "inmet-alert-\(cityName)-\(alert.id)",
                    title,
                    body,
                    1
                )
                updated.insert(Self.inmetNotificationKey(cityName: cityName, alertID: alert.id))
            } catch {
                continue
            }
        }
        guard updated != notified else { return }
        defaults?.set(Array(updated.sorted().suffix(256)), forKey: Self.inmetNotifiedKey)
    }

    nonisolated static func scheduleInmetBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: inmetBackgroundTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 60 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    func runInmetBackgroundRefresh() async {
        Self.scheduleInmetBackgroundRefresh()
        guard isInmetEnabled,
              let snapshot = WidgetWeatherStore.load(),
              let latitude = snapshot.latitude,
              let longitude = snapshot.longitude,
              InmetAlerts.isInBrazil(latitude: latitude, longitude: longitude) else { return }
        let place = Location(name: snapshot.cityName, latitude: latitude, longitude: longitude, country: nil)
        guard let alerts = try? await WeatherService().fetchInmetAlerts(at: place) else { return }
        await notifyInmetAlerts(alerts, cityName: snapshot.cityName)
    }

    func scheduleAlerts(for forecast: RainConfidenceForecast, cityName: String, now: Date = Date()) async {
        guard isEnabled else { return }
        guard await isAuthorized() else { return }
        let alerted = Set(defaults?.stringArray(forKey: Self.alertedKey) ?? [])
        let prefix = cityName + "|"
        let alertedStarts = Set(alerted.filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) })
        let plans = RainAlertPlanner.plans(
            in: forecast,
            threshold: threshold,
            alreadyAlerted: alertedStarts,
            now: now
        )
        guard !plans.isEmpty else { return }
        let title = String(
            format: WeatherLocalization.string("weather.rain.alert.title"),
            locale: WeatherSettingsStore.language.locale,
            cityName
        )
        var updated = alerted
        for plan in plans {
            do {
                try await scheduleNotification(
                    "rain-alert-\(cityName)-\(plan.period.start)",
                    title,
                    plan.period.summaryText,
                    plan.triggerDelay
                )
                updated.insert(prefix + plan.period.start)
            } catch {
                continue
            }
        }
        guard updated != alerted else { return }
        defaults?.set(Self.prunedAlerted(updated, now: now), forKey: Self.alertedKey)
    }

    static func prunedAlerted(_ alerted: Set<String>, now: Date) -> [String] {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let cutoff = formatter.string(from: now.addingTimeInterval(-7 * 24 * 3_600))
        let recent = alerted.filter { entry in
            guard let separator = entry.lastIndex(of: "|") else { return false }
            let start = entry[entry.index(after: separator)...]
            return String(start.prefix(10)) >= cutoff
        }
        return Array(recent.sorted().suffix(128))
    }
}
