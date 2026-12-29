import SwiftUI

@main
struct WeatherApp: App {
    var body: some Scene {
        WindowGroup {
            SplashScreenView()
        }
        .backgroundTask(.appRefresh(RainAlertService.inmetBackgroundTaskIdentifier)) {
            await RainAlertService().runInmetBackgroundRefresh()
        }
    }
}
