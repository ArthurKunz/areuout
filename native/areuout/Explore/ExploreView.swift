import MapKit
import Supabase
import SwiftUI

/// Explore (Mockup A + B, Arthur 2026-12-09): Apple-Karte von Leipzig mit Foto-Pins. Mehrere
/// Partys am selben Ort sind ein Stapel; ein Tipp fächert ihn auf und zeigt den Ort mit allen
/// Partys unten. Ein einzelner Pin öffnet die Party direkt.
/// Kein eigener Standort, keine Standort-Abfrage (entschieden 2026-10-22), kein Radar
/// (2026-11-20); die Route öffnet Apple Karten.
struct ExploreView: View {
    /// Nur im Simulator ohne Login (-uiPreviewExplore): Beispieldaten statt Server.
    var sample: [PartySummary]?

    /// Start: Innenstadt, damit die Foto-Pins nicht übereinander liegen; Umland per Zoom.
    private static let city = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 51.338, longitude: 12.375),
        span: MKCoordinateSpan(latitudeDelta: 0.11, longitudeDelta: 0.09)
    )

    @State private var position: MapCameraPosition = .region(city)
    @State private var span = city.span
    // Startet mit dem letzten Stand (FeedCache), dann lädt die Karte dahinter neu.
    @State private var parties: [PartySummary] = FeedCache.shared.snapshot.explore ?? []
    @State private var saved: Set<UUID> = Set((FeedCache.shared.snapshot.saved ?? []).map(\.id))
    @State private var selected: PartySummary?
    /// Aufgefächerter Stapel; zeigt unten den Ort.
    @State private var openVenue: ExploreVenue?
    /// Pin, der nach „Auf Karte“ kurz hervorgehoben ist.
    @State private var highlighted: String?
    /// Party, die das Orts-Sheet beim Schließen öffnen soll.
    @State private var pendingOpen: PartySummary?
    @State private var loadFailed = false
    @State private var isLoading = true
    @State private var when: PartyWhen?
    @State private var filter = PartyFilter()
    @AppStorage(PartyAge.key) private var under18 = false
    /// Fehlt in den Simulator-Vorschauen.
    @Environment(AuthModel.self) private var auth: AuthModel?

    private var shown: [PartySummary] {
        filter.apply(parties).on(when)
            .filter { PartyAge.fits($0.minAge, under18: under18) }
            .sorted { $0.eventDate < $1.eventDate }
    }
    private var venues: [ExploreVenue] { ExploreVenue.group(shown) }
    @Environment(PartyFeed.self) private var feed

    var body: some View {
        Map(position: $position) {
            ForEach(venues) { venue in
                Annotation(venue.name, coordinate: venue.coordinate, anchor: .bottom) {
                    pin(venue)
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        // Leer: ohne Kompass beim Drehen (Arthur 2026-12-17).
        .mapControls {}
        .onMapCameraChange(frequency: .onEnd) { context in
            span = context.region.span
        }
        .safeAreaPadding(.horizontal, 12)
        // Apples Karten-Hinweis bleibt über der Leiste unten sichtbar.
        .safeAreaPadding(.bottom, BottomBar.clearance)
        .ignoresSafeArea()
        .overlay(alignment: .top) { status }
        .overlay {
            if isLoading && parties.isEmpty {
                LogoLoader(size: 22)
                    .padding(10)
                    .glassEffect(.regular, in: Circle())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
        .motion(value: isLoading)
        .motion(.snappy, value: openVenue?.id)
        .sheet(item: $openVenue, onDismiss: venueClosed) { venue in
            ExploreVenueSheet(
                venue: venue,
                saved: saved,
                toggleSave: { party in Task { await toggleSave(party) } },
                open: { party in
                    pendingOpen = party
                    openVenue = nil
                }
            )
            .presentationDetents([.height(360), .large])
            .presentationBackgroundInteraction(.enabled(upThrough: .height(360)))
            .presentationDragIndicator(.visible)
            .withoutTabBarClearance()
        }
        .fullScreenCover(item: $selected) { party in
            // Ohne Zoom: auf der Karte gibt es keine Quelle, sonst ließe sich die Seite
            // seitwärts ziehen (Arthur 2026-12-09). Kommt wie ein Sheet von unten.
            PartyDetailView(partyID: party.id) { feed.changed() }
        }
        .task(id: feed.version) { await load() }
        .task(id: MapFocus.shared.request?.token) { await focusRequested() }
    }

    // MARK: Pins

    @ViewBuilder
    private func pin(_ venue: ExploreVenue) -> some View {
        if openVenue?.id == venue.id {
            ExploreFan(venue: venue) { party in
                pendingOpen = party
                openVenue = nil
            }
        } else {
            Button {
                if venue.isStack {
                    openVenue = venue
                    move(to: venue.coordinate, sheetOpen: true)
                } else {
                    selected = venue.first
                }
            } label: {
                ExplorePin(venue: venue, isHighlighted: highlighted == venue.id)
            }
            .buttonStyle(.plain)
            .opacity(openVenue == nil ? 1 : 0.35)
            .zIndex(highlighted == venue.id ? 1 : 0)
        }
    }

    /// Bewegt die Karte auf den Ort, ohne den Zoom zu ändern. Mit offenem Sheet steht der Ort
    /// im oberen Teil, damit der Fächer nicht verdeckt ist.
    private func move(to coordinate: CLLocationCoordinate2D, sheetOpen: Bool = false) {
        var center = coordinate
        if sheetOpen { center.latitude -= span.latitudeDelta * 0.18 }
        withAnimation(.smooth) {
            position = .region(MKCoordinateRegion(center: center, span: span))
        }
    }

    // MARK: Hinweise oben

    private var status: some View {
        VStack(spacing: 0) {
            PartyFilterBar(filter: $filter, when: $when)
            if isLoading && parties.isEmpty {
                EmptyView()
            } else if !loadFailed && parties.isEmpty {
                hint("Gerade keine Partys in Leipzig")
            } else if !loadFailed && shown.isEmpty {
                hint(filter.isActive ? "Keine Party passt zu deinem Filter" : "\(when?.emptyText ?? "Gerade gibt es keine Party")\(under18 ? " für unter 18" : "")")
                Button("Alle Partys zeigen") {
                    filter = PartyFilter()
                    when = nil
                    under18 = false
                }
                .font(.footnote.weight(.semibold))
                .buttonStyle(.glass)
                .controlSize(.large)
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
        // Wächst nur bis zur Grenze der Filterleiste, sonst sind die Hinweise abgeschnitten.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        // Hinweise unter der Filterleiste blenden ein und aus statt zu springen.
        .motion(value: isLoading)
        .motion(value: loadFailed)
        .motion(value: shown.map(\.id))
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 14)
            .frame(height: 36)
            .glassEffect(.regular, in: Capsule())
            .padding(.top, 8)
    }

    // MARK: Auf Karte

    /// Zeigt die Party aus „Auf Karte“: Filter weg, nah heranzoomen, Pin kurz hervorheben.
    private func focusRequested() async {
        guard let request = MapFocus.shared.request else { return }
        MapFocus.shared.handled()
        selected = nil
        openVenue = nil
        filter = PartyFilter()
        when = nil
        // Sonst wäre eine Party ab 18 gleich wieder ausgeblendet.
        if let party = parties.first(where: { $0.id == request.partyID }), !PartyAge.fits(party.minAge, under18: under18) { under18 = false }
        let tight = MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.016)
        span = tight
        withAnimation(.smooth(duration: 0.8)) {
            position = .region(MKCoordinateRegion(center: request.coordinate, span: tight))
        }
        let venue = venues.first { $0.parties.contains { $0.id == request.partyID } }
        try? await Task.sleep(for: .seconds(0.6))
        withAnimation(.bouncy) { highlighted = venue?.id }
        try? await Task.sleep(for: .seconds(2.5))
        withAnimation(.smooth) { highlighted = nil }
    }

    // MARK: Daten

    private func venueClosed() {
        if let party = pendingOpen {
            pendingOpen = nil
            selected = party
        }
    }

    private func load() async {
        #if DEBUG
        if let sample {
            parties = sample
            isLoading = false
            return
        }
        #endif
        isLoading = true
        defer { isLoading = false }
        // Beides gleichzeitig statt nacheinander.
        async let explore = PublicParties.explore()
        async let savedList: [PartySummary]? = PublicParties.isSignedOut ? nil : try? SavedParties.list()
        do {
            let loaded = try await explore
            parties = loaded
            loadFailed = false
            FeedCache.shared.update { $0.explore = loaded }
        } catch {
            loadFailed = true
        }
        if let list = await savedList {
            saved = Set(list.map(\.id))
            FeedCache.shared.update { $0.saved = list }
        }
    }

    private func toggleSave(_ party: PartySummary) async {
        if let auth, auth.isGuest {
            auth.openedAsGuest.insert(party.id)
            auth.askLogin(for: .party(party.id), wish: .save(party.id))
            return
        }
        let wasSaved = saved.contains(party.id)
        withAnimation(.snappy) {
            if wasSaved { saved.remove(party.id) } else { saved.insert(party.id) }
        }
        if sample != nil { return }
        do {
            if wasSaved { try await SavedParties.remove(party.id) } else { try await SavedParties.save(party.id) }
        } catch {
            withAnimation(.snappy) {
                if wasSaved { saved.insert(party.id) } else { saved.remove(party.id) }
            }
        }
    }
}
