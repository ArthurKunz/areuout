import SwiftUI

// Bausteine der Parties-Seite (Figma, Arthur 2026-11-28), auch im Profil benutzt: Foto-Karten
// mit Weichzeichnung unten, waagerechte Reihen, Highlights und die grauen Platzhalter.

/// Das Partybild. Darüber liegt dieselbe Aufnahme weichgezeichnet, nach unten zunehmend
/// sichtbar: oben 0, unten voll. Keine Farbe, nur Unschärfe, damit der weiße Text lesbar ist.
struct BlurredPhoto: View {
    let url: URL?
    /// Ab welcher Höhe (0 oben, 1 unten) die Unschärfe einsetzt.
    var blurFrom: CGFloat = 0.4

    var body: some View {
        Color.appPlaceholder.overlay {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    ZStack {
                        Color.clear.overlay { image.resizable().scaledToFill() }
                        Color.clear
                            .overlay { image.resizable().scaledToFill().blur(radius: 20, opaque: true) }
                            .clipped()
                            .mask {
                                LinearGradient(
                                    stops: [.init(color: .clear, location: blurFrom), .init(color: .black, location: 1)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            }
                    }
                }
            }
        }
    }
}

/// Foto-Karte: Bild mit Weichzeichnung, unten links Titel und darunter eine Unterzeile, wie bei
/// Apple Music: beide gleich groß, Titel halbfett, Unterzeile normal und gedämpft (Arthur 2026-12-02).
/// Oben links wahlweise das Profilbild des Hosts oder ein Label, unten rechts ein Label.
struct PhotoCard: View {
    let party: PartySummary
    /// Breite durch Höhe.
    var ratio: CGFloat = 0.68
    var cornerRadius: CGFloat = 20
    var blurFrom: CGFloat = 0.4
    var subtitle: String?
    /// `.large` für die Highlights, sonst `.regular` (auch die nächste Party, Arthur 2026-12-05).
    var size: Size = .regular
    var showsHost = false
    var topLabel: String?
    var trailingLabel: String?
    /// Oben rechts die Freunde, die hingehen (Profil-Redesign, Schritt 8).
    var showsFriends = true
    private var friends: [PersonSummary] { showsFriends ? FriendsGoing.shared.friends(at: party.id) : [] }

    /// Abstand der Freunde-Reihe zu beiden Seiten: frei für das Host-Bild oder das Label links.
    private var topInset: CGFloat {
        if showsHost { return 44 }
        if topLabel != nil { return 84 }
        return 10
    }

    var body: some View {
        Color.clear
            .aspectRatio(ratio, contentMode: .fit)
            .background { BlurredPhoto(url: party.imageURL, blurFrom: blurFrom) }
            .overlay(alignment: .bottomLeading) {
                HStack(alignment: .bottom, spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(party.title).font(size.font.weight(.semibold))
                        if let subtitle {
                            Text(subtitle).font(size.font).opacity(0.7)
                        }
                    }
                    .lineLimit(1)
                    .foregroundStyle(.white)
                    Spacer(minLength: 0)
                    if let trailingLabel {
                        CardLabel(text: trailingLabel)
                    }
                }
                .padding(12)
            }
            .overlay(alignment: .topLeading) {
                Group {
                    if showsHost {
                        AvatarView(
                            url: party.hostAvatarURL,
                            color: party.hostAvatarColor ?? "#C4C4C6",
                            initials: party.hostInitials,
                            size: 26
                        )
                        .overlay { Circle().stroke(.white.opacity(0.8), lineWidth: 1.5) }
                    } else if let topLabel {
                        CardLabel(text: topLabel)
                    }
                }
                .padding(10)
            }
            // Freunde oben in der Mitte (Mockup, Arthur 2026-12-08); neben dem Host-Bild oder
            // einem Label bleibt links und rechts gleich viel Platz frei, damit nichts überlappt.
            .overlay(alignment: .top) {
                if !friends.isEmpty {
                    FriendsRow(friends: friends, maxShown: 5, size: size == .large ? 34 : 26)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, topInset)
                        .padding(.top, 10)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: friends.map(\.userID))
            .task(id: party.id) { if showsFriends { FriendsGoing.shared.want(party.id) } }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .cardBorder(cornerRadius: cornerRadius)
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .accessibilityElement(children: .combine)
    }

    enum Size {
        case regular, large

        /// Titel und Unterzeile teilen sich die Größe, nur das Gewicht unterscheidet sie.
        var font: Font {
            switch self {
            case .regular: .footnote
            case .large: .title3
            }
        }
    }
}

extension View {
    /// 1 pt Hairline innen an der Kante, wie bei den Karten in Apple TV.
    func cardBorder(cornerRadius: CGFloat) -> some View {
        overlay {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.appCardBorder, lineWidth: 1)
                .allowsHitTesting(false)
        }
    }
}

/// Kleine Glas-Kapsel auf einer Karte: `in 5h`, `1 von 5`.
private struct CardLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Color(.label))
            .padding(.horizontal, 10)
            .frame(height: 24)
            .glassEffect(.regular, in: Capsule())
    }
}

/// Grauer Platzhalter am Ende von `Meine Parties`, wenn es schon eigene Partys gibt: Plus.
struct PlaceholderCard: View {
    var ratio: CGFloat = 0.68
    let action: () -> Void
    @Environment(\.zoomNamespace) private var zoom

    var body: some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.appPlaceholder)
                .aspectRatio(ratio, contentMode: .fit)
                .cardBorder(cornerRadius: 20)
                .overlay {
                    Image(systemName: "plus")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(.white)
                }
                .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        // Das Erstellen-Sheet wächst aus dem Plus (Herkunft). Die Seite öffnet es selbst,
        // damit Quelle und Sheet im selben Namespace liegen.
        .zoomSource(ZoomSource.createCard, in: zoom)
        .accessibilityLabel("Party erstellen")
    }
}

/// Leere Reihe über die volle Breite, im Stil von ContentUnavailableView: Symbol, Titel,
/// ein Satz und ein Knopf (Variante A, Arthur 2026-12-08).
struct EmptyRowCard: View {
    let icon: String
    let title: String
    let text: String
    let button: String
    /// Quelle für die Zoom-Animation des Sheets, das der Knopf öffnet.
    var zoomSource: ZoomSource?
    let action: () -> Void
    @Environment(\.zoomNamespace) private var zoom

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.bottom, 2)
                .accessibilityHidden(true)
            Text(title).font(.headline)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button(button, action: action)
                .buttonStyle(.glassProminent)
                .tint(Color.appPrimaryButton)
                .foregroundStyle(Color.appOnPrimaryButton)
                .controlSize(.large)
                .zoomSource(zoomSource ?? ZoomSource.createCard, in: zoomSource == nil ? nil : zoom)
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .padding(.horizontal, 20)
        .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .cardBorder(cornerRadius: 24)
        .padding(.horizontal, 20)
    }
}

/// Überschrift einer Reihe.
struct SectionTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.title3.bold())
            .foregroundStyle(Color(.label))
            .padding(.horizontal, 20)
    }
}

/// Waagerechte Reihe aus Karten. `count`/`span` legen die Kartenbreite fest: bei 5/2 passen
/// zwei ganze Karten auf die Seite, die dritte ist angeschnitten.
struct CardRow<Card: View, Trailing: View>: View {
    let title: String
    let parties: [PartySummary]
    var count = 5
    var span = 2
    let open: (PartySummary) -> Void
    let card: (PartySummary) -> Card
    let trailing: () -> Trailing
    @Environment(\.zoomNamespace) private var zoom

    init(
        title: String,
        parties: [PartySummary],
        count: Int = 5,
        span: Int = 2,
        open: @escaping (PartySummary) -> Void,
        @ViewBuilder card: @escaping (PartySummary) -> Card,
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }
    ) {
        (self.title, self.parties, self.count, self.span, self.open) = (title, parties, count, span, open)
        (self.card, self.trailing) = (card, trailing)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: title)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(parties) { party in
                        Button { open(party) } label: { card(party) }
                            .buttonStyle(.plain)
                            .zoomSource(ZoomSource(row: title, party: party.id), in: zoom)
                            .containerRelativeFrame(.horizontal, count: count, span: span, spacing: 12)
                    }
                    trailing()
                        .containerRelativeFrame(.horizontal, count: count, span: span, spacing: 12)
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .scrollIndicators(.hidden)
        }
    }
}

/// `Going`: quadratische Karten mit Host, Tag und Uhrzeit. Leer: Karte mit `Partys entdecken`.
struct GoingRow: View {
    let parties: [PartySummary]
    /// Filter aktiv: der leere Zustand sagt dann, dass nur nichts passt.
    var filtering = false
    let open: (PartySummary) -> Void
    let explore: () -> Void

    var body: some View {
        if parties.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "Going")
                EmptyRowCard(
                    icon: "party.popper",
                    title: "Noch keine Zusagen",
                    text: filtering ? "Keine Zusage passt zu deinen Filtern." : "Finde eine Party in Leipzig und sag zu.",
                    button: "Entdecken",
                    action: explore
                )
            }
        } else {
            CardRow(title: "Going", parties: parties, span: 3, open: open) { party in
                PhotoCard(
                    party: party,
                    ratio: 1,
                    blurFrom: 0.35,
                    subtitle: "\(party.hostName) · \(PartyFormat.dayAndTime(party.eventDate, allDay: party.isAllDay ?? false))",
                    showsHost: true,
                    trailingLabel: party.myStatus == "waitlisted" ? "Warteliste" : nil
                )
            }
        }
    }
}

/// Eigene Partys mit Tag und Titel, rechts daneben das Plus zum Erstellen.
/// Leer: Karte mit `Party erstellen`.
struct HostingRow: View {
    let title: String
    let parties: [PartySummary]
    var filtering = false
    let open: (PartySummary) -> Void
    let create: () -> Void

    var body: some View {
        if parties.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: title)
                EmptyRowCard(
                    icon: "calendar.badge.plus",
                    title: "Noch keine eigene Party",
                    text: filtering ? "Keine deiner Partys passt zu deinen Filtern." : "Lade Freunde ein oder mach sie öffentlich.",
                    button: "Erstellen",
                    zoomSource: ZoomSource.createCard,
                    action: create
                )
            }
        } else {
            CardRow(title: title, parties: parties, open: open) { party in
                PhotoCard(party: party, subtitle: PartyFormat.shortDay(party.eventDate))
            } trailing: {
                PlaceholderCard(action: create)
            }
        }
    }
}

/// `Highlights im Dezember`: fünf große Karten zum Wischen, oben `1 von 5`, darunter Punkte.
struct HighlightsSection: View {
    let month: String
    let parties: [PartySummary]
    let open: (PartySummary) -> Void
    @State private var current: UUID?
    @Environment(\.zoomNamespace) private var zoom

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Highlights im \(month)")
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    ForEach(Array(parties.enumerated()), id: \.element.id) { index, party in
                        Button { open(party) } label: {
                            PhotoCard(
                                party: party,
                                ratio: 0.72,
                                cornerRadius: 28,
                                blurFrom: 0.55,
                                subtitle: "\(party.organizer) · \(PartyFormat.shortDay(party.eventDate))",
                                size: .large,
                                topLabel: "\(index + 1) von \(parties.count)"
                            )
                        }
                        .buttonStyle(.plain)
                        .zoomSource(ZoomSource(row: "Highlights", party: party.id), in: zoom, cornerRadius: 28)
                        .containerRelativeFrame(.horizontal)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
            .scrollPosition(id: $current)
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .scrollIndicators(.hidden)

            HStack(spacing: 6) {
                ForEach(parties) { party in
                    Capsule()
                        .fill(party.id == (current ?? parties.first?.id) ? Color(.label) : Color(.tertiaryLabel))
                        .frame(width: party.id == (current ?? parties.first?.id) ? 16 : 6, height: 6)
                }
            }
            .frame(maxWidth: .infinity)
            .animation(.snappy, value: current)
            .accessibilityHidden(true)
        }
    }
}

extension PartySummary {
    /// Vor- und Nachname des Hosts. Bei Agent-Events ist das der areuout-Account.
    var hostName: String {
        [hostFirstname, hostLastname].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    var hostInitials: String {
        [hostFirstname, hostLastname].compactMap { $0?.first.map(String.init) }.joined().uppercased()
    }

    /// Der eingetragene Veranstalter (z. B. der Club), sonst der Host.
    var organizer: String {
        if let organizerName, !organizerName.isEmpty { return organizerName }
        return hostName
    }
}
