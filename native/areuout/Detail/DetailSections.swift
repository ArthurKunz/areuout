import MapKit
import SwiftUI

// Bausteine der Detailseite nach dem Mockup vom 2026-12-08 (angelehnt an Apple Invites):
// ruhige Glas-Karten auf der Farbe des Bildes, weiße Symbole statt bunter Kreise.

/// Durchscheinende Karte mit großem Radius.
struct GlassCard<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder let content: Content
    @Environment(\.detailCardFill) private var fill

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(.white.opacity(0.12), lineWidth: 0.5)
            }
    }
}

/// Kleine graue Überschrift einer Karte, rechts optional ein Link wie `Alle ›`.
struct CardHeader: View {
    let icon: String
    let title: String
    var badge: Int?
    var action: (title: String, run: () -> Void)?

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
            Text(title)
            if let badge, badge > 0 {
                Text(badge > 99 ? "99+" : "\(badge)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .frame(minHeight: 20)
                    .background(Color.appPink, in: Capsule())
            }
            Spacer(minLength: 8)
            if let action {
                Button(action: action.run) {
                    HStack(spacing: 2) {
                        Text(action.title)
                        Image(systemName: "chevron.right").font(.caption.weight(.bold))
                    }
                    .foregroundStyle(Color(.label))
                }
                .buttonStyle(.plain)
            }
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.bottom, 12)
    }
}

// MARK: Antwort

/// Dabei · Nicht dabei · Vielleicht als Glas-Leiste wie bei Apple Invites. Bei voller Party
/// steht `Warteliste` an der ersten Stelle, darunter die eigene Position.
struct RSVPButtons: View {
    let status: RSVPStatus?
    var isFull = false
    var waitlistPosition: Int?
    let onChange: (RSVPStatus) -> Void

    private var options: [RSVPStatus] {
        let first: RSVPStatus = status == .waitlisted || (isFull && status != .going) ? .waitlisted : .going
        return [first, .notGoing, .maybe]
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(options) { option in
                    let isOn = status == option
                    // „Dabei“ ist pink gefüllt, die anderen Antworten weiß.
                    let isPink = isOn && option == .going
                    Button { if !isOn { onChange(option) } } label: {
                        VStack(spacing: 2) {
                            Image(systemName: Self.icon(option))
                                .font(.system(size: 17, weight: .semibold))
                                .symbolRenderingMode(.palette)
                                // Gewählt: weißes Zeichen im farbigen Kreis (bei „Dabei“ umgekehrt), sonst dunkles im weißen.
                                .foregroundStyle(isPink ? Color.appPink : isOn ? Color.white : Color.black, isOn && !isPink ? Self.tint(option) : Color.white)
                            Text(Self.label(option))
                                .font(.footnote.weight(.semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(isPink ? Color.white : isOn ? Color.black : Color(.label))
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(isPink ? Color.appPink : isOn ? Color.white : Color.clear, in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(4)
            // Glas nur dahinter: liegt der Inhalt im Glas, blasst es die Farben aus.
            .background { Capsule().fill(.clear).glassEffect(.regular, in: Capsule()) }
            .sensoryFeedback(.selection, trigger: status)

            if status == .waitlisted, let waitlistPosition {
                Label("Du bist Nr. \(waitlistPosition) auf der Warteliste", systemImage: "clock")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            } else if isFull, status != .going {
                Text("Die Party ist voll. Auf der Warteliste rückst du automatisch nach, sobald ein Platz frei wird.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    static func label(_ status: RSVPStatus) -> String {
        switch status {
        case .going: "Dabei"
        case .notGoing: "Nicht dabei"
        case .maybe: "Vielleicht"
        case .waitlisted: "Warteliste"
        }
    }

    private static func icon(_ status: RSVPStatus) -> String {
        switch status {
        case .going: "checkmark.circle.fill"
        case .notGoing: "xmark.circle.fill"
        case .maybe: "questionmark.circle.fill"
        case .waitlisted: "clock.circle.fill"
        }
    }

    private static func tint(_ status: RSVPStatus) -> Color {
        switch status {
        case .going: .appPink
        case .notGoing: .red
        case .maybe: .orange
        case .waitlisted: .blue
        }
    }
}

/// Großer Glas-Knopf mit Symbol über dem Text (Host: `Nachricht an alle`, `Gäste einladen`).
struct GlassActionLabel: View {
    let icon: String
    let title: String
    var pink = false

    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 20, weight: .semibold))
            Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(pink ? Color.white : Color(.label))
        .frame(maxWidth: .infinity, minHeight: 72)
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .glassEffect(pink ? .regular.tint(Color.appPink).interactive() : .regular.interactive(), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

// MARK: Karten

/// Gastgeber mit Bild und der Beschreibung als seine Nachricht, mittig wie bei Invites.
struct HostNoteCard<Avatar: View>: View {
    let avatar: Avatar
    let title: String
    let note: String?
    let open: (() -> Void)?

    var body: some View {
        GlassCard(padding: 18) {
            VStack(spacing: 8) {
                Button { open?() } label: {
                    VStack(spacing: 8) {
                        avatar
                        Text(title).font(.subheadline.weight(.bold)).foregroundStyle(Color(.label))
                    }
                }
                .buttonStyle(.plain)
                .allowsHitTesting(open != nil)
                if let note {
                    Text(note)
                        .font(.body)
                        .foregroundStyle(Color(.label).opacity(0.9))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// Eine Kachel im 2 × 2-Raster: Symbol, kleiner Titel, Wert.
struct FactTile: View {
    let icon: String
    let title: String
    let value: String
    @Environment(\.detailCardFill) private var fill

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color(.label).opacity(0.85))
                // Symbole sind verschieden hoch; so stehen die Titel nebeneinander bündig.
                .frame(height: 22)
                .padding(.bottom, 8)
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(value).font(.headline).foregroundStyle(Color(.label)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(fill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 0.5)
        }
    }
}

/// Gäste: Freunde mit grünem Ring vorne, darunter die Zahlen.
struct GuestsCard: View {
    let going: Int
    let friends: [PersonSummary]
    let counts: [(value: Int, label: String)]
    let open: (() -> Void)?

    var body: some View {
        if friends.isEmpty {
            compact
        } else {
            full
        }
    }

    /// Ohne Freunde: eine Zeile wie der Party-Chat statt einer leeren Karte (Arthur 2026-12-08).
    private var compact: some View {
        let shown = counts.filter { $0.value > 0 }
        return Button { open?() } label: {
            GlassCard {
                HStack(spacing: 14) {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color(.label))
                        .frame(width: 46, height: 46)
                        .background(Color(.label).opacity(0.14), in: Circle())
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(going) dabei").font(.headline).foregroundStyle(Color(.label))
                        if shown.isEmpty {
                            Text(open == nil ? "Noch keine Freunde dabei" : "Sieh dir an, wer kommt")
                                .font(.subheadline).foregroundStyle(.secondary)
                        } else {
                            Text(shown.map { "\($0.value) \($0.label)" }.joined(separator: " · "))
                                .font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                    Spacer(minLength: 8)
                    if open != nil {
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .allowsHitTesting(open != nil)
    }

    private var full: some View {
        GlassCard {
            CardHeader(icon: "person.2.fill", title: "\(going) dabei",
                       action: open.map { run in ("Alle", run) })
            if !friends.isEmpty {
                HStack(alignment: .top, spacing: 4) {
                    ForEach(friends.prefix(5)) { friend in
                        VStack(spacing: 5) {
                            AvatarView(url: friend.avatarURL, color: friend.avatarColor ?? "#C4C4C6",
                                       initials: FullName.initials(first: friend.firstname, last: friend.lastname), size: 48)
                                .padding(2)
                                .overlay(Circle().strokeBorder(Color.green, lineWidth: 2))
                            Text(friend.firstname ?? "").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    ForEach(0..<max(0, 5 - friends.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Freunde: " + friends.map(\.name).joined(separator: ", "))
            }
            let shown = counts.filter { $0.value > 0 }
            if !shown.isEmpty {
                if !friends.isEmpty { Divider().padding(.vertical, 12) }
                HStack(spacing: 16) {
                    ForEach(shown, id: \.label) { item in
                        (Text("\(item.value) ").bold().foregroundStyle(Color(.label)) + Text(item.label))
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
    }
}

/// Der Party-Chat als Vorschau: letzte Nachricht als Blase, darunter ein Feld zum Schreiben.
struct ChatPreviewCard: View {
    let chat: ChatSummary
    let open: () -> Void

    var body: some View {
        // Eine Zeile wie in Nachrichten: der ganze Block öffnet den Chat (Arthur 2026-12-08: kein Eingabefeld).
        Button(action: open) {
            GlassCard {
            HStack(spacing: 14) {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Color(.label))
                    .frame(width: 46, height: 46)
                    .background(Color(.label).opacity(0.14), in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text("Party-Chat").font(.headline).foregroundStyle(Color(.label))
                    if let body = chat.lastBody {
                        (Text(chat.lastFirstname.map { "\($0): " } ?? "").fontWeight(.semibold) + Text(body))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    } else {
                        Text("Noch keine Nachrichten. Sag als Erstes Hallo.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                if chat.unreadCount > 0 {
                    Text(chat.unreadCount > 99 ? "99+" : "\(chat.unreadCount)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .frame(minWidth: 22, minHeight: 22)
                        .background(Color.appPink, in: Capsule())
                } else {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Party-Chat öffnen")
    }
}

/// Ort mit kleiner Karte. Genau: Stecknadel, Route und „Auf Karte“ (zeigt die Party in
/// Explore, statt Kopieren seit 2026-12-09). Ungefähr: pinker Kreis.
struct PlaceCard: View {
    let title: String
    let subtitle: String?
    let coordinate: CLLocationCoordinate2D?
    let isExact: Bool
    var route: (() -> Void)?
    var showOnMap: (() -> Void)?

    var body: some View {
        GlassCard(padding: 14) {
            if let coordinate {
                Map(initialPosition: .region(MKCoordinateRegion(
                    center: coordinate,
                    span: MKCoordinateSpan(latitudeDelta: isExact ? 0.008 : 0.03, longitudeDelta: isExact ? 0.008 : 0.03)
                )), interactionModes: []) {
                    if isExact {
                        Marker("", systemImage: "party.popper.fill", coordinate: coordinate).tint(Color.appPink)
                    } else {
                        MapCircle(center: coordinate, radius: 700)
                            .foregroundStyle(Color.appPink.opacity(0.25))
                            .stroke(Color.appPink, lineWidth: 1.5)
                    }
                }
                .mapStyle(.standard(pointsOfInterest: .excludingAll))
                .environment(\.colorScheme, .dark)
                .frame(height: 132)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .allowsHitTesting(false)
                .padding(.bottom, 12)
            }
            Text(title).font(.headline).foregroundStyle(Color(.label))
            if let subtitle {
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary).padding(.top, 1)
            }
            if route != nil || showOnMap != nil {
                HStack(spacing: 8) {
                    if let route {
                        Button(action: route) {
                            Label("Route", systemImage: "location.fill")
                                .frame(maxWidth: .infinity, minHeight: 42)
                                .foregroundStyle(Color.black)
                                .background(Color.white, in: Capsule())
                        }
                    }
                    if let showOnMap {
                        Button(action: showOnMap) {
                            Label("Auf Karte", systemImage: "map.fill")
                                .frame(maxWidth: .infinity, minHeight: 42)
                                .foregroundStyle(Color(.label))
                                .background(Color(.label).opacity(0.16), in: Capsule())
                        }
                    }
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.plain)
                .padding(.top, 12)
            }
        }
    }
}

/// Zeile in der Liste `Mehr`: Symbol, Titel, Wert rechts.
struct InfoRow: Identifiable {
    let icon: String
    let title: String
    let value: String
    var action: (() -> Void)?
    var id: String { title }
}

struct InfoListCard: View {
    let rows: [InfoRow]

    var body: some View {
        GlassCard(padding: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                Button { row.action?() } label: {
                    HStack(spacing: 12) {
                        Image(systemName: row.icon).font(.system(size: 17)).frame(width: 24).foregroundStyle(Color(.label).opacity(0.8))
                        Text(row.title).foregroundStyle(Color(.label))
                        Spacer(minLength: 8)
                        Text(row.value).foregroundStyle(.secondary).lineLimit(1)
                        if row.action != nil {
                            Image(systemName: "arrow.up.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // Nicht `disabled`: das graut die Zeile aus.
                .allowsHitTesting(row.action != nil)
                if index < rows.count - 1 {
                    Divider().padding(.leading, 52)
                }
            }
        }
    }
}
