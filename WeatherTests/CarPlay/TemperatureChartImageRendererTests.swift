import XCTest
@testable import Weather

@MainActor
final class TemperatureChartImageRendererTests: XCTestCase {

    private func day(_ id: String, _ weekday: String, max: Double, min: Double) -> DayForecast {
        DayForecast(id: id, weekday: weekday, condition: .clear, max: max, min: min)
    }

    private var fiveDays: [DayForecast] {
        [
            day("2026-11-09", "Segunda-Feira", max: 29, min: 18),
            day("2026-11-10", "Terça-Feira", max: 27, min: 18),
            day("2026-11-11", "Quarta-Feira", max: 23, min: 17),
            day("2026-11-12", "Quinta-Feira", max: 25, min: 16),
            day("2026-11-13", "Sexta-Feira", max: 30, min: 18)
        ]
    }

    private var size: CGSize { CGSize(width: 900, height: 420) }

    private func positions(for days: [DayForecast]) -> [TemperatureChartImageRenderer.ChartPoint] {
        let data = TemperatureChartData(days: days, locale: Locale(identifier: "pt-BR"))
        return TemperatureChartImageRenderer.pointPositions(for: data, in: size)
    }

    func test_image_isNilForEmptyDays() {
        XCTAssertNil(TemperatureChartImageRenderer.image(for: []))
    }

    func test_image_hasRequestedSize() {
        let image = TemperatureChartImageRenderer.image(for: fiveDays, size: size)

        XCTAssertNotNil(image)
        XCTAssertEqual(image?.size, size)
    }

    func test_pointPositions_hasTwoPointsPerDay() {
        XCTAssertEqual(positions(for: fiveDays).count, 10)
    }

    func test_pointPositions_maxIsAboveMinForSameDay() {
        let points = positions(for: fiveDays)
        let maxPoints = points.filter { $0.series == TemperatureChartData.highSeries }
        let minPoints = points.filter { $0.series == TemperatureChartData.lowSeries }

        XCTAssertEqual(maxPoints.count, 5)
        XCTAssertEqual(minPoints.count, 5)
        for (maxPoint, minPoint) in zip(maxPoints, minPoints) {
            XCTAssertLessThan(maxPoint.y, minPoint.y)
            XCTAssertEqual(maxPoint.x, minPoint.x)
        }
    }

    func test_pointPositions_xIncreasesWithDayWithinCanvas() {
        let points = positions(for: fiveDays)
        let xs = points.filter { $0.series == TemperatureChartData.highSeries }.map(\.x)

        XCTAssertEqual(xs, xs.sorted())
        XCTAssertGreaterThan(xs.first ?? 0, 0)
        XCTAssertLessThan(xs.last ?? size.width, size.width)
    }

    func test_pointPositions_singleDaySharesXWithoutNaN() {
        let points = positions(for: [day("2026-11-08", "Domingo", max: 28, min: 18)])

        XCTAssertEqual(points.count, 2)
        XCTAssertEqual(points[0].x, points[1].x)
        XCTAssertFalse(points.contains { $0.x.isNaN || $0.y.isNaN })
    }

    func test_pointPositions_equalTemperaturesDoNotProduceNaN() {
        let days = [
            day("2026-11-08", "Domingo", max: 25, min: 25),
            day("2026-11-09", "Segunda-Feira", max: 25, min: 25),
            day("2026-11-10", "Terça-Feira", max: 25, min: 25)
        ]

        XCTAssertFalse(positions(for: days).contains { $0.x.isNaN || $0.y.isNaN })
    }
}
