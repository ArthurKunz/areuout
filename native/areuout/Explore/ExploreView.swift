import MapKit
import Supabase
import SwiftUI

/// Explore (Native Redesign 5.2): Apple-Karte von Leipzig, jede sichtbare Party als Kreis
/// mit ihrem Bild. Ein Tipp öffnet die Party. Kein eigener Standort, keine Standort-Abfrage
/// (entschieden 2026-10-22), kein Radar (2026-11-20).
struct ExploreView: View {
    /// Leipzig mit Umland, wie LEIPZIG_BOUNDS der Web-App (Brehna bis Lucka).
    private static let leipzig = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 51.33, longitude: 12.38),
        span: MKCoordinateSpan(latitudeDelta: 0.46, longitudeDelta: 0.36)
    )

    @State private var position: MapCameraPosition = .region(leipzig)
    @State private var parties: [PartySummary] = []
    @State private var selected: PartySummary?
    @Namespace private var zoom
    @State private var loadFailed = false
    @State private var isLoading = true
    @State private var day: Date?
    @State private var filter = PartyFilter()

    private var shown: [PartySummary] { filter.apply(parties).on(day) }
    @Environment(PartyFeed.self) private var feed

    var body: some View {
        Map(position: $position) {
            ForEach(shown) { party in
                Annotation(party.title, coordinate: party.coordinate, anchor: .center) {
                    Button {
                        selected = party
                    } label: {
                        PartyCircle(url: party.imageURL)
                    }
                    .buttonStyle(.plain)
                    // Die Party öffnet sich aus ihrem Kreis auf der Karte.
                    .zoomSource(party.id, in: zoom, cornerRadius: 23)
                    .accessibilityLabel(party.title)
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls {
            MapCompass()
        }
        // Apples Karten-Hinweis muss sichtbar bleiben und sitzt immer unten links. Der
        // Abstand rückt ihn bündig unter die linke Kante der Tab-Leiste statt in die Ecke.
        .safeAreaPadding(.horizontal, 12)
        .ignoresSafeArea()
        .overlay(alignment: .top) {
            VStack(spacing: 0) {
                PartyFilterBar(filter: $filter, day: $day)
                if isLoading && parties.isEmpty {
                    ProgressView()
                        .padding(10)
                        .glassEffect(.regular, in: Circle())
                        .padding(.top, 8)
                } else if !loadFailed && parties.isEmpty {
                    Text("Gerade keine Partys in Leipzig")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .glassEffect(.regular, in: Capsule())
                        .padding(.top, 8)
                } else if !loadFailed && shown.isEmpty {
                    Text(filter.isActive ? "Keine Party passt zu deinem Filter" : "An diesem Tag gibt es keine Party")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .glassEffect(.regular, in: Capsule())
                        .padding(.top, 8)
                }
                if loadFailed {
                    Button("Partys konnten nicht geladen werden. Nochmal versuchen") {
                        Task { await load() }
                    }
                    .font(.footnote)
                    .buttonStyle(.glass)
                    .padding(.top, 8)
                }
            }
            // Hinweise unter der Filterleiste blenden ein und aus statt zu springen.
            .motion(value: isLoading)
            .motion(value: loadFailed)
            .motion(value: shown.map(\.id))
        }
        .fullScreenCover(item: $selected) { party in
            PartyDetailView(partyID: party.id) { feed.changed() }
                .zoomDestination(party.id, in: zoom)
        }
        .task(id: feed.version) { await load() }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            parties = try await supabase.rpc("get_explore_parties").execute().value
            loadFailed = false
        } catch {
            loadFailed = true
        }
    }
}

/// Der runde Party-Kreis auf der Karte: Bild mit dünnem dunklem Rand, alle gleich groß.
private struct PartyCircle: View {
    let url: URL?

    var body: some View {
        AsyncImage(url: url) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Color.appPlaceholder
        }
        .frame(width: 46, height: 46)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.black.opacity(0.8), lineWidth: 2))
        .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
        .contentShape(Circle())
    }
}
