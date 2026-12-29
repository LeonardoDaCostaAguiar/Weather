import Foundation

struct InmetAlert: Identifiable, Equatable {
    let id: Int
    let event: String
    let severity: String
    let colorHex: String?
    let startsAt: Date
    let endsAt: Date
    let risks: [String]
    let instructions: [String]

    var sourceURL: URL? { URL(string: "https://avisos.inmet.gov.br/\(id)") }
    var severityRank: Int {
        switch severity.lowercased() {
        case let value where value.contains("grande perigo"): 3
        case let value where value.contains("perigo potencial"): 1
        case let value where value.contains("perigo"): 2
        default: 0
        }
    }
}

enum InmetAlerts {
    static let endpoint = URL(string: "https://apiprevmet3.inmet.gov.br/avisos/ativos")!

    private static let brazilOutline: [(latitude: Double, longitude: Double)] = [
        (4.6, -51.5), (2.5, -50.2), (0.5, -49.5), (-1.0, -47.8), (-2.2, -43.5),
        (-2.7, -40.5), (-3.4, -38.0), (-4.8, -34.8), (-6.8, -34.5), (-9.2, -35.0),
        (-12.9, -38.2), (-17.0, -38.9), (-20.3, -40.0), (-22.9, -41.7), (-24.2, -46.0),
        (-26.2, -48.3), (-28.7, -48.5), (-32.2, -51.8), (-33.9, -53.6), (-32.6, -53.4),
        (-31.9, -54.2), (-30.95, -55.6), (-30.45, -56.5), (-30.25, -57.6), (-29.8, -57.15),
        (-28.7, -56.05), (-27.9, -55.2), (-25.6, -54.7), (-24.0, -54.3), (-22.6, -55.7),
        (-20.0, -58.0), (-19.0, -57.75), (-17.5, -57.7), (-16.0, -60.0), (-15.0, -61.5),
        (-13.0, -64.5), (-10.9, -65.4), (-11.0, -68.0), (-10.9, -69.7), (-7.3, -74.0),
        (-4.2, -70.0), (-2.0, -67.0), (1.2, -66.9), (2.2, -63.0), (4.4, -61.4),
        (5.27, -60.7), (4.6, -58.5), (4.4, -55.0)
    ]

    private static let brazilIslands: [(latitude: ClosedRange<Double>, longitude: ClosedRange<Double>)] = [
        (-3.95...(-3.75), -32.55...(-32.30)),
        (-3.95...(-3.75), -33.95...(-33.70)),
        (-20.60...(-20.40), -29.45...(-29.20)),
        (0.85...0.98, -29.42...(-29.28))
    ]

    static func isInBrazil(latitude: Double, longitude: Double) -> Bool {
        guard latitude.isFinite, longitude.isFinite else { return false }
        if brazilIslands.contains(where: { $0.latitude.contains(latitude) && $0.longitude.contains(longitude) }) {
            return true
        }
        var inside = false
        var previous = brazilOutline[brazilOutline.count - 1]
        for point in brazilOutline {
            if (point.latitude > latitude) != (previous.latitude > latitude),
               longitude < (previous.longitude - point.longitude) * (latitude - point.latitude)
                   / (previous.latitude - point.latitude) + point.longitude {
                inside.toggle()
            }
            previous = point
        }
        return inside
    }

    static func decode(_ data: Data, latitude: Double, longitude: Double, now: Date = Date()) throws -> [InmetAlert] {
        guard isInBrazil(latitude: latitude, longitude: longitude) else { return [] }
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        var seen = Set<Int>()
        return (payload.hoje + payload.futuro)
            .filter { !$0.encerrado && $0.endsAt > now && seen.insert($0.id).inserted }
            .filter { contains(latitude: latitude, longitude: longitude, polygon: $0.polygon) }
            .map(\.alert)
            .sorted { ($0.severityRank, $0.endsAt) > ($1.severityRank, $1.endsAt) }
    }

    static func contains(latitude: Double, longitude: Double, polygon: String?) -> Bool {
        guard let polygon, let data = polygon.data(using: .utf8),
              let geometry = try? JSONDecoder().decode(Geometry.self, from: data),
              let ring = geometry.coordinates.first, ring.count >= 4 else { return false }
        var inside = false
        var previous = ring[ring.count - 1]
        for point in ring {
            guard point.count >= 2, previous.count >= 2 else { return false }
            let (x, y) = (point[0], point[1])
            let (px, py) = (previous[0], previous[1])
            if (y > latitude) != (py > latitude),
               longitude < (px - x) * (latitude - y) / (py - y) + x {
                inside.toggle()
            }
            previous = point
        }
        return inside
    }

    private struct Payload: Decodable {
        let hoje: [Item]
        let futuro: [Item]
    }

    private struct Geometry: Decodable {
        let coordinates: [[[Double]]]
    }

    private struct Item: Decodable {
        let id: Int
        let event: String
        let severity: String
        let colorHex: String?
        let start: String
        let end: String
        let risks: [String]
        let instructions: [String]
        let polygon: String?
        let encerrado: Bool

        enum CodingKeys: String, CodingKey {
            case id, encerrado, riscos, instrucoes, poligono
            case event = "descricao"
            case severity = "severidade"
            case colorHex = "aviso_cor"
            case start = "inicio"
            case end = "fim"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(Int.self, forKey: .id)
            event = try container.decode(String.self, forKey: .event)
            severity = try container.decode(String.self, forKey: .severity)
            colorHex = try container.decodeIfPresent(String.self, forKey: .colorHex)
            start = try container.decode(String.self, forKey: .start)
            end = try container.decode(String.self, forKey: .end)
            risks = try container.decodeIfPresent([String].self, forKey: .riscos) ?? []
            instructions = try container.decodeIfPresent([String].self, forKey: .instrucoes) ?? []
            polygon = try container.decodeIfPresent(String.self, forKey: .poligono)
            encerrado = try container.decodeIfPresent(Bool.self, forKey: .encerrado) ?? false
        }

        var startsAt: Date { Self.parse(start) ?? .distantPast }
        var endsAt: Date { Self.parse(end) ?? .distantPast }
        var alert: InmetAlert {
            InmetAlert(id: id, event: event, severity: severity, colorHex: colorHex,
                       startsAt: startsAt, endsAt: endsAt, risks: risks, instructions: instructions)
        }

        private static func parse(_ value: String) -> Date? {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(identifier: "America/Sao_Paulo")
            formatter.dateFormat = "yyyy-MM-dd HH:mm"
            return formatter.date(from: value)
        }
    }
}
