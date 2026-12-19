import MapKit
import SwiftUI

// Explore im neuen Look (Mockup A + B, Arthur 2026-12-09): statt Kreisen Foto-Karten mit
// weißem Rand, leicht schräg, mit Punkt am Ort. Mehrere Partys am selben Ort werden ein Stapel
// mit roter Zahl; ein Tipp fächert ihn auf und öffnet unten den Ort mit allen Partys.

/// Alle Partys an einem Ort (auf etwa 10 m gerundet), nach Datum.
struct ExploreVenue: Identifiable, Equatable {
    let id: String
    let parties: [PartySummary]

    var first: PartySummary { parties[0] }
    var coordinate: CLLocationCoordinate2D { first.coordinate }
    var isStack: Bool { parties.count > 1 }
    /// Name des Orts: der erste eingetragene Veranstalter, sonst der Host.
    var name: String {
        parties.compactMap(\.organizerName).first { !$0.isEmpty } ?? first.organizer
    }

    /// So nah beieinander gilt als derselbe Ort. KI und Google-Suche setzen denselben Club bis zu
    /// 28 m auseinander; der nächste andere Club liegt erst bei rund 80 m (Arthur 2026-12-17).
    private static let sameVenueMeters: CLLocationDistance = 40

    static func group(_ parties: [PartySummary]) -> [ExploreVenue] {
        let sorted = parties.sorted { ($0.eventDate, $0.id.uuidString) < ($1.eventDate, $1.id.uuidString) }
        var groups: [[PartySummary]] = []
        for party in sorted {
            // Verglichen wird mit der ersten Party des Orts, damit sich keine Kette durch die Stadt zieht.
            let nearest = groups.indices
                .map { (index: $0, distance: distance(groups[$0][0], party)) }
                .filter { $0.distance <= sameVenueMeters }
                .min { $0.distance < $1.distance }
            if let nearest { groups[nearest.index].append(party) } else { groups.append([party]) }
        }
        return groups.map { ExploreVenue(id: $0[0].id.uuidString, parties: $0) }
    }

    /// Meter zwischen zwei Partys. Ohne genaue Adresse ist der Punkt absichtlich verschoben;
    /// dann zählt nur exakt derselbe Punkt, sonst stünden fremde Adressen in einem Stapel.
    private static func distance(_ a: PartySummary, _ b: PartySummary) -> CLLocationDistance {
        guard a.isExact, b.isExact else {
            return a.isExact == b.isExact && a.lat == b.lat && a.lng == b.lng ? 0 : .infinity
        }
        return CLLocation(latitude: a.lat, longitude: a.lng).distance(from: CLLocation(latitude: b.lat, longitude: b.lng))
    }
}

/// Neigung einer Karte aus ihrer ID, damit sie beim Neuladen gleich bleibt (zwischen -7° und 7°).
private func tilt(_ id: UUID) -> Double {
    Double(id.uuid.0 % 15) - 7
}

/// Ein Foto mit weißem Rand, wie ein Polaroid auf der Karte.
private struct MapPhoto: View {
    let party: PartySummary
    var width: CGFloat = 60
    var height: CGFloat = 72

    var body: some View {
        RemoteImage(url: party.imageURL, size: .thumb) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Color.appPlaceholder
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white, lineWidth: 3)
        }
        .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
    }
}

/// Der Pin eines Orts: eine Foto-Karte oder ein Stapel aus bis zu drei, darunter der Punkt.
/// Ohne Freunde-Bilder an der Ecke (Arthur 2026-12-09).
struct ExplorePin: View {
    let venue: ExploreVenue
    /// Nach „Auf Karte“: größer, bis Explore es wieder zurücksetzt.
    var isHighlighted = false

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                if venue.isStack {
                    ForEach(Array(venue.parties.prefix(3).enumerated().reversed()), id: \.element.id) { index, party in
                        MapPhoto(party: party)
                            .rotationEffect(.degrees(index == 0 ? -6 : Double(index) * 7))
                            .offset(x: CGFloat(index) * 9, y: CGFloat(index) * -3)
                    }
                } else {
                    MapPhoto(party: venue.first).rotationEffect(.degrees(tilt(venue.first.id)))
                }
            }
            .overlay(alignment: .topTrailing) {
                if venue.isStack {
                    Text("\(venue.parties.count)")
                        .font(.footnote.weight(.heavy))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .frame(minWidth: 26, minHeight: 26)
                        .background(Color.red, in: Circle())
                        .overlay { Circle().strokeBorder(.white, lineWidth: 2.5) }
                        .offset(x: 12, y: -10)
                }
            }
            Circle()
                .fill(venue.isStack ? Color.purple : Color.blue)
                .frame(width: 12, height: 12)
                .overlay { Circle().strokeBorder(.white, lineWidth: 2.5) }
                .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
        }
        .scaleEffect(isHighlighted ? 1.35 : 1, anchor: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(venue.isStack ? "\(venue.name), \(venue.parties.count) Partys" : venue.first.title)
    }
}

/// Aufgefächerter Stapel über dem Ort: die Partys nebeneinander mit Titel und Zeit.
struct ExploreFan: View {
    let venue: ExploreVenue
    let open: (PartySummary) -> Void

    var body: some View {
        let shown = Array(venue.parties.prefix(4))
        VStack(spacing: 5) {
            HStack(spacing: -4) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, party in
                    let middle = Double(shown.count - 1) / 2
                    let angle = (Double(index) - middle) * 9
                    Button { open(party) } label: {
                        MapPhoto(party: party, width: 98, height: 120)
                            .overlay(alignment: .bottomLeading) {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(party.title).font(.caption.weight(.heavy)).lineLimit(2).minimumScaleFactor(0.8)
                                    Text(PartyFormat.weekdayTime(party.eventDate, allDay: party.isAllDay ?? false))
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.8))
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.bottom, 8)
                                .padding(.top, 20)
                                .frame(width: 98, alignment: .leading)
                                .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 14, bottomTrailingRadius: 14, style: .continuous))
                                .padding(3)
                            }
                    }
                    .buttonStyle(.plain)
                    .rotationEffect(.degrees(angle), anchor: .bottom)
                    .offset(y: abs(Double(index) - middle) * 8)
                    .zIndex(index == Int(middle.rounded()) ? 1 : 0)
                    .accessibilityLabel(party.title)
                }
            }
            Circle()
                .fill(Color.purple)
                .frame(width: 12, height: 12)
                .overlay { Circle().strokeBorder(.white, lineWidth: 2.5) }
        }
        .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
    }
}

/// Runder Glas-Knopf: öffnet Apple Karten mit der Route zur Party. Braucht keinen Standort
/// in areuout, Karten fragt selbst (Explore ohne Standort, entschieden 2026-10-22).
struct RouteButton: View {
    let party: PartySummary
    var label = false

    var body: some View {
        Button {
            let item = MKMapItem(location: CLLocation(latitude: party.lat, longitude: party.lng), address: nil)
            item.name = party.title
            item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
        } label: {
            if label {
                Label("Route", systemImage: "arrow.triangle.turn.up.right.diamond")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .glassEffect(.regular.interactive(), in: Capsule())
            } else {
                Image(systemName: "arrow.triangle.turn.up.right.diamond")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .glassEffect(.regular.interactive(), in: Circle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Route")
    }
}

/// Unten nach dem Tipp auf einen Stapel: der Ort, Route und alle Partys dort als Kalenderblätter.
struct ExploreVenueSheet: View {
    let venue: ExploreVenue
    let saved: Set<UUID>
    let toggleSave: (PartySummary) -> Void
    let open: (PartySummary) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(venue.name).font(.title2.bold()).lineLimit(1)
                        Text("\(venue.parties.count) Partys")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if venue.first.isExact { RouteButton(party: venue.first, label: true) }
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 4)
                ForEach(venue.parties) { party in
                    Button { open(party) } label: {
                        CalendarRow(party: party, isSaved: saved.contains(party.id)) { toggleSave(party) }
                    }
                    .buttonStyle(.pressable)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 22)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

#if DEBUG
extension PartySummary {
    /// Beispiel-Partys verteilt über Leipzig, drei davon im selben Club (ein paar Meter versetzt wie echt); nur für -uiPreviewExplore.
    static func exploreSamples() -> [PartySummary] {
        let rows: [(Int, String, Int, Double, Double, Double, String?)] = [
            (1, "Techno Night", 7, 51.3405, 12.3747, 3, "Twenty-One"),
            (2, "Halloweenparty", 4, 51.3406, 12.3749, 80, "Twenty-One"),
            (3, "Silvester Rave", 1, 51.3403, 12.3745, 520, "Twenty-One"),
            (4, "Open-air Velvet", 3, 51.3260, 12.3420, 50, "Velvet"),
            (5, "Alfreds Hausparty", 2, 51.3580, 12.3990, 5, nil),
            (6, "Davids Hausparty", 6, 51.3120, 12.4100, 150, nil),
            (7, "Arthurs Geburtstag", 8, 51.3680, 12.3550, 200, nil),
        ]
        let json = "[" + rows.map { n, title, image, lat, lng, hours, organizer in
            let date = ISO8601DateFormatter().string(from: Date().addingTimeInterval(hours * 3600))
            let org = organizer.map { "\"\($0)\"" } ?? "null"
            return """
            {"id":"00000000-0000-4000-8000-0000000000\(70 + n)","title":"\(title)","background_url":"/backgrounds/bg-\(image).jpg","event_date":"\(date)","ends_at":null,"is_public":true,"host_id":"00000000-0000-4000-8000-00000000000\(n)","host_firstname":"Alfred","host_lastname":"Klemm","host_avatar_url":null,"host_avatar_color":"#1E5CFF","lat":\(lat),"lng":\(lng),"is_exact":true,"my_status":null,"category":"club","category_other":null,"is_all_day":false,"organizer_name":\(org),"price":null,"min_age":null}
            """
        }.joined(separator: ",") + "]"
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([PartySummary].self, from: Data(json.utf8))) ?? []
    }
}
#endif
