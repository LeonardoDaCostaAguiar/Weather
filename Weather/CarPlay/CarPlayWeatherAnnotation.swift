import MapKit

final class CarPlayWeatherAnnotation: NSObject, MKAnnotation {
    var coordinate: CLLocationCoordinate2D
    var title: String?
    var subtitle: String?

    init(coordinate: CLLocationCoordinate2D, title: String?, subtitle: String?) {
        self.coordinate = coordinate
        self.title = title
        self.subtitle = subtitle
        super.init()
    }
}

final class CarPlayWeatherAnnotationView: MKAnnotationView {

    private let label = UILabel()

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        canShowCallout = false
        backgroundColor = UIColor(white: 0.08, alpha: 0.92)
        layer.cornerRadius = 14
        layer.borderWidth = 1
        layer.borderColor = UIColor(white: 1, alpha: 0.25).cgColor
        label.font = .systemFont(ofSize: 17, weight: .semibold)
        label.textColor = .white
        label.textAlignment = .center
        addSubview(label)
    }

    required init?(coder: NSCoder) {
        return nil
    }

    func configure(text: String) {
        label.text = text
        label.sizeToFit()
        let size = CGSize(width: label.bounds.width + 28, height: label.bounds.height + 16)
        bounds = CGRect(origin: .zero, size: size)
        label.frame = CGRect(x: 14, y: 8, width: label.bounds.width, height: label.bounds.height)
    }
}
