import XCTest
@testable import Weather

final class MicroMotionTests: XCTestCase {

    func test_staggerDelay_growsAndCaps() {
        XCTAssertEqual(MicroMotion.staggerDelay(index: 0), 0, accuracy: 0.001)
        XCTAssertEqual(MicroMotion.staggerDelay(index: 4), 0.18, accuracy: 0.001)
        XCTAssertEqual(MicroMotion.staggerDelay(index: 40), MicroMotion.staggerDelay(index: 11), accuracy: 0.001)
        XCTAssertEqual(MicroMotion.staggerDelay(index: -3), 0, accuracy: 0.001)
    }

    func test_countUpStart_belowTargetAndSafe() {
        XCTAssertEqual(MicroMotion.countUpStart(target: 22, span: 8), 14, accuracy: 0.001)
        XCTAssertEqual(MicroMotion.countUpStart(target: -2, span: 8), -10, accuracy: 0.001)
        XCTAssertEqual(MicroMotion.countUpStart(target: .nan, span: 8), 0, accuracy: 0.001)
    }

    func test_foregroundRefresh_onlyWhenStaleBeyondThirtyMinutes() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertFalse(WeatherLayoutMetrics.shouldRefreshOnForeground(updatedAt: nil, now: now))
        XCTAssertFalse(WeatherLayoutMetrics.shouldRefreshOnForeground(updatedAt: now.addingTimeInterval(-29 * 60), now: now))
        XCTAssertFalse(WeatherLayoutMetrics.shouldRefreshOnForeground(updatedAt: now.addingTimeInterval(-30 * 60), now: now))
        XCTAssertTrue(WeatherLayoutMetrics.shouldRefreshOnForeground(updatedAt: now.addingTimeInterval(-31 * 60), now: now))
        XCTAssertTrue(WeatherLayoutMetrics.shouldRefreshOnForeground(updatedAt: now.addingTimeInterval(600), now: now))
    }

    func test_currentCircleDiameter_cappedByAvailableWidth() {
        XCTAssertEqual(WeatherLayoutMetrics.currentCircleDiameter(availableWidth: 327, isAccessibilitySize: false), 200)
        XCTAssertEqual(WeatherLayoutMetrics.currentCircleDiameter(availableWidth: 272, isAccessibilitySize: true), 240)
        XCTAssertEqual(WeatherLayoutMetrics.currentCircleDiameter(availableWidth: 272, isAccessibilitySize: false), 200)
        XCTAssertEqual(WeatherLayoutMetrics.currentCircleDiameter(availableWidth: 180, isAccessibilitySize: true), 148)
    }

    func test_hourlyChipMinWidth_growsAtAccessibilitySizes() {
        XCTAssertEqual(WeatherLayoutMetrics.hourlyChipMinWidth(isAccessibilitySize: false), 64)
        XCTAssertGreaterThan(WeatherLayoutMetrics.hourlyChipMinWidth(isAccessibilitySize: true), 64)
    }

    func test_widgetSmallCircle_shrinksToFitWorstCase() {
        let diameter = WeatherLayoutMetrics.widgetSmallCircleDiameter(
            availableHeight: 158, hasRain: true, hasLongCity: true, isStale: true
        )
        XCTAssertLessThan(diameter, 52)
        XCTAssertGreaterThanOrEqual(diameter, 36)
        XCTAssertLessThanOrEqual(diameter + 12 + 42 + 28 + 15 + 16, 158)
        XCTAssertEqual(
            WeatherLayoutMetrics.widgetSmallCircleDiameter(availableHeight: 158, hasRain: false, hasLongCity: false, isStale: false),
            100
        )
    }

    func test_widgetMediumCircle_isLargerAndStillFitsText() {
        XCTAssertEqual(
            WeatherLayoutMetrics.widgetMediumCircleDiameter(availableHeight: 170, hasRain: false, hasLongCity: false),
            102
        )
        XCTAssertEqual(
            WeatherLayoutMetrics.widgetMediumCircleDiameter(availableHeight: 170, hasRain: true, hasLongCity: false),
            80
        )
        let worst = WeatherLayoutMetrics.widgetMediumCircleDiameter(availableHeight: 155, hasRain: true, hasLongCity: true)
        XCTAssertLessThanOrEqual(worst + 24 + 38 + 26 + 14, 155)
        XCTAssertGreaterThanOrEqual(worst, 36)
    }

    func test_accentSmallText_meetsSmallTextContrastInLightAndDark() {
        XCTAssertGreaterThanOrEqual(contrastRatio(Neu.accentSmallTextLightHex, 0xEEF3F8), 4.5)
        XCTAssertGreaterThanOrEqual(contrastRatio(Neu.accentSmallTextDarkHex, 0x101B2D), 4.5)
    }

    private func contrastRatio(_ foreground: UInt32, _ background: UInt32) -> Double {
        func luminance(_ hex: UInt32) -> Double {
            let channels = [16, 8, 0].map { shift -> Double in
                let value = Double((hex >> shift) & 0xFF) / 255
                return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
        }
        let first = luminance(foreground)
        let second = luminance(background)
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    func test_dayAndMapSoftUIIntensity_visibleAboveBase() {
        XCTAssertGreaterThan(NeuLayout.dayCardIntensity, 2)
        XCTAssertGreaterThan(NeuLayout.cardIntensity, 2)
        XCTAssertLessThan(Neu.shadowOpacity * NeuLayout.dayCardIntensity, 0.45)
        XCTAssertGreaterThan(Neu.shadowRadiusFactor, 0.5)
        XCTAssertGreaterThan(Neu.shadowOffsetFactor, 0.3)
    }
}
