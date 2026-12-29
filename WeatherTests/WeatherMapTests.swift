import MapKit
import XCTest
@testable import Weather

@MainActor
final class WeatherMapTests: XCTestCase {

    func test_mapTarget_acceptsValidCoordinates() {
        let target = MapTarget(latitude: -22.9056, longitude: -47.0608)

        XCTAssertEqual(target?.latitude, -22.9056)
        XCTAssertEqual(target?.longitude, -47.0608)
        XCTAssertEqual(target?.region.center.latitude, -22.9056)
    }

    func test_mapTarget_rejectsMissingOrInvalidCoordinates() {
        XCTAssertNil(MapTarget(latitude: nil, longitude: -47.0608))
        XCTAssertNil(MapTarget(latitude: -22.9056, longitude: nil))
        XCTAssertNil(MapTarget(latitude: 91, longitude: 0))
        XCTAssertNil(MapTarget(latitude: 0, longitude: 181))
        XCTAssertNil(MapTarget(latitude: .nan, longitude: 0))
        XCTAssertNil(MapTarget(latitude: 0, longitude: .infinity))
    }

    func test_mapTarget_acceptsBoundaryCoordinates() {
        XCTAssertNotNil(MapTarget(latitude: 90, longitude: 180))
        XCTAssertNotNil(MapTarget(latitude: -90, longitude: -180))
        XCTAssertNil(MapTarget(latitude: -90.0001, longitude: 0))
        XCTAssertNil(MapTarget(latitude: 0, longitude: -180.0001))
    }
}
