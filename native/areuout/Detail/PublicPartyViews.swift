import SafariServices
import SwiftUI

// Bausteine für öffentliche Partys (Discovery Focus, Arthur 2026-12-17): Bilder zum Wischen,
// Tickets, „Ich bin dabei“, Preise, Ablauf und der Link zur WhatsApp-Gruppe.

// MARK: Bilder

/// Bis zu fünf Bilder zum Wischen, jedes mit demselben Übergang in die Farbe der Seite.
/// Mit einem Bild bleibt es beim normalen Kopf ohne Punkte.
struct PartyHeroCarousel: View {
    let urls: [URL]
    /// Das Titelbild ist schon geladen (PartyHero), es soll nicht noch einmal einblenden.
    let cover: UIImage?
    let background: Color
    let height: CGFloat
    /// So weit schiebt sich der Titel von unten über das Bild; die Punkte stehen darüber.
    let covered: CGFloat
    /// Das gezeigte Bild, damit die Seite seine Farbe übernimmt.
    var onPage: (Int) -> Void = { _ in }
    @State private var page: Int?

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(urls.enumerated()), id: \.offset) { index, url in
                    HeroPage(url: url, preloaded: index == 0 ? cover : nil, background: background, height: height)
                        .containerRelativeFrame(.horizontal)
                        .id(index)
                        .accessibilityLabel("Bild \(index + 1) von \(urls.count)")
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $page)
        .scrollIndicators(.hidden)
        .frame(height: height)
        .overlay(alignment: .bottom) {
            HStack(spacing: 7) {
                ForEach(urls.indices, id: \.self) { index in
                    Circle()
                        .fill(.white.opacity(index == (page ?? 0) ? 1 : 0.45))
                        .frame(width: 7, height: 7)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.black.opacity(0.3), in: Capsule())
            .padding(.bottom, covered + 10)
            .animation(.snappy, value: page)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .sensoryFeedback(.selection, trigger: page) { old, _ in old != nil }
        .onChange(of: page) { _, new in onPage(new ?? 0) }
    }
}

private struct HeroPage: View {
    let url: URL
    let preloaded: UIImage?
    let background: Color
    let height: CGFloat
    @State private var loaded: UIImage?

    var body: some View {
        PartyHeroImage(image: preloaded ?? loaded ?? ImagePipeline.shared.cached(url, .full), background: background, height: height)
            .task(id: url) {
                guard preloaded == nil, loaded == nil else { return }
                let image = await ImagePipeline.shared.image(url, .full)
                withAnimation(.easeOut(duration: 0.3)) { loaded = image }
            }
    }
}

// MARK: Knöpfe

/// Runder Glas-Knopf mit Symbol (Merken, Teilen, „Ich bin dabei“).
struct RoundGlassIcon: View {
    let icon: String
    var size: CGFloat = 50
    var isOn = false

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.38, weight: .semibold))
            .foregroundStyle(isOn ? Color.white : Color(.label))
            .contentTransition(.symbolEffect(.replace))
            .frame(width: size, height: size)
            .contentShape(Circle())
            .glassEffect(isOn ? .regular.tint(Color.appPink).interactive() : .regular.interactive(), in: Circle())
    }
}

/// Die Leiste unten bei öffentlichen Partys: „Ich bin dabei“ breit, mit Ticket-Link daneben rund
/// das Ticket (seit 2026-12-25; vorher umgekehrt). Nie mehr als zwei
/// Knöpfe in einer Reihe und nie mehr als einer mit Text (Arthur 2026-12-17).
struct PublicPartyBar: View {
    let hasTickets: Bool
    let status: RSVPStatus?
    let isFull: Bool
    let waitlistPosition: Int?
    let isBusy: Bool
    let openTickets: () -> Void
    /// Setzt oder entfernt die eigene Angabe.
    let toggleGoing: () -> Void

    private var isGoing: Bool { status == .going }
    private var isWaiting: Bool { status == .waitlisted }
    /// Voll heißt: nur noch Warteliste, außer man ist schon dabei.
    private var usesWaitlist: Bool { isWaiting || (isFull && !isGoing) }

    var body: some View {
        VStack(spacing: 8) {
            if let note {
                Text(note)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color(.label))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .glassEffect(.regular, in: Capsule())
            }
            HStack(spacing: 8) {
                // Die Zusage steht immer mit Text da: als Haken neben den Tickets war sie nicht zu
                // verstehen, und erst durch sie sehen Freunde, wer hingeht.
                wide(goingTitle, icon: isGoing ? "checkmark" : isWaiting ? "clock" : nil,
                     isProminent: !(isGoing || isWaiting), isLoading: isBusy, action: toggleGoing)
                if hasTickets {
                    Button(action: openTickets) {
                        RoundGlassIcon(icon: "ticket.fill", size: 54, isOn: false)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Tickets holen")
                }
            }
        }
        .sensoryFeedback(.selection, trigger: status)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var goingTitle: String {
        if isGoing { return "Du bist dabei" }
        if isWaiting { return "Auf der Warteliste" }
        return usesWaitlist ? "Auf Warteliste setzen" : "Ich bin dabei"
    }

    private var note: String? {
        if isWaiting, let waitlistPosition { return "Du bist Nr. \(waitlistPosition) auf der Warteliste" }
        if hasTickets, usesWaitlist { return "Die Party ist voll" }
        return nil
    }

    /// Zusagen ist pink. Zugesagt ist weiß mit pinkem Haken, damit man den Wechsel sieht.
    private func wide(_ title: String, icon: String?, isProminent: Bool, isLoading: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon).fontWeight(.bold).foregroundStyle(isGoing ? Color.appPink : Color.white) }
                Text(title).lineLimit(1).minimumScaleFactor(0.75)
            }
            .fontWeight(.semibold)
            .foregroundStyle(isGoing ? Color.black : Color.white)
            .opacity(isLoading ? 0 : 1)
            .frame(maxWidth: .infinity)
            .overlay { if isLoading { ProgressView().tint(isGoing ? Color.black : Color.white) } }
        }
        .buttonStyle(.glassProminent)
        .tint(isProminent ? Color.appPrimaryButton : isGoing ? Color.white : Color(white: 0.3))
        .buttonBorderShape(.capsule)
        .controlSize(.extraLarge)
        .disabled(isLoading)
        .accessibilityAddTraits(isProminent ? [] : .isSelected)
    }
}

// MARK: Tickets

/// Der Ticketshop als Safari-Ansicht in der App, kein Wechsel zu Safari. Apple sieht vor,
/// SFSafariViewController selbst vorzustellen. In ein SwiftUI-Sheet gepackt schloss „Fertig“
/// zweimal und nahm die Party mit (Arthur 2026-12-18).
@MainActor
enum TicketBrowser {
    private final class Delegate: NSObject, SFSafariViewControllerDelegate {
        let onClose: () -> Void
        init(onClose: @escaping () -> Void) { self.onClose = onClose }

        func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
            onClose()
            TicketBrowser.delegate = nil
        }
    }

    /// Hält den Delegate, solange Safari offen ist (SFSafariViewController hält ihn nur schwach).
    private static var delegate: Delegate?

    static func open(_ url: URL, onClose: @escaping () -> Void) {
        guard let top = topController() else { return }
        let controller = SFSafariViewController(url: url)
        controller.dismissButtonStyle = .close
        let delegate = Delegate(onClose: onClose)
        self.delegate = delegate
        controller.delegate = delegate
        top.present(controller, animated: true)
    }

    private static func topController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}

/// „Hast du ein Ticket geholt?“ kommt pro Party nur einmal.
enum TicketQuestion {
    private static let key = "ticketAskedParties"

    static func wasAsked(_ party: UUID) -> Bool {
        (UserDefaults.standard.stringArray(forKey: key) ?? []).contains(party.uuidString)
    }

    static func markAsked(_ party: UUID) {
        guard !wasAsked(party) else { return }
        // Nur die letzten 200, damit die Liste nicht endlos wächst.
        let ids = (UserDefaults.standard.stringArray(forKey: key) ?? []) + [party.uuidString]
        UserDefaults.standard.set(Array(ids.suffix(200)), forKey: key)
    }
}

// MARK: Karten

/// Alle Preise in einer Karte. Gibt es nur den normalen Preis, bleibt es bei der Kachel `Eintritt`.
struct PricesCard: View {
    let prices: [(label: String, price: Double)]
    let note: String?

    var body: some View {
        GlassCard {
            CardHeader(icon: "ticket", title: "Eintritt")
            VStack(spacing: 10) {
                ForEach(prices, id: \.label) { row in
                    HStack {
                        Text(row.label).foregroundStyle(.secondary)
                        Spacer(minLength: 8)
                        Text(PartyFormat.price(row.price)).font(.headline).foregroundStyle(Color(.label))
                    }
                    .accessibilityElement(children: .combine)
                }
                if let note {
                    Text(note)
                        .font(prices.isEmpty ? .body : .footnote)
                        .foregroundStyle(prices.isEmpty ? Color(.label) : .secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.top, 12)
        }
    }
}

/// Ablauf: Uhrzeit links, was passiert rechts.
struct ScheduleCard: View {
    let items: [PartyScheduleItem]

    var body: some View {
        GlassCard {
            CardHeader(icon: "clock", title: "Ablauf")
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        Text(item.time).font(.headline).monospacedDigit().foregroundStyle(Color(.label))
                        Text(item.title).foregroundStyle(Color(.label).opacity(0.9))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, 12)
        }
    }
}

/// `WhatsApp-Gruppe beitreten`: eine Zeile wie der Party-Chat, die ganze Karte ist der Knopf.
/// Den Link gibt der Server nur Gastgebern und Leuten, die dabei sind (RLS auf party_whatsapp).
struct WhatsAppCard: View {
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            GlassCard {
                HStack(spacing: 14) {
                    Image(systemName: "phone.bubble.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Color(.label))
                        .frame(width: 46, height: 46)
                        .background(Color(.label).opacity(0.14), in: Circle())
                    Text("WhatsApp-Gruppe beitreten").font(.headline).foregroundStyle(Color(.label))
                    Spacer(minLength: 8)
                    Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
