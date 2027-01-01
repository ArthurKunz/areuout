import MapKit
import SwiftUI

// Karten der Parties-Seite im Stil der Detailseite (Mockup v2, Arthur 2026-12-09): jede Karte
// trägt ihr eigenes Bild, das über einen Blur in die Farbe des Bildes übergeht. Darauf weißer
// Text und Glas-Pillen. Die Karten sind immer dunkel, egal ob die App hell oder dunkel ist.

// MARK: Bausteine

/// Bild mit Blur und Farbverlauf in die Bildfarbe. `vertical`: die Farbe sitzt unten,
/// `horizontal`: die Farbe sitzt links und das Bild rechts (Kalenderblätter).
struct InviteBackground: View {
    let image: UIImage?
    let color: Color
    var axis: Axis = .vertical
    /// Ab hier (0 = Bildseite) setzt der Blur ein, bei `blurEnd` ist er voll.
    var blurStart: CGFloat = 0.38
    var blurEnd: CGFloat = 0.66
    /// Ab hier kommt die Farbe dazu, bei `fadeEnd` deckt sie ganz.
    var fadeStart: CGFloat = 0.5
    var fadeEnd: CGFloat = 1

    var body: some View {
        color.overlay { layers }.clipped()
    }

    private var start: UnitPoint { axis == .vertical ? .top : .trailing }
    private var end: UnitPoint { axis == .vertical ? .bottom : .leading }

    private var layers: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: axis == .vertical ? .center : .trailing)
                Image(uiImage: image).resizable().scaledToFill()
                    .blur(radius: 22, opaque: true)
                    .mask(LinearGradient(stops: [
                        .init(color: .clear, location: blurStart),
                        .init(color: .black, location: blurEnd),
                    ], startPoint: start, endPoint: end))
                    .transition(.opacity)
            }
            LinearGradient(stops: [
                .init(color: color.opacity(0), location: fadeStart),
                .init(color: color.opacity(0.55), location: (fadeStart + fadeEnd) / 2),
                .init(color: color, location: fadeEnd),
            ], startPoint: start, endPoint: end)
        }
        .animation(.easeOut(duration: 0.25), value: image != nil)
    }
}

/// Bild und Farbe einer Party für eine Karte; lädt beim Erscheinen.
private struct InviteImage: ViewModifier {
    let url: URL?
    @State private var hero = PartyHero()

    func body(content: Content) -> some View {
        // Schon geladen: sofort zeigen, statt erst nach der Aufgabe einzublenden.
        let hit = hero.image == nil ? PartyHero.cached(url) : nil
        return content
            .environment(\.inviteImage, hero.image ?? hit?.image)
            .environment(\.inviteColor, hero.color ?? hit?.color ?? Self.fallback)
            .task(id: url) { await hero.load(url) }
    }

    static let fallback = Color(white: 0.17)
}

extension EnvironmentValues {
    @Entry var inviteImage: UIImage?
    @Entry var inviteColor: Color = Color(white: 0.17)
}

extension View {
    func inviteImage(_ url: URL?) -> some View { modifier(InviteImage(url: url)) }

    /// Rahmen aller Invite-Karten: abgerundet, dunkel, mit Hairline.
    func inviteCard(cornerRadius: CGFloat) -> some View {
        clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .cardBorder(cornerRadius: cornerRadius)
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .environment(\.colorScheme, .dark)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// Glas-Pille auf einer Karte: `in 2 Tagen`, `Sa. · 23:00`, `12 €`. `white`: weiße Pille
/// mit schwarzer Schrift für den eigenen Status (`Dabei`).
struct InvitePill: View {
    let text: String
    var icon: String?
    var iconColor: Color?
    var white = false
    var pink = false
    var small = false
    /// Das areuout-Symbol vor dem Text (beim Label `Highlight`).
    var logo = false

    var body: some View {
        HStack(spacing: 5) {
            if logo {
                Image("LogoSymbol")
                    .resizable()
                    .scaledToFit()
                    .frame(width: small ? 13 : 16, height: small ? 13 : 16)
                    .foregroundStyle(white ? .black : .white)
            }
            if let icon {
                Image(systemName: icon)
                    .font((small ? Font.caption : .subheadline).weight(.bold))
                    .foregroundStyle(iconColor ?? (white ? .black : .white))
            }
            Text(text)
                .font((small ? Font.caption : .subheadline).weight(.semibold))
                .foregroundStyle(white ? .black : .white)
        }
        .lineLimit(1)
        .padding(.horizontal, small ? 9 : 11)
        .frame(height: small ? 26 : 30)
        .background { if white { Capsule().fill(.white) } else if pink { Capsule().fill(Color.appPink) } }
        .glassEffect(white || pink ? .identity : .regular, in: Capsule())
    }
}

/// Profilbilder der Freunde, die hingehen, mittig; ohne Namen (Arthur 2026-12-09).
private struct FriendsLine: View {
    let friends: [PersonSummary]
    var size: CGFloat = 30

    var body: some View {
        FriendsRow(friends: friends, maxShown: 5, size: size, ring: .white.opacity(0.35))
    }
}

// MARK: Deine nächste Party

/// Die nächste zugesagte Party als große Einladung: oben Countdown und `Dabei`, unten mittig
/// Titel, Datum, Veranstalter, Freunde und die Knöpfe Chat und Route.
struct NextPartyCard: View {
    let party: PartySummary
    var unread = 0
    var canChat = false
    let open: () -> Void
    let openChat: () -> Void
    @Environment(\.zoomNamespace) private var zoom
    private var friends: [PersonSummary] { FriendsGoing.shared.friends(at: party.id) }

    var body: some View {
        Button(action: open) { card }
            .buttonStyle(.pressable)
            .zoomSource(ZoomSource(row: "Next", party: party.id), in: zoom, cornerRadius: 32)
            .padding(.horizontal, 16)
            .task(id: party.id) { FriendsGoing.shared.want(party.id) }
    }

    private var card: some View {
        Color.clear
            .frame(height: 470)
            .background { Background() }
            .overlay(alignment: .top) {
                HStack {
                    InvitePill(text: PartyFormat.countdown(party.eventDate), icon: "clock")
                    Spacer()
                    InvitePill(text: "Dabei", icon: "checkmark", iconColor: .white, pink: true)
                }
                .padding(16)
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: 0) {
                    Text("Deine nächste Party")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                    Text(party.title)
                        .font(.system(size: 34, weight: .heavy))
                        .tracking(-0.6)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .padding(.top, 4)
                        .padding(.bottom, 6)
                    Text(PartyFormat.longDay(party.eventDate, allDay: party.isAllDay ?? false))
                        .font(.callout.weight(.semibold))
                    Text(party.organizer)
                        .font(.callout)
                        .foregroundStyle(.white.opacity(0.65))
                    if !friends.isEmpty {
                        FriendsLine(friends: friends).padding(.top, 14)
                    }
                    buttons.padding(.top, 16)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
            .animation(.easeOut(duration: 0.2), value: friends.map(\.userID))
            .inviteCard(cornerRadius: 32)
            .inviteImage(party.imageURL)
            .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var buttons: some View {
        if canChat || party.isExact {
            HStack(spacing: 8) {
                if canChat {
                    Button(action: openChat) {
                        HStack(spacing: 6) {
                            Image(systemName: "message")
                            Text("Chat")
                            if unread > 0 {
                                Text(unread > 99 ? "99+" : "\(unread)")
                                    .font(.caption.weight(.bold))
                                    .monospacedDigit()
                                    .padding(.horizontal, 6)
                                    .frame(minWidth: 20, minHeight: 20)
                                    .foregroundStyle(Color.appPink)
                                    .background(Color.white, in: Capsule())
                                    .accessibilityLabel("\(unread) ungelesen")
                            }
                        }
                        .wideGlassButton(pink: true)
                    }
                    .buttonStyle(.plain)
                }
                if party.isExact {
                    Button(action: openRoute) {
                        Label("Route", systemImage: "arrow.triangle.turn.up.right.diamond").wideGlassButton()
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func openRoute() {
        let item = MKMapItem(location: CLLocation(latitude: party.lat, longitude: party.lng), address: nil)
        item.name = party.title
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
    }

    private struct Background: View {
        @Environment(\.inviteImage) private var image
        @Environment(\.inviteColor) private var color

        var body: some View {
            InviteBackground(image: image, color: color, blurStart: 0.38, blurEnd: 0.66, fadeStart: 0.5, fadeEnd: 1)
        }
    }
}

extension View {
    /// Breiter Glas-Knopf (Chat, Route) auf einer Invite-Karte.
    fileprivate func wideGlassButton(pink: Bool = false) -> some View {
        font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Capsule())
            .glassEffect(pink ? .regular.tint(Color.appPink).interactive() : .regular.interactive(), in: Capsule())
    }
}

// MARK: Deine Freunde gehen hin

/// Kleine Einladung im Hochformat: oben Tag und Uhrzeit, unten mittig Titel, Veranstalter und
/// die Freunde, die hingehen.
struct FriendsInviteCard: View {
    let party: PartySummary
    private var friends: [PersonSummary] { FriendsGoing.shared.friends(at: party.id) }

    var body: some View {
        Color.clear
            .frame(width: 200, height: 290)
            .background { Background() }
            .overlay(alignment: .topLeading) {
                InvitePill(text: PartyFormat.weekdayTime(party.eventDate, allDay: party.isAllDay ?? false), small: true)
                    .padding(12)
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: 0) {
                    Text(party.title)
                        .font(.system(size: 20, weight: .heavy))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                    Text(party.organizer)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                        .padding(.top, 2)
                    if !friends.isEmpty {
                        FriendsLine(friends: friends, size: 26).padding(.top, 10)
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.bottom, 16)
            }
            .inviteCard(cornerRadius: 28)
            .inviteImage(party.imageURL)
            .accessibilityElement(children: .combine)
    }

    private struct Background: View {
        @Environment(\.inviteImage) private var image
        @Environment(\.inviteColor) private var color

        var body: some View {
            InviteBackground(image: image, color: color, blurStart: 0.34, blurEnd: 0.6, fadeStart: 0.45, fadeEnd: 1)
        }
    }
}

// MARK: Upcoming

/// Kalenderblatt: links groß das Datum auf der Bildfarbe, rechts das Bild, das nach links in
/// die Farbe verschwimmt. Rechts der Stern zum Merken.
struct CalendarRow: View {
    let party: PartySummary
    let isSaved: Bool
    let toggleSave: () -> Void

    var body: some View {
        let sheet = PartyFormat.calendarSheet(party.eventDate)
        HStack(spacing: 14) {
            VStack(spacing: 0) {
                Text(sheet.month)
                    .font(.caption.weight(.heavy))
                    .tracking(0.6)
                    .foregroundStyle(.white.opacity(0.7))
                Text(sheet.day)
                    .font(.system(size: 32, weight: .heavy))
                    .tracking(-1)
                Text(sheet.weekday)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .frame(width: 58)
            Rectangle().fill(.white.opacity(0.25)).frame(width: 0.5, height: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text(party.title).font(.headline).lineLimit(1)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button(action: toggleSave) {
                Image(systemName: isSaved ? "star.fill" : "star")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isSaved ? .yellow : .white)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 36, height: 36)
                    .glassEffect(.regular.interactive(), in: Circle())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.selection, trigger: isSaved)
            .accessibilityLabel(isSaved ? "Nicht mehr merken" : "Merken")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .frame(height: 112)
        .frame(maxWidth: .infinity)
        .background { Background() }
        .inviteCard(cornerRadius: 26)
        .inviteImage(party.imageURL)
    }

    private var subtitle: String {
        let time = (party.isAllDay ?? false) ? "Ganztägig" : PartyFormat.clockTime(party.eventDate)
        return "\(time) · \(party.organizer)"
    }

    private struct Background: View {
        @Environment(\.inviteImage) private var image
        @Environment(\.inviteColor) private var color

        var body: some View {
            InviteBackground(image: image, color: color, axis: .horizontal,
                             blurStart: 0.38, blurEnd: 0.7, fadeStart: 0.28, fadeEnd: 0.74)
        }
    }
}

// MARK: Highlights

/// Große Einladung zum Wischen: Art und Veranstalter, Titel, Datum, darunter Eintritt und
/// Mindestalter als Glas-Pillen.
struct HighlightInviteCard: View {
    let party: PartySummary

    var body: some View {
        Color.clear
            .aspectRatio(0.76, contentMode: .fit)
            .background { Background() }
            .overlay(alignment: .topLeading) {
                InvitePill(text: "Highlight", logo: true).padding(16)
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: 0) {
                    if let eyebrow {
                        Text(eyebrow)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.7))
                            .lineLimit(1)
                    }
                    Text(party.title)
                        .font(.system(size: 30, weight: .heavy))
                        .tracking(-0.6)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .padding(.vertical, 4)
                    Text(PartyFormat.longDay(party.eventDate, allDay: party.isAllDay ?? false))
                        .font(.callout.weight(.semibold))
                    if !facts.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(facts, id: \.self) { InvitePill(text: $0, small: true) }
                        }
                        .padding(.top, 12)
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
            .inviteCard(cornerRadius: 32)
            .inviteImage(party.imageURL)
            .accessibilityElement(children: .combine)
    }

    /// `Club · Distillery`.
    private var eyebrow: String? {
        let parts = [PartyFormat.category(party.category, other: party.categoryOther), party.organizer]
            .compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var facts: [String] {
        var result: [String] = []
        // 0 € heißt "Kostenlos". Ohne Preis kein Label: der Preis ist dann unbekannt, nicht 0 (2026-12-10).
        if let price = party.price { result.append(PartyFormat.price(price)) }
        if let age = party.minAge { result.append("ab \(age)") }
        return result
    }

    private struct Background: View {
        @Environment(\.inviteImage) private var image
        @Environment(\.inviteColor) private var color

        var body: some View {
            InviteBackground(image: image, color: color, blurStart: 0.45, blurEnd: 0.7, fadeStart: 0.52, fadeEnd: 1)
        }
    }
}

// MARK: Zugesagt

/// Ticket mit Abriss: links das Bild, das in die Farbe übergeht, Titel und Datum, rechts
/// hinter der gestrichelten Linie der eigene Status.
struct TicketRow: View {
    let party: PartySummary
    private static let stub: CGFloat = 92

    var body: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: 92)
            VStack(alignment: .leading, spacing: 2) {
                Text(party.title).font(.headline).lineLimit(1)
                Text(PartyFormat.ticketDay(party.eventDate, allDay: party.isAllDay ?? false))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
            }
            .padding(.leading, 4)
            Spacer(minLength: 8)
            VStack(spacing: 4) {
                Image(systemName: status.icon)
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(status.color)
                    .frame(width: 30, height: 30)
                    .background(.white, in: Circle())
                Text(status.text)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
            }
            .frame(width: Self.stub)
            .frame(maxHeight: .infinity)
            .overlay(alignment: .leading) {
                Line()
                    .stroke(.white.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    .frame(width: 1.5)
                    .padding(.vertical, 10)
            }
        }
        .foregroundStyle(.white)
        .frame(height: 92)
        .background {
            ZStack(alignment: .leading) {
                Fill()
                Photo().frame(width: 92)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        // Rand wie bei allen Karten, folgt auch den Kerben; die äußere Hälfte schneidet die
        // Maske weg, so ist er 1 pt breit wie `cardBorder`.
        .overlay {
            TicketOutline(stub: Self.stub)
                .stroke(Color.appCardBorder, lineWidth: 2)
                .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .mask { Notches(stub: Self.stub) }
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .environment(\.colorScheme, .dark)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .inviteImage(party.imageURL)
        .accessibilityElement(children: .combine)
    }

    private var status: (icon: String, color: Color, text: String) {
        switch party.myStatus {
        case "going": ("checkmark", Color.appPink, "Dabei")
        case "maybe": ("questionmark", .orange, "Vielleicht")
        case "waitlisted": ("clock", .blue, "Warteliste")
        case "requested": ("hourglass", .gray, "Angefragt")
        default: ("checkmark", Color.appPink, "Dabei")
        }
    }

    private struct Fill: View {
        @Environment(\.inviteColor) private var color
        var body: some View { color }
    }

    private struct Photo: View {
        @Environment(\.inviteImage) private var image

        var body: some View {
            Color.clear
                .overlay {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill().transition(.opacity)
                    }
                }
                .clipped()
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.6), .init(color: .clear, location: 1)],
                                     startPoint: .leading, endPoint: .trailing))
                .animation(.easeOut(duration: 0.25), value: image != nil)
        }
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.midX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            }
        }
    }
}

/// Maske des Tickets: alles sichtbar außer zwei halbrunden Kerben oben und unten am Abriss.
private struct Notches: View {
    let stub: CGFloat

    var body: some View {
        GeometryReader { geo in
            let x = geo.size.width - stub
            ZStack {
                Rectangle()
                Circle().frame(width: 16, height: 16).position(x: x, y: 0).blendMode(.destinationOut)
                Circle().frame(width: 16, height: 16).position(x: x, y: geo.size.height).blendMode(.destinationOut)
            }
            .compositingGroup()
        }
    }
}

/// Umriss des Tickets: abgerundetes Rechteck ohne die beiden Kerben, für den Rand.
private struct TicketOutline: Shape {
    let stub: CGFloat

    func path(in rect: CGRect) -> Path {
        let x = rect.maxX - stub
        let card = Path(roundedRect: rect, cornerRadius: 22, style: .continuous)
        let notches = Path { path in
            path.addEllipse(in: CGRect(x: x - 8, y: rect.minY - 8, width: 16, height: 16))
            path.addEllipse(in: CGRect(x: x - 8, y: rect.maxY - 8, width: 16, height: 16))
        }
        return card.subtracting(notches)
    }
}

// MARK: Abschnitte

/// Überschrift einer Reihe. Mit `open` steht ein Pfeil direkt hinter dem Titel und beides
/// ist ein Knopf (`Upcoming ›`, Arthur 2026-12-09), wie die Abschnitte im App Store.
struct SectionHeader: View {
    let title: String
    var subtitle: String?
    var open: (() -> Void)?
    var more: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                if let open {
                    Button(action: open) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(title).font(.title3.bold())
                            // Gleiche Farbe wie der Titel (Arthur 2026-12-09).
                            Image(systemName: "chevron.right")
                                .font(.body.weight(.bold))
                        }
                        .foregroundStyle(Color(.label))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Alle anzeigen")
                } else {
                    Text(title).font(.title3.bold()).foregroundStyle(Color(.label))
                }
                if let subtitle {
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let more {
                Button(action: more) {
                    HStack(spacing: 2) {
                        Text("Alle")
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
    }
}

/// `Deine Freunde gehen hin`: waagerechte Reihe kleiner Einladungen.
struct FriendsGoingSection: View {
    let parties: [PartySummary]
    let open: (PartySummary) -> Void
    @Environment(\.zoomNamespace) private var zoom

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Deine Freunde gehen hin")
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    ForEach(parties) { party in
                        Button { open(party) } label: { FriendsInviteCard(party: party) }
                            .buttonStyle(.pressable)
                            .zoomSource(ZoomSource(row: "Friends", party: party.id), in: zoom, cornerRadius: 28)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .scrollIndicators(.hidden)
        }
    }
}

/// `Upcoming`: die nächsten Partys als Kalenderblätter untereinander.
struct UpcomingSection: View {
    let parties: [PartySummary]
    let saved: Set<UUID>
    let toggleSave: (PartySummary) -> Void
    let open: (PartySummary) -> Void
    /// Tipp auf `Upcoming ›`: alle kommenden Partys.
    let showAll: () -> Void
    @Environment(\.zoomNamespace) private var zoom

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Upcoming", open: showAll)
            VStack(spacing: 10) {
                ForEach(parties) { party in
                    Button { open(party) } label: {
                        CalendarRow(party: party, isSaved: saved.contains(party.id)) { toggleSave(party) }
                    }
                    .buttonStyle(.pressable)
                    .zoomSource(ZoomSource(row: "Upcoming", party: party.id), in: zoom, cornerRadius: 26)
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

/// `Zugesagt`: Tickets untereinander. Leer: Karte mit `Entdecken`.
struct ZugesagtSection: View {
    let parties: [PartySummary]
    var filtering = false
    let open: (PartySummary) -> Void
    let explore: () -> Void
    @Environment(\.zoomNamespace) private var zoom

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Zugesagt")
            if parties.isEmpty {
                EmptyRowCard(
                    icon: "party.popper",
                    title: "Noch keine Zusagen",
                    text: filtering ? "Keine Zusage passt zu deinen Filtern." : "Finde eine Party in Leipzig und sag zu.",
                    button: "Entdecken",
                    action: explore
                )
            } else {
                VStack(spacing: 10) {
                    ForEach(parties) { party in
                        Button { open(party) } label: { TicketRow(party: party) }
                            .buttonStyle(.pressable)
                            .zoomSource(ZoomSource(row: "Going", party: party.id), in: zoom, cornerRadius: 22)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

// MARK: Suche

/// Suche über alle Partys der Seite: Titel, Veranstalter und Art.
struct PartySearchSheet: View {
    let parties: [PartySummary]
    let open: (PartySummary) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(ProfileStore.self) private var me
    @State private var query = ""
    /// Personen zum Suchbegriff, wie in der Freundesliste (Arthur 2026-12-14).
    @State private var people: [PersonSummary] = []

    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }

    private var results: [PartySummary] {
        let text = query.trimmingCharacters(in: .whitespaces)
        let sorted = parties.sorted { $0.eventDate < $1.eventDate }
        guard !text.isEmpty else { return sorted }
        return sorted.filter { party in
            [party.title, party.organizer, PartyFormat.category(party.category, other: party.categoryOther) ?? ""]
                .contains { $0.localizedCaseInsensitiveContains(text) }
        }
    }

    var body: some View {
        ProfileStack {
            List {
                // Personen oben, Partys darunter, beide mit Überschrift; Trennlinien nur zwischen
                // zwei Ergebnissen (Arthur 2026-12-14).
                if !people.isEmpty {
                    Section("Personen") {
                        ForEach(people) { person in
                            NavigationLink(value: ProfileRoute.user(person.userID)) {
                                PersonListRow(person: person)
                            }
                            .betweenSeparators(isFirst: person.id == people.first?.id, isLast: person.id == people.last?.id)
                        }
                    }
                }
                if !results.isEmpty {
                    Section {
                        ForEach(results) { party in
                            partyRow(party).betweenSeparators(isFirst: party.id == results.first?.id, isLast: party.id == results.last?.id)
                        }
                    } header: {
                        if !people.isEmpty { Text("Partys") }
                    }
                }
            }
            .listStyle(.plain)
            .overlay {
                if results.isEmpty && people.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: me.userID == nil ? "Partys, Clubs" : "Partys, Clubs, Personen")
            .task(id: trimmed) { await searchPeople() }
            .navigationTitle("Suchen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Schließen")
                }
            }
        }
    }

    private func searchPeople() async {
        guard !trimmed.isEmpty else { people = []; return }
        // Personen findet nur, wer angemeldet ist.
        guard me.userID != nil else { return }
        #if DEBUG
        if me.isSample {
            // Wie die Datenbank: ein Buchstabe nur am Anfang von Vor- oder Nachname.
            people = FriendsGoing.samples.filter { person in
                trimmed.count == 1
                    ? person.name.split(separator: " ").contains { $0.lowercased().hasPrefix(trimmed.lowercased()) }
                    : person.name.localizedCaseInsensitiveContains(trimmed)
            }
            return
        }
        #endif
        // Erst suchen, wenn kurz nichts getippt wurde.
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        if let found = try? await Friends.search(trimmed), !Task.isCancelled {
            people = found.filter { $0.userID != me.userID }
        }
    }

    private func partyRow(_ party: PartySummary) -> some View {
                Button {
                    open(party)
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        RemoteImage(url: party.imageURL, size: .thumb) { image in
                            image.resizable().scaledToFill()
                        } placeholder: {
                            Color.appPlaceholder
                        }
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(party.title).font(.headline).lineLimit(1)
                            Text("\(PartyFormat.ticketDay(party.eventDate, allDay: party.isAllDay ?? false)) · \(party.organizer)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .buttonStyle(.plain)
    }
}

private extension View {
    /// Trennlinie nur zwischen zwei Zeilen: nie über der ersten, nie unter der letzten.
    func betweenSeparators(isFirst: Bool, isLast: Bool) -> some View {
        listRowSeparator(.hidden, edges: isFirst && isLast ? .all : isFirst ? .top : isLast ? .bottom : [])
    }
}

// MARK: Kategorien

/// Eine Kachel unter `Kategorien` (Variante B, Arthur 2026-12-09): die Art der Party. Nur
/// Club, Hausparty, Geburtstag, Festival, Schule und Sonstiges; Open-air zählt zu Sonstiges.
struct PartyCategory: Identifiable {
    let id: String
    let name: String
    let icon: String
    let color: Color
    let parties: [PartySummary]

    /// Feste Reihenfolge; alle sechs bleiben immer da, auch ohne Partys (Arthur 2026-12-14).
    static func all(from parties: [PartySummary]) -> [PartyCategory] {
        let kinds: [(id: String, name: String, icon: String, color: Color)] = [
            ("club", "Club", "music.note", Color(red: 0.37, green: 0.24, blue: 0.95)),
            ("house", "Hausparty", "house.fill", Color(red: 1, green: 0.42, blue: 0.24)),
            ("birthday", "Geburtstag", "birthday.cake.fill", Color(red: 1, green: 0.22, blue: 0.37)),
            ("festival", "Festival", "tent.fill", Color(red: 0.2, green: 0.78, blue: 0.35)),
            ("school", "Schule", "graduationcap.fill", Color(red: 0.19, green: 0.69, blue: 0.78)),
            ("other", "Sonstiges", "sparkles", Color(red: 0.6, green: 0.45, blue: 0.95)),
        ]
        let named = Set(kinds.map(\.id))
        return kinds.map { kind in
            let matching = parties.filter { party in
                let category = party.category ?? "other"
                return kind.id == "other" ? !named.contains(category) || category == "other" : category == kind.id
            }
            return PartyCategory(id: kind.id, name: kind.name, icon: kind.icon, color: kind.color,
                                 parties: matching.sorted { $0.eventDate < $1.eventDate })
        }
    }
}

/// `Kategorien`: flache Kacheln in zwei Spalten, ein Tipp öffnet die Partys der Kategorie.
struct CategoriesSection: View {
    let categories: [PartyCategory]
    let open: (PartyCategory) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Kategorien")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(categories) { category in
                    // Auch leere Kacheln öffnen ihr Sheet, dort mit leerem Zustand (Arthur 2026-12-14).
                    Button { open(category) } label: { tile(category) }
                        .buttonStyle(.pressable)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func tile(_ category: PartyCategory) -> some View {
        HStack(spacing: 10) {
            Image(systemName: category.icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(category.color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                // Feste Größe für alle Kacheln, nie verkleinert (Arthur 2026-12-09).
                Text(category.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(.label))
                    .lineLimit(1)
                Text(category.parties.count == 1 ? "1 Party" : "\(category.parties.count) Partys")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12)
        .frame(height: 64)
        .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .cardBorder(cornerRadius: 20)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Alle Partys einer Kategorie als Kalenderblätter.
struct CategoryPartiesSheet: View {
    let category: PartyCategory
    let saved: Set<UUID>
    let toggleSave: (PartySummary) -> Void
    let open: (PartySummary) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if category.parties.isEmpty {
                    // Leere Kategorie: Sheet trotzdem, mit leerem Zustand (Arthur 2026-12-14).
                    ContentUnavailableView {
                        LogoEmptyLabel("Noch keine Partys")
                    } description: {
                        Text("Hier ist gerade nichts geplant. Schau bald wieder rein.")
                    }
                } else {
                    ScrollView {
                        VStack(spacing: 10) {
                            ForEach(category.parties) { party in
                                Button {
                                    open(party)
                                    dismiss()
                                } label: {
                                    CalendarRow(party: party, isSaved: saved.contains(party.id)) { toggleSave(party) }
                                }
                                .buttonStyle(.pressable)
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.appBackground)
            .navigationTitle(category.name)
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Schließen")
                }
            }
        }
    }
}

// MARK: Meine Parties

/// Zahlen einer eigenen Party für die Karte unter `Meine Parties`.
struct HostStats: Equatable {
    var going: Int
    var maxGuests: Int?
    var requests: Int

    /// Lädt Zusagen, Gästelimit und offene Anfragen; fehlt etwas, bleibt es 0 bzw. nil.
    static func load(_ party: UUID) async -> HostStats {
        async let counts: RSVPCounts? = try? supabase.rpc("get_rsvp_counts_by_status", params: ["p_event_id": party]).single().execute().value
        async let limit: LimitRow? = try? supabase.rpc("get_party_detail", params: ["p_event_id": party]).single().execute().value
        async let requests: [JoinRequestRow]? = try? Participation.requests(party: party)
        return await HostStats(going: counts?.goingCount ?? 0, maxGuests: limit?.maxGuests, requests: requests?.count ?? 0)
    }

    private nonisolated struct LimitRow: Decodable {
        let maxGuests: Int?
        enum CodingKeys: String, CodingKey { case maxGuests = "max_guests" }
    }
}

/// Eigene Party als kleine Einladung mit Gäste-Ring wie bei Apple Fitness (Variante D,
/// Arthur 2026-12-09): der Ring zeigt, wie voll die Party ist; ohne Limit ist er voll.
struct HostRingCard: View {
    let party: PartySummary
    let stats: HostStats?

    var body: some View {
        Color.clear
            .frame(width: 168, height: 240)
            .background { Background() }
            .overlay(alignment: .topLeading) {
                InvitePill(text: PartyFormat.weekdayTime(party.eventDate, allDay: party.isAllDay ?? false)
                    .components(separatedBy: " · ").first ?? "",
                           icon: party.isPublic ? nil : "lock.fill", small: true)
                    .padding(12)
            }
            .overlay(alignment: .topTrailing) {
                if let requests = stats?.requests, requests > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "person.fill").font(.caption2.weight(.bold))
                        Text("\(requests)").font(.caption.weight(.bold)).monospacedDigit()
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .frame(height: 26)
                    .background(Color.appPink, in: Capsule())
                    .padding(12)
                    .accessibilityLabel(requests == 1 ? "1 Anfrage" : "\(requests) Anfragen")
                }
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: 0) {
                    ring.padding(.bottom, 10)
                    Text(party.title)
                        .font(.system(size: 17, weight: .heavy))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                    Text(PartyFormat.ticketDay(party.eventDate, allDay: party.isAllDay ?? false))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.top, 3)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.bottom, 14)
            }
            .inviteCard(cornerRadius: 28)
            .inviteImage(party.imageURL)
            .accessibilityElement(children: .combine)
    }

    private var progress: Double {
        guard let stats else { return 0 }
        guard let max = stats.maxGuests, max > 0 else { return 1 }
        return min(Double(stats.going) / Double(max), 1)
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.2), lineWidth: 6)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Color.appPink, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(stats?.going ?? 0)")
                    .font(.system(size: 18, weight: .heavy))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(stats?.maxGuests.map { "von \($0)" } ?? "dabei")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .frame(width: 64, height: 64)
        .animation(.snappy, value: stats)
    }

    private struct Background: View {
        @Environment(\.inviteImage) private var image
        @Environment(\.inviteColor) private var color

        var body: some View {
            InviteBackground(image: image, color: color, blurStart: 0.3, blurEnd: 0.58, fadeStart: 0.38, fadeEnd: 1)
        }
    }
}

/// `Meine Parties`: Ring-Karten zum Wischen, am Ende eine gestrichelte Karte zum Erstellen.
/// Leer: Karte mit `Erstellen`.
struct HostingSection: View {
    let parties: [PartySummary]
    let stats: [UUID: HostStats]
    var filtering = false
    let open: (PartySummary) -> Void
    let create: () -> Void
    @Environment(\.zoomNamespace) private var zoom

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Meine Parties")
            if parties.isEmpty {
                EmptyRowCard(
                    icon: "calendar.badge.plus",
                    title: "Noch keine eigene Party",
                    text: filtering ? "Keine deiner Partys passt zu deinen Filtern." : "Lade Freunde ein oder mach sie öffentlich.",
                    button: "Erstellen",
                    zoomSource: ZoomSource.createCard,
                    action: create
                )
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 12) {
                        ForEach(parties) { party in
                            Button { open(party) } label: { HostRingCard(party: party, stats: stats[party.id]) }
                                .buttonStyle(.pressable)
                                .zoomSource(ZoomSource(row: "Meine Parties", party: party.id), in: zoom, cornerRadius: 28)
                        }
                        Button(action: create) {
                            VStack(spacing: 10) {
                                Image(systemName: "plus")
                                    .font(.system(size: 20, weight: .semibold))
                                    .frame(width: 48, height: 48)
                                    .glassEffect(.regular, in: Circle())
                                Text("Neue\nParty")
                                    .font(.subheadline.weight(.semibold))
                                    .multilineTextAlignment(.center)
                            }
                            .foregroundStyle(Color(.label))
                            .frame(width: 120, height: 240)
                            .overlay {
                                RoundedRectangle(cornerRadius: 28, style: .continuous)
                                    .strokeBorder(Color(.label).opacity(0.25), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                            }
                            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                        }
                        .buttonStyle(.pressable)
                        .zoomSource(ZoomSource.createCard, in: zoom)
                        .accessibilityLabel("Party erstellen")
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .contentMargins(.horizontal, 20, for: .scrollContent)
                .scrollIndicators(.hidden)
            }
        }
    }
}
