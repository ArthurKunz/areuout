import CoreLocation
import Observation

/// „Auf Karte“ aus der Party-Seite (Arthur 2026-12-09): schließt offene Seiten, wechselt zu
/// Explore und zoomt dort auf den Pin der Party. Geteilt, weil die Party-Seite von überall
/// geöffnet wird (Parties, Profil, Links) und keine dieser Ansichten die anderen kennt.
@Observable
final class MapFocus {
    static let shared = MapFocus()

    struct Request: Equatable {
        let partyID: UUID
        let latitude: Double
        let longitude: Double
        /// Neu bei jedem Tipp, damit derselbe Ort zweimal hintereinander wirkt.
        let token = UUID()

        var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
    }

    private(set) var request: Request?

    func show(_ partyID: UUID, at coordinate: CLLocationCoordinate2D) {
        request = Request(partyID: partyID, latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    func handled() { request = nil }
}
