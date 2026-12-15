import UIKit

struct TemperatureChartImageRenderer {

    struct ChartPoint: Equatable {
        let x: CGFloat
        let y: CGFloat
        let value: Double
        let label: String
        let series: String
    }

    static let defaultSize = CGSize(width: 900, height: 420)

    static let cardBackground = UIColor(red: 0.12, green: 0.13, blue: 0.17, alpha: 1)
    static let maxLineColor = UIColor(red: 1.0, green: 0.70, blue: 0.28, alpha: 1)
    static let minLineColor = UIColor(red: 0.56, green: 0.69, blue: 0.94, alpha: 1)
    static let labelColor = UIColor.white
    static let secondaryLabelColor = UIColor(white: 0.62, alpha: 1)

    static func image(for days: [DayForecast], size: CGSize = defaultSize) -> UIImage? {
        guard !days.isEmpty else { return nil }
        let data = TemperatureChartData(days: days)
        let points = pointPositions(for: data, in: size)
        guard !points.isEmpty else { return nil }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { context in
            drawBackground(in: context.cgContext, size: size)
            drawLegend(in: context.cgContext, size: size, data: data)
            drawLines(for: points, in: context.cgContext, data: data)
            drawPoints(for: points, in: context.cgContext, data: data)
            drawWeekdayLabels(for: points, in: context.cgContext, size: size, data: data)
        }
    }

    static func pointPositions(for data: TemperatureChartData, in size: CGSize) -> [ChartPoint] {
        let count = data.points.count
        guard count > 0 else { return [] }

        let legendHeight: CGFloat = 56
        let bottomLabelsHeight: CGFloat = 44
        let horizontalPadding: CGFloat = 64
        let topPadding: CGFloat = 24
        let plotTop = legendHeight + topPadding
        let plotBottom = size.height - bottomLabelsHeight
        let plotHeight = max(plotBottom - plotTop, 1)

        let uniqueLabels = orderedLabels(from: data.points)
        let step = uniqueLabels.count > 1 ? (size.width - 2 * horizontalPadding) / CGFloat(uniqueLabels.count - 1) : 0

        let span = data.yDomain.upperBound - data.yDomain.lowerBound
        let safeSpan = span > 0 ? span : 1

        return data.points.map { point in
            let dayIndex = uniqueLabels.firstIndex(of: point.label) ?? 0
            let x = horizontalPadding + CGFloat(dayIndex) * step
            let y = plotTop + CGFloat((data.yDomain.upperBound - point.value) / safeSpan) * plotHeight
            return ChartPoint(x: x, y: y, value: point.value, label: point.label, series: point.series)
        }
    }

    private static func orderedLabels(from points: [TemperatureChartData.Point]) -> [String] {
        var labels: [String] = []
        for point in points where !labels.contains(point.label) {
            labels.append(point.label)
        }
        return labels
    }

    private static func drawBackground(in context: CGContext, size: CGSize) {
        context.setFillColor(cardBackground.cgColor)
        let rect = CGRect(origin: .zero, size: size)
        let path = UIBezierPath(roundedRect: rect, cornerRadius: 28)
        path.fill()
    }

    private static func drawLegend(in context: CGContext, size: CGSize, data: TemperatureChartData) {
        let font = chartFont(bold: false, size: 26)
        let entries = [
            (text: TemperatureChartData.highSeries, color: maxLineColor),
            (text: TemperatureChartData.lowSeries, color: minLineColor)
        ]
        var x: CGFloat = 48
        for entry in entries {
            let dotRect = CGRect(x: x, y: 22, width: 16, height: 16)
            context.setFillColor(entry.color.cgColor)
            context.fillEllipse(in: dotRect)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: secondaryLabelColor
            ]
            let text = NSAttributedString(string: entry.text, attributes: attributes)
            let textSize = text.size()
            text.draw(at: CGPoint(x: x + 24, y: 16))
            x += 24 + textSize.width + 36
        }
    }

    private static func drawLines(for points: [ChartPoint], in context: CGContext, data: TemperatureChartData) {
        for series in [TemperatureChartData.highSeries, TemperatureChartData.lowSeries] {
            let seriesPoints = points.filter { $0.series == series }.map { CGPoint(x: $0.x, y: $0.y) }
            guard seriesPoints.count > 1 else { continue }
            let path = smoothPath(through: seriesPoints)
            context.setStrokeColor((series == TemperatureChartData.highSeries ? maxLineColor : minLineColor).cgColor)
            context.setLineWidth(6)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.addPath(path.cgPath)
            context.strokePath()
        }
    }

    private static func drawPoints(for points: [ChartPoint], in context: CGContext, data: TemperatureChartData) {
        let valueFont = chartFont(bold: true, size: 30)
        for point in points {
            let center = CGPoint(x: point.x, y: point.y)
            let color = point.series == TemperatureChartData.highSeries ? maxLineColor : minLineColor
            context.setFillColor(color.cgColor)
            context.fillEllipse(in: CGRect(x: center.x - 10, y: center.y - 10, width: 20, height: 20))

            let valueText = NSAttributedString(
                string: "\(Int(point.value.rounded()))°",
                attributes: [.font: valueFont, .foregroundColor: labelColor]
            )
            let valueSize = valueText.size()
            let valueY = point.series == TemperatureChartData.highSeries
                ? center.y - 10 - 12 - valueSize.height
                : center.y + 10 + 12
            valueText.draw(at: CGPoint(x: center.x - valueSize.width / 2, y: valueY))
        }
    }

    private static func drawWeekdayLabels(for points: [ChartPoint], in context: CGContext, size: CGSize, data: TemperatureChartData) {
        let font = chartFont(bold: false, size: 26)
        let seen = orderedLabels(from: data.points)
        for (index, label) in seen.enumerated() {
            let text = NSAttributedString(
                string: label,
                attributes: [.font: font, .foregroundColor: secondaryLabelColor]
            )
            let textSize = text.size()
            let x = pointPositionsX(index: index, labelCount: seen.count, width: size.width)
            text.draw(at: CGPoint(x: x - textSize.width / 2, y: size.height - 38))
        }
    }

    private static func pointPositionsX(index: Int, labelCount: Int, width: CGFloat) -> CGFloat {
        let horizontalPadding: CGFloat = 64
        let step = labelCount > 1 ? (width - 2 * horizontalPadding) / CGFloat(labelCount - 1) : 0
        return horizontalPadding + CGFloat(index) * step
    }

    private static func smoothPath(through points: [CGPoint]) -> UIBezierPath {
        let path = UIBezierPath()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 1 else { return path }
        for index in 0..<(points.count - 1) {
            let p0 = index > 0 ? points[index - 1] : points[index]
            let p1 = points[index]
            let p2 = points[index + 1]
            let p3 = index + 2 < points.count ? points[index + 2] : points[index + 1]
            let control1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let control2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            path.addCurve(to: p2, controlPoint1: control1, controlPoint2: control2)
        }
        return path
    }

    private static func chartFont(bold: Bool, size: CGFloat) -> UIFont {
        let name = bold ? "Ubuntu-Bold" : "Ubuntu-Medium"
        return UIFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: bold ? .bold : .regular)
    }
}
