import MapKit
import UIKit

protocol CarPlayMapViewControllerDelegate: AnyObject {
    func carPlayMapViewController(_ controller: CarPlayMapViewController, didUpdateUserLocation location: CLLocation)
}

final class CarPlayMapViewController: UIViewController, MKMapViewDelegate {

    weak var delegate: CarPlayMapViewControllerDelegate?

    private let mapView = MKMapView()
    private var weatherAnnotation: CarPlayWeatherAnnotation?

    var currentWeatherAnnotation: CarPlayWeatherAnnotation? { weatherAnnotation }

    override func viewDidLoad() {
        super.viewDidLoad()
        mapView.delegate = self
        mapView.showsUserLocation = true
        mapView.setUserTrackingMode(.follow, animated: false)
        mapView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(mapView)
        NSLayoutConstraint.activate([
            mapView.topAnchor.constraint(equalTo: view.topAnchor),
            mapView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            mapView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            mapView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    func recenter() {
        mapView.setUserTrackingMode(.follow, animated: true)
    }

    func stopFollowing() {
        mapView.setUserTrackingMode(.none, animated: true)
    }

    func showWeather(text: String, subtitle: String?, at coordinate: CLLocationCoordinate2D) {
        if let annotation = weatherAnnotation {
            annotation.coordinate = coordinate
            annotation.title = text
            annotation.subtitle = subtitle
        } else {
            let annotation = CarPlayWeatherAnnotation(coordinate: coordinate, title: text, subtitle: subtitle)
            weatherAnnotation = annotation
            mapView.addAnnotation(annotation)
        }
        if let annotation = weatherAnnotation,
           let view = mapView.view(for: annotation) as? CarPlayWeatherAnnotationView {
            view.configure(text: text)
        }
    }

    func mapView(_ mapView: MKMapView, didUpdate userLocation: MKUserLocation) {
        guard let location = userLocation.location else { return }
        delegate?.carPlayMapViewController(self, didUpdateUserLocation: location)
    }

    func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
        guard let annotation = annotation as? CarPlayWeatherAnnotation else { return nil }
        let view = CarPlayWeatherAnnotationView(annotation: annotation, reuseIdentifier: "weather")
        if let title = annotation.title {
            view.configure(text: title)
        }
        return view
    }
}
