import SwiftUI

extension Neu {
    static let accentSmallTextLightHex: UInt32 = 0x0E6E8C
    static let accentSmallTextDarkHex: UInt32 = 0x36C5E0
    static let accentSmallText = Color(light: accentSmallTextLightHex, dark: accentSmallTextDarkHex)
}

struct NeuContrastBorderModifier: ViewModifier {
    var shape: AnyShape = .card

    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    func body(content: Content) -> some View {
        content.overlay {
            if colorSchemeContrast == .increased {
                shape.stroke(Neu.textPrimary.opacity(0.85), lineWidth: 1.5)
            } else if differentiateWithoutColor {
                shape.stroke(Neu.textSecondary.opacity(0.8), lineWidth: 1)
            }
        }
    }
}

extension View {
    func neuContrastBorder(in shape: AnyShape = .card) -> some View {
        modifier(NeuContrastBorderModifier(shape: shape))
    }
}

struct NeuButtonStyle: ButtonStyle {
    var shape: AnyShape = .card
    var depth: CGFloat = 6

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(shape)
            .neuSurface(configuration.isPressed ? .inset : .raised, in: shape, depth: depth)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: configuration.isPressed)
    }
}


enum NeuTogglePalette {
    static func trackHex(isOn: Bool, dark: Bool) -> UInt32 {
        if isOn {
            return dark ? 0x36C5E0 : 0x0F7C9C
        }
        return dark ? 0x16263D : 0xD7E3EE
    }

    static func thumbHex(dark: Bool) -> UInt32 {
        dark ? 0xEEF3F8 : 0xFFFFFF
    }

    static func track(isOn: Bool, dark: Bool) -> Color {
        Color(hex: trackHex(isOn: isOn, dark: dark))
    }

    static func thumb(dark: Bool) -> Color {
        Color(hex: thumbHex(dark: dark))
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

struct NeuToggleStyle: ToggleStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    func makeBody(configuration: Configuration) -> some View {
        Button {
            if reduceMotion {
                configuration.isOn.toggle()
            } else {
                withAnimation(.easeInOut(duration: 0.2)) {
                    configuration.isOn.toggle()
                }
            }
        } label: {
            HStack(spacing: 16) {
                configuration.label
                    .frame(maxWidth: .infinity, alignment: .leading)
                switchTrack(isOn: configuration.isOn)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(WeatherLocalization.string(configuration.isOn ? "weather.accessibility.on" : "weather.accessibility.off"))
        .accessibilityAddTraits(.isToggle)
    }

    private func switchTrack(isOn: Bool) -> some View {
        let dark = colorScheme == .dark
        return ZStack {
            Capsule()
                .fill(NeuTogglePalette.track(isOn: isOn, dark: dark))
                .overlay {
                    if !isOn {
                        grooveShadow(Neu.shadowDark.opacity(Neu.shadowOpacity), direction: 1)
                        grooveShadow(Neu.shadowLight.opacity(Neu.shadowOpacity), direction: -1)
                    }
                }
                .overlay {
                    Capsule()
                        .stroke(trackBorderColor(isOn: isOn), lineWidth: colorSchemeContrast == .increased ? 1.5 : 1)
                }
            Circle()
                .fill(NeuTogglePalette.thumb(dark: dark))
                .overlay {
                    Circle()
                        .stroke(Neu.shadowDark.opacity(0.25), lineWidth: 1)
                }
                .overlay {
                    Circle()
                        .fill(isOn ? NeuTogglePalette.track(isOn: true, dark: dark) : Neu.textSecondary.opacity(0.45))
                        .frame(width: 8, height: 8)
                }
                .shadow(color: Neu.shadowDark.opacity(Neu.shadowOpacity), radius: NeuLayout.dayCardDepth * Neu.shadowRadiusFactor, x: NeuLayout.dayCardDepth * Neu.shadowOffsetFactor, y: NeuLayout.dayCardDepth * Neu.shadowOffsetFactor)
                .shadow(color: Neu.shadowLight.opacity(Neu.shadowOpacity), radius: NeuLayout.dayCardDepth * Neu.shadowRadiusFactor, x: -NeuLayout.dayCardDepth * Neu.shadowOffsetFactor, y: -NeuLayout.dayCardDepth * Neu.shadowOffsetFactor)
                .frame(width: 26, height: 26)
                .offset(x: isOn ? 11 : -11)
        }
        .frame(width: 54, height: 32)
        .accessibilityHidden(true)
    }

    private func trackBorderColor(isOn: Bool) -> Color {
        if colorSchemeContrast == .increased {
            return Neu.textPrimary.opacity(0.85)
        }
        if differentiateWithoutColor {
            return Neu.textSecondary.opacity(0.9)
        }
        return Neu.shadowDark.opacity(isOn ? 0.18 : 0.35)
    }

    private func grooveShadow(_ color: Color, direction: CGFloat) -> some View {
        Capsule()
            .stroke(color, lineWidth: NeuLayout.dayCardDepth * Neu.innerShadowWidthFactor)
            .blur(radius: NeuLayout.dayCardDepth * Neu.innerShadowBlurFactor)
            .offset(x: direction * NeuLayout.dayCardDepth * Neu.shadowOffsetFactor, y: direction * NeuLayout.dayCardDepth * Neu.shadowOffsetFactor)
            .mask(Capsule())
    }
}

enum MicroMotion {
    nonisolated static func staggerDelay(index: Int) -> Double {
        Double(Swift.min(Swift.max(index, 0), 11)) * 0.045
    }

    nonisolated static func countUpStart(target: Double, span: Double) -> Double {
        guard target.isFinite else { return 0 }
        return target - Swift.abs(span)
    }
}

struct NeuPressStyle: ButtonStyle {
    var shape: AnyShape = .card
    var depth: CGFloat = 8
    var intensity: Double = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(shape)
            .neuSurface(configuration.isPressed ? .inset : .raised, in: shape, depth: depth, intensity: intensity)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.72), value: configuration.isPressed)
    }
}
