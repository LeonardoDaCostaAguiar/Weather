import SwiftUI

struct SplashScreenView: View {
    @State private var isActive = false
    @State private var pulseEffect = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appearance = WeatherSettingsStore.appearance

    var body: some View {
        if isActive {
            WeatherView()
        } else {
            ZStack {
                Neu.background
                    .ignoresSafeArea()

                VStack(spacing: 32) {
                    ZStack {
                        Circle()
                            .fill(Neu.background)
                            .frame(width: 160, height: 160)
                            .neuSurface(.inset, in: .circle, depth: 6)

                        ZStack(alignment: .bottomTrailing) {
                            Image(systemName: "sun.max.fill")
                                .font(.system(size: 64))
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(Neu.sunFill)
                                .offset(x: -12, y: -10)
                                .scaleEffect(reduceMotion ? 1 : (pulseEffect ? 1.05 : 0.95))
                                .animation(reduceMotion ? nil : .easeInOut(duration: 2.0).repeatForever(autoreverses: true), value: pulseEffect)

                            Image(systemName: "cloud.fill")
                                .font(.system(size: 50))
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(Neu.cloud)
                                .offset(x: 14, y: 12)
                        }
                    }

                    VStack(spacing: 8) {
                        Text("Weather")
                            .font(.ubuntu(.bold, size: 32))
                            .foregroundStyle(Neu.textPrimary)
                            .tracking(0.5)

                        Text(WeatherLocalization.string("weather.splash.tagline"))
                            .font(.ubuntu(.regular, size: 14))
                            .foregroundStyle(Neu.textSecondary)
                            .multilineTextAlignment(.center)
                    }

                    ProgressView()
                        .tint(Neu.accent)
                        .accessibilityHidden(true)
                        .scaleEffect(1.1)
                        .padding(.top, 12)
                }
                .padding(24)
                .accessibilityHidden(true)
            }
            .preferredColorScheme(appearance.colorScheme)
            .task {
                pulseEffect = !reduceMotion
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                if reduceMotion {
                    isActive = true
                } else {
                    withAnimation(.easeInOut(duration: 0.5)) {
                        isActive = true
                    }
                }
            }
        }
    }
}

