import XCTest
@testable import Weather

final class InmetAlertsTests: XCTestCase {

    private func payload(encerrado: Bool = false, end: String = "2026-12-27 23:59") -> Data {
        let json = """
        {"hoje":[{"id":56874,"descricao":"Tempestade","severidade":"Perigo Potencial","aviso_cor":"#FFFE00","inicio":"2026-12-26 08:15","fim":"\(end)","riscos":["Chuva forte."],"instrucoes":["Evite áreas alagadas."],"poligono":"{\\"type\\":\\"Polygon\\",\\"coordinates\\":[[[-48.0,-23.5],[-46.0,-23.5],[-46.0,-22.0],[-48.0,-22.0],[-48.0,-23.5]]]}","encerrado":\(encerrado)}],"futuro":[]}
        """
        return Data(json.utf8)
    }

    private var now: Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 26
        components.hour = 21
        components.timeZone = TimeZone(identifier: "America/Sao_Paulo")
        return Calendar(identifier: .gregorian).date(from: components) ?? Date()
    }

    func test_alertInsidePolygonIsShown() throws {
        let alerts = try InmetAlerts.decode(payload(), latitude: -22.9056, longitude: -47.0608, now: now)
        XCTAssertEqual(alerts.count, 1)
        XCTAssertEqual(alerts.first?.event, "Tempestade")
        XCTAssertEqual(alerts.first?.severityRank, 1)
    }

    func test_alertOutsidePolygonIsHidden() throws {
        let alerts = try InmetAlerts.decode(payload(), latitude: -15.79, longitude: -47.88, now: now)
        XCTAssertTrue(alerts.isEmpty)
    }

    func test_expiredAndClosedAlertsAreHidden() throws {
        XCTAssertTrue(try InmetAlerts.decode(payload(end: "2026-12-26 20:00"), latitude: -22.9056, longitude: -47.0608, now: now).isEmpty)
        XCTAssertTrue(try InmetAlerts.decode(payload(encerrado: true), latitude: -22.9056, longitude: -47.0608, now: now).isEmpty)
    }

    func test_outsideBrazilNeverAlerts() throws {
        XCTAssertFalse(InmetAlerts.isInBrazil(latitude: 40.71, longitude: -74.0))
        XCTAssertTrue(try InmetAlerts.decode(payload(), latitude: 40.71, longitude: -74.0, now: now).isEmpty)
    }

    func test_brazilGeofenceCoversCountryAndRejectsNeighbors() {
        let inside: [(String, Double, Double)] = [
            ("Campinas", -22.9056, -47.0608), ("Manaus", -3.12, -60.02),
            ("Rio Branco", -9.97, -67.81), ("Boa Vista", 2.82, -60.67),
            ("Macapá", 0.03, -51.07), ("Belém", -1.46, -48.49),
            ("Recife", -8.05, -34.88), ("Salvador", -12.97, -38.50),
            ("Florianópolis", -27.60, -48.55), ("Porto Alegre", -30.03, -51.23),
            ("Foz do Iguaçu", -25.55, -54.59), ("Chuí", -33.69, -53.45),
            ("Oiapoque", 3.84, -51.83), ("Corumbá", -19.01, -57.65),
            ("Tabatinga", -4.23, -69.94), ("Fernando de Noronha", -3.85, -32.42),
            ("Trindade", -20.51, -29.32), ("São Pedro e São Paulo", 0.92, -29.35)
        ]
        for (name, latitude, longitude) in inside {
            XCTAssertTrue(InmetAlerts.isInBrazil(latitude: latitude, longitude: longitude), name)
        }
        let outside: [(String, Double, Double)] = [
            ("Lisboa", 38.72, -9.14), ("Nova York", 40.71, -74.0),
            ("Buenos Aires", -34.60, -58.40), ("Assunção", -25.28, -57.63),
            ("Bogotá", 4.71, -74.07), ("Lima", -12.05, -77.04),
            ("Montevidéu", -34.90, -56.16), ("La Paz", -16.50, -68.15),
            ("Caiena", 4.92, -52.31), ("Posadas", -27.37, -55.90),
            ("Georgetown", 6.80, -58.16), ("Paramaribo", 5.85, -55.17)
        ]
        for (name, latitude, longitude) in outside {
            XCTAssertFalse(InmetAlerts.isInBrazil(latitude: latitude, longitude: longitude), name)
        }
        XCTAssertFalse(InmetAlerts.isInBrazil(latitude: .nan, longitude: -47.06))
        XCTAssertFalse(InmetAlerts.isInBrazil(latitude: -22.9, longitude: .infinity))
    }

    @MainActor
    func test_inmetIsNeverCalledOutsideBrazilAndCalledOnceInCampinas() async {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        let service = MockWeatherService()
        let viewModel = WeatherViewModel(
            service: service,
            weatherLocationService: MockLocationService(),
            rainAlerts: RainAlertService(defaults: isolated.defaults),
            snapshotSaver: { _ in }
        )
        let places: [(String, Double, Double)] = [
            ("Lisboa", 38.72, -9.14), ("Nova York", 40.71, -74.0),
            ("Buenos Aires", -34.60, -58.40), ("Assunção", -25.28, -57.63)
        ]
        for (name, latitude, longitude) in places {
            var weather = Fixtures.cityWeather(name: name)
            weather.latitude = latitude
            weather.longitude = longitude
            service.result = .success(weather)
            await viewModel.selectSuggestion(Location(name: name, latitude: latitude, longitude: longitude, country: nil))
            XCTAssertTrue(service.requestedInmetLocations.isEmpty, name)
        }
        var campinas = Fixtures.cityWeather(name: "Campinas")
        campinas.latitude = -22.9056
        campinas.longitude = -47.0608
        service.result = .success(campinas)
        await viewModel.selectSuggestion(Location(name: "Campinas", latitude: -22.9056, longitude: -47.0608, country: "Brasil"))
        XCTAssertEqual(service.requestedInmetLocations.count, 1)
        XCTAssertEqual(service.requestedInmetLocations.first?.name, "Campinas")
    }

    func test_missingPolygonIsNotInventedAlert() throws {
        let json = #"{"hoje":[{"id":1,"descricao":"Tempestade","severidade":"Perigo","inicio":"2026-12-26 08:15","fim":"2026-12-27 23:59","encerrado":false}],"futuro":[]}"#
        XCTAssertTrue(try InmetAlerts.decode(Data(json.utf8), latitude: -22.9056, longitude: -47.0608, now: now).isEmpty)
    }

    private func makeAlert(id: Int, severity: String, endsAt: Date) -> InmetAlert {
        InmetAlert(id: id, event: "Tempestade", severity: severity, colorHex: nil,
                   startsAt: now, endsAt: endsAt, risks: ["Chuva forte."], instructions: [])
    }

    func test_notificationSelectionDedupesCapsAndOrdersBySeverity() {
        let future = now.addingTimeInterval(3_600)
        let alerts = [
            makeAlert(id: 1, severity: "Perigo Potencial", endsAt: future),
            makeAlert(id: 2, severity: "Grande Perigo", endsAt: future),
            makeAlert(id: 3, severity: "Perigo", endsAt: future),
            makeAlert(id: 4, severity: "Perigo", endsAt: future),
            makeAlert(id: 5, severity: "Desconhecida", endsAt: future),
            makeAlert(id: 6, severity: "Grande Perigo", endsAt: now.addingTimeInterval(-60))
        ]
        let pending = RainAlertService.inmetAlertsToNotify(
            alerts, cityName: "Campinas",
            alreadyNotified: [RainAlertService.inmetNotificationKey(cityName: "Campinas", alertID: 2)],
            now: now
        )
        XCTAssertEqual(pending.map(\.id), [3, 4, 1])
        let otherCity = RainAlertService.inmetAlertsToNotify(
            alerts, cityName: "São Paulo",
            alreadyNotified: [RainAlertService.inmetNotificationKey(cityName: "Campinas", alertID: 2)],
            now: now
        )
        XCTAssertEqual(otherCity.map(\.id), [2, 3, 4])
    }

    func test_inmetNotificationFiresOncePerAlertAndCity() async {
        let isolated = TestDefaults.make()
        defer { isolated.defaults.removePersistentDomain(forName: isolated.suiteName) }
        let recorder = InmetNotificationRecorder()
        let service = RainAlertService(
            defaults: isolated.defaults,
            requestAuthorization: { recorder.granted },
            isAuthorized: { recorder.authorized },
            scheduleNotification: { identifier, title, body, delay in
                recorder.scheduled.append((identifier, title, body, delay))
            }
        )
        let alert = makeAlert(id: 56874, severity: "Perigo Potencial", endsAt: now.addingTimeInterval(3_600))

        await service.notifyInmetAlerts([alert], cityName: "Campinas", now: now)
        XCTAssertTrue(recorder.scheduled.isEmpty)

        let granted = await service.requestInmetPermission()
        XCTAssertTrue(granted)
        XCTAssertTrue(service.isInmetEnabled)

        await service.notifyInmetAlerts([alert], cityName: "Campinas", now: now)
        XCTAssertEqual(recorder.scheduled.count, 1)
        XCTAssertEqual(recorder.scheduled.first?.0, "inmet-alert-Campinas-56874")
        XCTAssertTrue(recorder.scheduled.first?.2.contains("Perigo Potencial") ?? false)

        await service.notifyInmetAlerts([alert], cityName: "Campinas", now: now)
        XCTAssertEqual(recorder.scheduled.count, 1)

        await service.notifyInmetAlerts([alert], cityName: "São Paulo", now: now)
        XCTAssertEqual(recorder.scheduled.count, 2)

        recorder.authorized = false
        let another = makeAlert(id: 56875, severity: "Perigo", endsAt: now.addingTimeInterval(3_600))
        await service.notifyInmetAlerts([another], cityName: "Campinas", now: now)
        XCTAssertEqual(recorder.scheduled.count, 2)
    }

    func test_severityRanking() {
        let base = Date()
        func alert(_ severity: String) -> InmetAlert {
            InmetAlert(id: 1, event: "Tempestade", severity: severity, colorHex: nil,
                       startsAt: base, endsAt: base, risks: [], instructions: [])
        }
        XCTAssertEqual(alert("Perigo Potencial").severityRank, 1)
        XCTAssertEqual(alert("Perigo").severityRank, 2)
        XCTAssertEqual(alert("Grande Perigo").severityRank, 3)
    }
}

@MainActor
private final class InmetNotificationRecorder {
    var granted = true
    var authorized = true
    var scheduled: [(String, String, String, TimeInterval)] = []
}
