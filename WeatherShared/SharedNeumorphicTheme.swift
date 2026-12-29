import SwiftUI
import UIKit

enum Neu {
    static let backgroundLightHex: UInt32 = 0xEEF3F8
    static let backgroundDarkHex: UInt32 = 0x101B2D
    static let background = Color(light: backgroundLightHex, dark: backgroundDarkHex)

    static func backgroundHex(for appearance: AppAppearance) -> UInt32? {
        switch appearance {
        case .system: nil
        case .light: backgroundLightHex
        case .dark: backgroundDarkHex
        }
    }

    static func widgetBackground(for appearance: AppAppearance) -> Color {
        guard let hex = backgroundHex(for: appearance) else { return background }
        return Color(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
    static let shadowDark = Color(light: 0x8CA6BB, dark: 0x03080F)
    static let shadowLight = Color(light: 0xFFFFFF, dark: 0x3D5C85)
    static let textPrimary = Color(light: 0x101B2D, dark: 0xEEF3F8)
    static let textSecondary = Color(light: 0x4E6B80, dark: 0x8FA8C0)
    static let accent = Color(light: 0x12809C, dark: 0x36C5E0)
    static let rain = Color(light: 0x12809C, dark: 0x36C5E0)
    static let sun = Color(light: 0x9A5200, dark: 0xFFB347)
    static let sunFill = Color(light: 0xFFC400, dark: 0xFFD54F)
    static let cloud = Color(light: 0x2F7FA8, dark: 0x36C5E0)
    static let shadowOpacity = 0.154
    static let shadowOffsetFactor: CGFloat = 0.34
    static let shadowRadiusFactor: CGFloat = 0.58
    static let innerShadowWidthFactor: CGFloat = 0.30
    static let innerShadowBlurFactor: CGFloat = 0.30
}

enum NeuLayout {
    static let pagePadding: CGFloat = 24
    static let sectionSpacing: CGFloat = 24
    static let cardPadding: CGFloat = 24
    static let settingsCardSpacing: CGFloat = 16
    static let settingsDetailLineSpacing: CGFloat = 7
    static let gridSpacing: CGFloat = 12
    static let cardRadius: CGFloat = 24
    static let dayCardRadius: CGFloat = 18
    static let dayCardDepth: CGFloat = 10
    static let dayCardIntensity: Double = 2.73
    static let cardIntensity: Double = 2.73
    static let dayCardSpacing: CGFloat = 8
    static let dayCardAppHeight: CGFloat = 196
    static let detailCardHeight: CGFloat = 136
    static let dayCardMediumMaxHeight: CGFloat = 146
    static let dayCardMediumSlots = 4
    static let dayCardMediumCurrentWidth: CGFloat = 110
    static let dayCardMediumSectionSpacing: CGFloat = 8
    static let dayCardMediumPadding: CGFloat = 8

    static func mediumDayCardSize(availableWidth: CGFloat, availableHeight: CGFloat) -> CGSize {
        let spacingTotal = dayCardSpacing * CGFloat(dayCardMediumSlots - 1)
        let reserved = dayCardMediumPadding * 2 + dayCardMediumCurrentWidth + dayCardMediumSectionSpacing + spacingTotal
        let width = Swift.max(40, (availableWidth - reserved) / CGFloat(dayCardMediumSlots))
        let height = Swift.max(72, Swift.min(dayCardMediumMaxHeight, availableHeight - dayCardMediumPadding * 2))
        return CGSize(width: width, height: height)
    }

    struct MediumDayContentMetrics: Equatable {
        let weekdaySize: CGFloat
        let iconSize: CGFloat
        let iconHeight: CGFloat
        let temperatureSize: CGFloat
        let rainSize: CGFloat
        let detailSize: CGFloat
        let spacing: CGFloat

        var contentHeight: CGFloat {
            let lineFactor: CGFloat = 1.25
            return weekdaySize * lineFactor
                + iconHeight
                + temperatureSize * lineFactor * 2
                + rainSize * lineFactor
                + detailSize * lineFactor * 2
                + spacing * 6
        }
    }

    static func mediumDayContentMetrics(cardHeight: CGFloat) -> MediumDayContentMetrics {
        let baseContentHeight: CGFloat = 123.75
        let scale = Swift.min(1.18, Swift.max(0.78, (cardHeight - 12) / baseContentHeight))
        return MediumDayContentMetrics(
            weekdaySize: 11 * scale,
            iconSize: 15 * scale,
            iconHeight: 18 * scale,
            temperatureSize: 11 * scale,
            rainSize: 11 * scale,
            detailSize: 9.5 * scale,
            spacing: 4.5 * scale
        )
    }
}

extension Font {
    static func ubuntu(_ style: UbuntuStyle, size: CGFloat, relativeTo textStyle: Font.TextStyle? = nil) -> Font {
        .custom(style.filename, size: size, relativeTo: textStyle ?? Self.textStyle(for: size))
    }

    static func ubuntuFixed(_ style: UbuntuStyle, size: CGFloat) -> Font {
        .custom(style.filename, fixedSize: size)
    }

    private static func textStyle(for size: CGFloat) -> Font.TextStyle {
        switch size {
        case ..<12: .caption
        case ..<14: .footnote
        case ..<16: .subheadline
        case ..<18: .body
        case ..<21: .headline
        case ..<25: .title2
        default: .largeTitle
        }
    }

    enum UbuntuStyle {
        case light, regular, medium, bold
        var filename: String {
            switch self {
            case .light: "Ubuntu-Light"
            case .regular: "Ubuntu-Regular"
            case .medium: "Ubuntu-Medium"
            case .bold: "Ubuntu-Bold"
            }
        }
    }
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}

extension AnyShape {
    static var card: AnyShape { AnyShape(RoundedRectangle(cornerRadius: NeuLayout.cardRadius, style: .continuous)) }
    static var dayCard: AnyShape { AnyShape(RoundedRectangle(cornerRadius: NeuLayout.dayCardRadius, style: .continuous)) }
    static var circle: AnyShape { AnyShape(Circle()) }
    static var capsule: AnyShape { AnyShape(Capsule()) }
}

enum NeuStyle { case raised, inset }

struct NeuSurface: View {
    var style: NeuStyle
    var shape: AnyShape
    var depth: CGFloat = 8
    var intensity: Double = 1

    var body: some View {
        switch style {
        case .raised:
            shape.fill(Neu.background)
                .shadow(color: Neu.shadowDark.opacity(Neu.shadowOpacity * intensity), radius: depth * Neu.shadowRadiusFactor, x: depth * Neu.shadowOffsetFactor, y: depth * Neu.shadowOffsetFactor)
                .shadow(color: Neu.shadowLight.opacity(Neu.shadowOpacity * intensity), radius: depth * Neu.shadowRadiusFactor, x: -depth * Neu.shadowOffsetFactor, y: -depth * Neu.shadowOffsetFactor)
        case .inset:
            shape.fill(Neu.background)
                .overlay(innerShadow(Neu.shadowDark.opacity(Neu.shadowOpacity * intensity), direction: 1))
                .overlay(innerShadow(Neu.shadowLight.opacity(Neu.shadowOpacity * intensity), direction: -1))
        }
    }

    private func innerShadow(_ color: Color, direction: CGFloat) -> some View {
        shape.stroke(color, lineWidth: depth * Neu.innerShadowWidthFactor)
            .blur(radius: depth * Neu.innerShadowBlurFactor)
            .offset(x: direction * depth * Neu.shadowOffsetFactor, y: direction * depth * Neu.shadowOffsetFactor)
            .mask(shape)
    }
}

extension View {
    func neuSurface(_ style: NeuStyle, in shape: AnyShape = .card, depth: CGFloat = 8, intensity: Double = 1) -> some View {
        background { NeuSurface(style: style, shape: shape, depth: depth, intensity: intensity) }
    }
}
