import Foundation
import Supabase
import UserNotifications

/// Erinnerung am Partytag für gemerkte und zugesagte Partys. Nur auf diesem Gerät geplant,
/// ohne Server; die Mitteilung zeigt den Titel der Party und nie einen Namen.
@MainActor
final class PartyReminders {
    static let shared = PartyReminders()

    private static let prefix = "party-reminder-"
    /// iOS behält höchstens 64 geplante Mitteilungen; die nächsten 40 reichen.
    private static let limit = 40
    private var running: Task<Void, Never>?

    private init() {}

    /// Plant alles neu aus dem Stand des Servers, so stimmen auch verschobene und abgesagte
    /// Partys. Ohne Erlaubnis oder ohne Netz bleibt alles, wie es ist.
    func refresh() {
        running?.cancel()
        running = Task {
            // Mehrere Änderungen kurz nacheinander: nur die letzte lädt.
            try? await Task.sleep(for: .milliseconds(400))
            let center = UNUserNotificationCenter.current()
            let status = await center.notificationSettings().authorizationStatus
            guard !Task.isCancelled, [.authorized, .provisional, .ephemeral].contains(status) else { return }
            async let savedList = SavedParties.list()
            async let mineList: [PartySummary] = supabase.rpc("get_my_parties").execute().value
            guard let (saved, mine) = try? await (savedList, mineList) else { return }
            let planned = Self.requests(saved: saved, mine: mine)
            let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.prefix) }
            guard !Task.isCancelled else { return }
            center.removePendingNotificationRequests(withIdentifiers: old)
            for request in planned {
                // Abgemeldet, während geplant wird: `clear()` räumt dann hinter uns auf.
                guard !Task.isCancelled else { return }
                try? await center.add(request)
            }
        }
    }

    /// Beim Abmelden: das nächste Konto auf diesem Gerät bekommt keine fremden Erinnerungen.
    func clear() async {
        running?.cancel()
        await running?.value
        running = nil
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    private static func requests(saved: [PartySummary], mine: [PartySummary]) -> [UNNotificationRequest] {
        let status = Dictionary(mine.map { ($0.id, $0.myStatus) }, uniquingKeysWith: { first, _ in first })
        let going = mine.filter { $0.myStatus == "going" }
        // Wer abgesagt hat, wird auch an eine gemerkte Party nicht erinnert.
        let open = saved.filter { status[$0.id] != "going" && status[$0.id] != "not_going" }
        return (going.map { ($0, true) } + open.map { ($0, false) })
            .compactMap { party, isGoing in
                ReminderTime.fire(start: party.eventDate, allDay: party.isAllDay ?? false).map { (party, isGoing, $0) }
            }
            .sorted { $0.2 < $1.2 }
            .prefix(limit)
            .map { party, isGoing, date in
                let content = UNMutableNotificationContent()
                content.title = party.title
                content.body = text(party, isGoing: isGoing, firedAt: date)
                content.sound = .default
                // Derselbe Schlüssel wie bei den Push-Mitteilungen: ein Tipp öffnet die Party.
                content.userInfo = ["event_id": party.id.uuidString]
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
                return UNNotificationRequest(identifier: prefix + party.id.uuidString, content: content, trigger: trigger)
            }
    }

    private static func text(_ party: PartySummary, isGoing: Bool, firedAt date: Date) -> String {
        let when = party.isAllDay ?? false
            ? "Heute ist es so weit."
            : "\(ReminderTime.day(of: party.eventDate, firedAt: date)) um \(PartyFormat.clockTime(party.eventDate)) Uhr."
        if isGoing { return "\(when) Viel Spaß!" }
        // Wer schon angefragt hat oder auf der Warteliste steht, hat die Frage beantwortet.
        return ["requested", "waitlisted"].contains(party.myStatus ?? "") ? when : "\(when) Bist du dabei?"
    }
}

/// Wann erinnert wird: um 18 Uhr, bei früheren Partys 3 Stunden vorher, ganztägig um 10 Uhr.
/// Nie nachts: was vor 12 Uhr beginnt, meldet sich am Abend davor.
nonisolated enum ReminderTime {
    private static let berlin = Calendar.berlin

    /// Nil, wenn der Zeitpunkt schon vorbei ist.
    static func fire(start: Date, allDay: Bool, now: Date = .now) -> Date? {
        let date: Date
        if allDay {
            date = berlin.date(bySettingHour: 10, minute: 0, second: 0, of: start)!
        } else {
            // Beginnt sie nach Mitternacht (bis 6 Uhr), zählt der Abend davor.
            let evening = berlin.date(bySettingHour: 18, minute: 0, second: 0, of: start.addingTimeInterval(-6 * 3600))!
            let early = min(evening, start.addingTimeInterval(-3 * 3600))
            date = berlin.component(.hour, from: early) < 9 ? berlin.date(byAdding: .day, value: -1, to: evening)! : early
        }
        return date > now ? date : nil
    }

    /// `Heute`, nach Mitternacht `Heute Nacht`, am Vorabend einer Party am Morgen `Morgen`.
    static func day(of start: Date, firedAt date: Date) -> String {
        if berlin.isDate(start, inSameDayAs: date) { return "Heute" }
        return berlin.component(.hour, from: start) < 6 ? "Heute Nacht" : "Morgen"
    }
}
