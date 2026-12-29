import XCTest
@testable import Weather

@MainActor
final class WeatherToggleTests: XCTestCase {

    func test_togglePalette_onTrackIsCyanInLightAndDark() {
        XCTAssertEqual(NeuTogglePalette.trackHex(isOn: true, dark: false), 0x0F7C9C)
        XCTAssertEqual(NeuTogglePalette.trackHex(isOn: true, dark: true), 0x36C5E0)
        XCTAssertNotEqual(
            NeuTogglePalette.trackHex(isOn: true, dark: false),
            NeuTogglePalette.trackHex(isOn: false, dark: false)
        )
    }

    func test_togglePalette_offTrackAndThumbStayVisibleInLight() {
        XCTAssertEqual(NeuTogglePalette.trackHex(isOn: false, dark: false), 0xD7E3EE)
        XCTAssertEqual(NeuTogglePalette.thumbHex(dark: false), 0xFFFFFF)
        XCTAssertNotEqual(
            NeuTogglePalette.trackHex(isOn: false, dark: false),
            NeuTogglePalette.thumbHex(dark: false)
        )
    }

}
