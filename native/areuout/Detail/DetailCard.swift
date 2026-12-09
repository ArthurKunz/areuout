import SwiftUI

/// Eine Karte im Party-Detail: farbiges Icon, Titel, Wert in Grau, optional ein Link unten.
struct DetailCardItem {
    let icon: String
    let color: Color
    let title: String
    let value: String?
    var isHalf = false
    var link: (title: String, action: () -> Void)?
    /// Rote Zahl oben rechts, wie an App-Symbolen (ungelesene Nachrichten im Chat).
    var badge: Int?
}

struct DetailCard: View {
    let item: DetailCardItem
    @Environment(\.detailCardFill) private var cardFill

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                Image(systemName: item.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(item.color, in: Circle())
                Spacer()
                if let badge = item.badge, badge > 0 {
                    Text(badge > 99 ? "99+" : "\(badge)")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .frame(minWidth: 22, minHeight: 22)
                        .background(Color.appDestructive, in: Capsule())
                        .accessibilityLabel(badge == 1 ? "1 neue Nachricht" : "\(badge) neue Nachrichten")
                }
            }
            .padding(.bottom, 2)
            Text(item.title)
                .font(.headline)
            if let value = item.value {
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let link = item.link {
                Divider().padding(.vertical, 4)
                Button(action: link.action) {
                    HStack {
                        Text(link.title)
                        Spacer()
                        Image(systemName: "chevron.right")
                    }
                    .font(.subheadline.weight(.semibold))
                }
                .tint(Color.accentColor)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardFill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// Deutsche Anzeige von Datum, Uhrzeit, Preis und Kategorie (Native Redesign 11a).
enum PartyFormat {
    private static let berlin = TimeZone(identifier: "Europe/Berlin")!

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.timeZone = berlin
        formatter.dateFormat = format
        return formatter
    }

    private static let shortDate = formatter("dd.MM.yy")
    private static let clock = formatter("HH:mm")
    private static let longDate = formatter("EE, d. MMMM")

    /// `26.11.26`
    static func date(_ date: Date) -> String { shortDate.string(from: date) }

    /// `23:00 - 02:00 Uhr`, nur Start, oder `Ganztägig`.
    static func time(_ detail: PartyDetail) -> String {
        if detail.isAllDay == true { return "Ganztägig" }
        let start = clock.string(from: detail.eventDate)
        guard let end = detail.endsAt else { return "\(start) Uhr" }
        return "\(start) - \(clock.string(from: end)) Uhr"
    }

    /// `Fr., 18. Dezember · 20:00 - 03:00 Uhr` (Kopf der Detailseite).
    static func headline(_ detail: PartyDetail) -> String {
        "\(longDate.string(from: detail.eventDate)) · \(time(detail))"
    }

    /// `Mo., 23. November um 18:00 Uhr` (Karten im Parties-Tab).
    static func cardDate(_ date: Date, allDay: Bool) -> String {
        let day = longDate.string(from: date)
        return allDay ? day : "\(day) um \(clock.string(from: date)) Uhr"
    }

    private static let dayMonth = formatter("d. MMM")
    private static let monthName = formatter("LLLL")

    /// `18. Dez` (Karten im Parties-Tab).
    static func shortDay(_ date: Date) -> String {
        let text = dayMonth.string(from: date)
        return text.hasSuffix(".") ? String(text.dropLast()) : text
    }

    /// `Heute, 23:00 Uhr`, `Morgen, 23:00 Uhr` oder `16. Dez, 23:00 Uhr`; ganztägig ohne Uhrzeit.
    static func dayAndTime(_ date: Date, allDay: Bool) -> String {
        let day = switch daysUntil(date) {
        case 0: "Heute"
        case 1: "Morgen"
        default: shortDay(date)
        }
        return allDay ? day : "\(day), \(clock.string(from: date)) Uhr"
    }

    private static let weekday = formatter("EE")
    private static let dayNumber = formatter("d")
    private static let monthShort = formatter("MMM")
    private static let ticketDate = formatter("EE, d. MMM")

    /// `Fr., 11. Dezember · 21:00 Uhr` (große Invite-Karten im Parties-Tab).
    static func longDay(_ date: Date, allDay: Bool) -> String {
        let day = longDate.string(from: date)
        return allDay ? day : "\(day) · \(clock.string(from: date)) Uhr"
    }

    /// `Sa. · 23:00` (kleine Invite-Karten).
    static func weekdayTime(_ date: Date, allDay: Bool) -> String {
        let day = weekday.string(from: date)
        return allDay ? day : "\(day) · \(clock.string(from: date))"
    }

    /// `Fr., 11. Dez. · 21:00` (Tickets unter Zugesagt).
    static func ticketDay(_ date: Date, allDay: Bool) -> String {
        let day = ticketDate.string(from: date)
        return allDay ? day : "\(day) · \(clock.string(from: date))"
    }

    /// `DEZ`, `10`, `Do.` für das Kalenderblatt unter Upcoming.
    static func calendarSheet(_ date: Date) -> (month: String, day: String, weekday: String) {
        let month = monthShort.string(from: date).replacingOccurrences(of: ".", with: "").uppercased()
        return (month, dayNumber.string(from: date), weekday.string(from: date))
    }

    /// `21:00`.
    static func clockTime(_ date: Date) -> String { clock.string(from: date) }

    /// `Dezember`.
    static func month(_ date: Date) -> String { monthName.string(from: date) }

    /// `in 5h`, `in 3 Tagen`, `in 2 Wochen` (Label an „Deine nächste Party“).
    static func countdown(_ date: Date) -> String {
        let minutes = Int(date.timeIntervalSinceNow / 60)
        if minutes <= 0 { return "Läuft" }
        if minutes < 60 { return "in \(minutes) Min" }
        if minutes < 24 * 60 { return "in \(minutes / 60)h" }
        let days = max(1, daysUntil(date))
        if days < 14 { return days == 1 ? "in 1 Tag" : "in \(days) Tagen" }
        return "in \(days / 7) Wochen"
    }

    /// Kalendertage bis zur Party (Berliner Zeit), 0 heißt heute.
    static func daysUntil(_ date: Date) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = berlin
        let from = calendar.startOfDay(for: Date())
        let to = calendar.startOfDay(for: date)
        return max(0, calendar.dateComponents([.day], from: from, to: to).day ?? 0)
    }

    /// `5,50 €`, `0` ist `Kostenlos`.
    static func price(_ value: Double) -> String {
        if value == 0 { return "Kostenlos" }
        return value.formatted(.currency(code: "EUR").locale(Locale(identifier: "de_DE")))
    }

    /// `ab 18 Jahren`.
    static func minAge(_ age: Int) -> String { "ab \(age) Jahren" }

    static func category(_ value: String?, other: String?) -> String? {
        switch value {
        case "house": "Hausparty"
        case "birthday": "Geburtstag"
        case "club": "Club"
        case "school": "Schul- / Uni-Party"
        case "open_air": "Open-air"
        case "festival": "Festival"
        case "other": other ?? "Etwas anderes"
        default: nil
        }
    }
}
