import CarPlay
import UIKit

@MainActor
final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {

    private var interfaceController: CPInterfaceController?
    private var weatherController: CarPlayWeatherController?
    private var mapViewController: CarPlayMapViewController?

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didConnect interfaceController: CPInterfaceController,
        to window: CPWindow
    ) {
        self.interfaceController = interfaceController
        let mapViewController = CarPlayMapViewController()
        self.mapViewController = mapViewController
        window.rootViewController = mapViewController
        let weatherController = CarPlayWeatherController(
            interfaceController: CarPlayInterfaceControllerAdapter(interfaceController),
            mapViewController: mapViewController
        )
        self.weatherController = weatherController
        weatherController.start()
    }

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didDisconnect interfaceController: CPInterfaceController,
        from window: CPWindow
    ) {
        weatherController?.stop()
        weatherController = nil
        mapViewController = nil
        self.interfaceController = nil
    }
}
