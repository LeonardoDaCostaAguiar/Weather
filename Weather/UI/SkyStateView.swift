import SwiftUI

struct SkyStateView: View {
    let state: SkyState
    let fallbackSymbol: String
    let fallbackTint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var entered = false
    @State private var looping = false

    private var cloudFill: Color {
        state.isNight ? Color(light: 0x5B7FA6, dark: 0x33465E) : Color(light: 0x8FB4D8, dark: 0x5B7FA6)
    }

    private var moonFill: Color {
        Color(light: 0x8FA8C0, dark: 0xE8ECF2)
    }

    var body: some View {
        ZStack {
            if state == .other {
                Image(systemName: fallbackSymbol)
                    .font(.system(size: 40))
                    .symbolRenderingMode(.multicolor)
                    .foregroundStyle(fallbackTint)
                    .scaleEffect(entered ? 1 : 0.7)
                    .opacity(entered ? 1 : 0)
            } else {
                sun
                moon
                cloud
                if state.isRaining {
                    drops
                }
            }
        }
        .frame(width: 76, height: 60)
        .accessibilityHidden(true)
        .task {
            if reduceMotion {
                entered = true
                return
            }
            withAnimation(.spring(duration: 0.9, bounce: 0.25)) {
                entered = true
            }
            try? await Task.sleep(for: .seconds(0.95))
            guard !Task.isCancelled else { return }
            looping = true
        }
    }

    private var sunVisible: Bool {
        state == .clearDay || state == .cloudy || state == .rain || !entered
    }

    private var sun: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { index in
                Capsule()
                    .fill(Neu.sunFill)
                    .frame(width: 3, height: 8)
                    .offset(y: -21)
                    .rotationEffect(.degrees(Double(index) * 45))
            }
            Circle()
                .fill(Neu.sunFill)
                .frame(width: 30, height: 30)
        }
        .offset(x: sunOffsetX, y: sunOffsetY)
        .scaleEffect(sunScale)
        .opacity(sunVisible ? sunOpacity : 0)
        .animation(looping && !reduceMotion ? .easeInOut(duration: 2.4).repeatForever(autoreverses: true) : nil, value: looping)
    }

    private var sunOffsetX: CGFloat {
        switch state {
        case .cloudy, .cloudyNight, .rain, .rainNight:
            entered ? -16 : 0
        default:
            0
        }
    }

    private var sunOffsetY: CGFloat {
        if state.isNight {
            return entered ? 22 : -6
        }
        return entered ? -6 : 10
    }

    private var sunScale: CGFloat {
        if state.isNight {
            return entered ? 0.65 : 1
        }
        let base: CGFloat = entered ? 1 : 0.6
        return looping && state == .clearDay ? base * 1.06 : base
    }

    private var sunOpacity: Double {
        switch state {
        case .rain:
            entered ? 0.3 : 0.85
        case .cloudy:
            entered ? 0.55 : 0.9
        default:
            1
        }
    }

    private var moon: some View {
        ZStack {
            Circle()
                .fill(moonFill)
                .frame(width: 30, height: 30)
            Circle()
                .fill(Neu.background)
                .frame(width: 26, height: 26)
                .offset(x: 10, y: -4)
        }
        .offset(x: state == .clearNight ? 0 : 16, y: entered ? -6 : 14)
        .rotationEffect(.degrees(entered ? 0 : -30))
        .opacity(state.isNight && entered ? 1 : 0)
    }

    private var cloud: some View {
        ZStack {
            Capsule()
                .fill(cloudFill)
                .frame(width: 54, height: 22)
            Circle()
                .fill(cloudFill)
                .frame(width: 30, height: 30)
                .offset(x: -10, y: -11)
            Circle()
                .fill(cloudFill)
                .frame(width: 22, height: 22)
                .offset(x: 12, y: -8)
        }
        .offset(x: cloudOffsetX, y: state.isRaining && entered ? 2 : 10)
        .scaleEffect(state.isRaining && entered ? 1.08 : 1)
        .opacity(state == .clearDay || state == .clearNight ? 0 : 1)
        .animation(looping && !reduceMotion ? .easeInOut(duration: 3.2).repeatForever(autoreverses: true) : nil, value: looping)
    }

    private var cloudOffsetX: CGFloat {
        let drift: CGFloat = looping ? 3 : -3
        return entered ? drift : -14
    }

    private var drops: some View {
        HStack(spacing: 11) {
            ForEach(0..<3, id: \.self) { index in
                RainDropView(delay: Double(index) * 0.28, active: looping && !reduceMotion)
            }
        }
        .offset(y: 21)
        .opacity(entered ? 1 : 0)
    }
}

private struct RainDropView: View {
    let delay: Double
    let active: Bool

    @State private var falling = false

    var body: some View {
        Capsule()
            .fill(Neu.rain)
            .frame(width: 3, height: 11)
            .offset(y: falling ? 7 : 0)
            .opacity(falling ? 0.15 : 1)
            .task(id: active) {
                guard active else {
                    falling = false
                    return
                }
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                withAnimation(.easeIn(duration: 0.85).repeatForever(autoreverses: false)) {
                    falling = true
                }
            }
    }
}
