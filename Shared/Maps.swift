import MapKit
import SwiftUI

extension Coordinate {
    var cl: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lng) }
}

private func makeMap() -> MKMapView {
    let map = MKMapView()
    let config = MKStandardMapConfiguration(emphasisStyle: .default)
    config.pointOfInterestFilter = .excludingAll
    map.preferredConfiguration = config
    map.overrideUserInterfaceStyle = .light
    map.isPitchEnabled = false
    map.isRotateEnabled = false
    map.showsCompass = false
    return map
}

/// The map you answer on. Tap to drop the pin, tap elsewhere to move it.
struct GuessMap: UIViewRepresentable {
    @Binding var pin: Coordinate?
    var color: UInt32
    var isLocked: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MKMapView {
        let map = makeMap()
        map.delegate = context.coordinator
        map.region = MKCoordinateRegion(center: .init(latitude: 20, longitude: 10), span: .init(latitudeDelta: 120, longitudeDelta: 160))
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap))
        // Double-tap still zooms without dropping a pin.
        let double = UITapGestureRecognizer(target: nil, action: nil)
        double.numberOfTapsRequired = 2
        double.delegate = context.coordinator
        tap.require(toFail: double)
        map.addGestureRecognizer(double)
        map.addGestureRecognizer(tap)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.parent = self
        let existing = map.annotations.compactMap { $0 as? MKPointAnnotation }.first
        guard let pin = pin else { existing.map(map.removeAnnotation); return }
        if let existing = existing {
            existing.coordinate = pin.cl
        } else {
            let a = MKPointAnnotation()
            a.coordinate = pin.cl
            a.title = "Your guess"
            map.addAnnotation(a)
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
        var parent: GuessMap
        init(_ parent: GuessMap) { self.parent = parent }

        @objc func tap(_ g: UITapGestureRecognizer) {
            guard !parent.isLocked, let map = g.view as? MKMapView else { return }
            let c = map.convert(g.location(in: map), toCoordinateFrom: map)
            guard CLLocationCoordinate2DIsValid(c) else { return }
            parent.pin = Coordinate(lat: c.latitude, lng: c.longitude)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        func mapView(_ map: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            let v = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: nil)
            v.markerTintColor = UIColor(Color(hex: parent.color))
            v.glyphImage = UIImage(systemName: "mappin")
            v.titleVisibility = .hidden
            v.animatesWhenAdded = true
            return v
        }
    }
}

/// The answer, everyone's pins, and a line from each pin to the answer.
struct RevealMap: UIViewRepresentable {
    struct Pin: Equatable {
        var name: String
        var color: UInt32
        var coordinate: Coordinate
    }
    var answer: Coordinate
    var pins: [Pin]

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MKMapView {
        let map = makeMap()
        map.delegate = context.coordinator
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let c = context.coordinator
        guard c.shown?.0 != answer || c.shown?.1 != pins else { return }
        c.shown = (answer, pins)
        map.removeAnnotations(map.annotations)
        map.removeOverlays(map.overlays)
        map.addAnnotation(Marker(answer.cl, title: "The spot", tint: 0x17152A, isAnswer: true))
        for p in pins {
            map.addAnnotation(Marker(p.coordinate.cl, title: p.name, tint: p.color, isAnswer: false))
            let line = Line(coordinates: [p.coordinate.cl, answer.cl], count: 2)
            line.tint = p.color
            map.addOverlay(line)
        }
        var rect = MKMapRect(origin: MKMapPoint(answer.cl), size: .init(width: 1, height: 1))
        map.overlays.forEach { rect = rect.union($0.boundingMapRect) }
        // Never zoom so far in that a near-perfect guess loses all context.
        let least = MKMapPointsPerMeterAtLatitude(answer.lat) * 60_000
        rect = rect.insetBy(dx: min(0, (rect.width - least) / 2), dy: min(0, (rect.height - least) / 2))
        // Wait for the map to have its size, or the padding is ignored.
        DispatchQueue.main.async {
            map.setVisibleMapRect(rect, edgePadding: .init(top: 80, left: 50, bottom: 50, right: 50), animated: false)
        }
    }

    final class Marker: MKPointAnnotation {
        let tint: UInt32
        let isAnswer: Bool
        init(_ c: CLLocationCoordinate2D, title: String, tint: UInt32, isAnswer: Bool) {
            self.tint = tint
            self.isAnswer = isAnswer
            super.init()
            coordinate = c
            self.title = title
        }
    }

    final class Line: MKGeodesicPolyline { var tint: UInt32 = 0 }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var shown: (Coordinate, [Pin])?

        func mapView(_ map: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let m = annotation as? Marker else { return nil }
            let v = MKMarkerAnnotationView(annotation: m, reuseIdentifier: nil)
            v.markerTintColor = UIColor(Color(hex: m.tint))
            if m.isAnswer { v.glyphImage = UIImage(systemName: "flag.fill") } else { v.glyphText = String((m.title ?? "?").prefix(1)).uppercased() }
            v.displayPriority = .required
            v.zPriority = m.isAnswer ? .max : .defaultUnselected
            v.titleVisibility = .adaptive
            return v
        }

        func mapView(_ map: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            let r = MKPolylineRenderer(overlay: overlay)
            r.strokeColor = UIColor(Color(hex: (overlay as? Line)?.tint ?? 0))
            r.lineWidth = 3
            r.lineDashPattern = [2, 6]
            r.lineCap = .round
            return r
        }
    }
}
