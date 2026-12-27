import Foundation
import Observation
import SwiftUI
import UserNotifications

/// `Donnerstags: das Wochenende`. Wer Mitteilungen erlaubt hat, bekommt sie automatisch, auch ohne
/// Konto (Arthur 2026-12-25); ausschalten geht in den Einstellungen. Geplant wird auf dem Gerät aus
/// der zuletzt geladenen Liste; der Server erfährt nichts davon.
@MainActor
@Observable
final class WeekendNotice {
    static let shared = WeekendNotice()

    private static let offKey = "weekendNoticeOff"
    private static let prefix = "weekend-notice-"
    /// Ob iOS Mitteilungen erlaubt; nil, solange das noch nicht gelesen ist.
    private var isAllowed: Bool?
    private var isTurnedOff = UserDefaults.standard.bool(forKey: offKey)
    @ObservationIgnored private var parties: [PartySummary] = []
    @ObservationIgnored private var running: Task<Void, Never>?

    var isOn: Bool { isAllowed == true && !isTurnedOff }
    /// Die Karte in der Liste fragt nach der Erlaubnis, also nur, solange sie fehlt.
    var showsCard: Bool { isAllowed == false && !isTurnedOff }

    private init() {
        checkPermission()
        // Auch nach dem Dialog von iOS und nach einem Besuch in den iPhone-Einstellungen.
        Task {
            for await _ in NotificationCenter.default.notifications(named: UIApplication.didBecomeActiveNotification).map({ _ in }) {
                checkPermission()
            }
        }
    }

    /// Liest die Erlaubnis neu und plant um, wenn sie sich geändert hat.
    func checkPermission() {
        Task {
            let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            let allowed = [.authorized, .provisional, .ephemeral].contains(status)
            guard allowed != isAllowed else { return }
            isAllowed = allowed
            plan()
        }
    }

    /// Fragt nach der Erlaubnis für alle Mitteilungen. Falsch, wenn iOS sie nicht gibt.
    func turnOn() async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) == true else { return false }
        isAllowed = true
        setTurnedOff(false)
        // Mit Konto gleich auch die übrigen: Token anmelden und an eigene Partys erinnern.
        PushManager.shared.refresh()
        PartyReminders.shared.refresh()
        return true
    }

    func turnOff() { setTurnedOff(true) }

    /// Nach jedem Laden der Liste: abgesagte und neue Partys stimmen dann wieder.
    func update(_ parties: [PartySummary]) {
        self.parties = parties
        plan()
    }

    private func setTurnedOff(_ value: Bool) {
        isTurnedOff = value
        UserDefaults.standard.set(value, forKey: Self.offKey)
        plan()
    }

    private func plan() {
        running?.cancel()
        running = Task {
            let center = UNUserNotificationCenter.current()
            let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.prefix) }
            guard !Task.isCancelled else { return }
            center.removePendingNotificationRequests(withIdentifiers: old)
            guard isOn else { return }
            let open = parties.filter(\.isPublic).map {
                WeekendPlan.Party(title: $0.title, start: $0.eventDate, end: $0.endsAt, allDay: $0.isAllDay ?? false, minAge: $0.minAge)
            }
            for notice in WeekendPlan.notices(open, under18: UserDefaults.standard.bool(forKey: PartyAge.key)) {
                guard !Task.isCancelled else { return }
                let content = UNMutableNotificationContent()
                content.title = "Dein Wochenende in Leipzig"
                content.body = notice.text
                content.sound = .default
                content.userInfo = ["open": "weekend"]
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, notice.date.timeIntervalSinceNow), repeats: false)
                let id = Self.prefix + String(Int(notice.date.timeIntervalSince1970))
                try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            }
        }
    }
}

/// `Unter 18`: gemerkt nur auf diesem Gerät, gilt für Karte, Liste und Wochenend-Mitteilung.
nonisolated enum PartyAge {
    static let key = "under18"

    /// Ohne Angabe bleibt die Party drin: ausgeblendet wird nur, was sicher erst ab 18 ist.
    static func fits(_ minAge: Int?, under18: Bool) -> Bool { !under18 || (minAge ?? 0) < 18 }
}

/// Wann die Mitteilung kommt und was darin steht: die nächsten vier Donnerstage um 17 Uhr, aber
/// nur, wenn für das Wochenende danach schon Partys bekannt sind.
nonisolated enum WeekendPlan {
    struct Party {
        let title: String
        let start: Date
        let end: Date?
        let allDay: Bool
        let minAge: Int?
    }

    static func notices(_ parties: [Party], under18: Bool, now: Date = .now, calendar: Calendar = .berlin) -> [(date: Date, text: String)] {
        (0..<28).compactMap { offset -> (date: Date, text: String)? in
            let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))!
            guard calendar.component(.weekday, from: day) == 5 else { return nil }
            let date = calendar.date(bySettingHour: 17, minute: 0, second: 0, of: day)!
            guard date > now else { return nil }
            let titles = parties
                .filter { PartyAge.fits($0.minAge, under18: under18) }
                .filter { PartyWhen.weekend.matches(start: $0.start, end: $0.end, allDay: $0.allDay, now: date, calendar: calendar) }
                .sorted { $0.start < $1.start }
                .map(\.title)
            // Keine Zahl: bis Donnerstag kommen oft noch Partys dazu.
            switch titles.count {
            case 0: return nil
            case 1: return (date, "\(titles[0]). Bist du dabei?")
            case 2: return (date, "\(titles[0]) und \(titles[1]). Wo bist du dabei?")
            default: return (date, "\(titles[0]), \(titles[1]) und mehr. Wo bist du dabei?")
            }
        }
    }
}

/// Karte in der Liste, solange Mitteilungen nicht erlaubt sind. Sagt vorher, was alles kommt.
struct WeekendNoticeCard: View {
    @State private var denied = false

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(Color.primary.opacity(0.1), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Was geht am Wochenende?").font(.headline)
                    Text("Partytipps am Donnerstag und mehr.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            Button { Task { denied = await !WeekendNotice.shared.turnOn() } } label: {
                Text("Mitteilungen aktivieren").fontWeight(.semibold).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .tint(Color.appPrimaryButton)
            .foregroundStyle(Color.appOnPrimaryButton)
            .controlSize(.large)
        }
        .padding(16)
        .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .cardBorder(cornerRadius: 24)
        .padding(.horizontal, 16)
        .weekendNoticeDenied($denied)
    }
}

extension View {
    /// iOS fragt nur einmal; danach geht es nur über die Einstellungen.
    func weekendNoticeDenied(_ isPresented: Binding<Bool>) -> some View {
        alert("Mitteilungen erlauben", isPresented: isPresented) {
            Button("Abbrechen", role: .cancel) {}
            Button("Einstellungen öffnen") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
        } message: {
            Text("Schalte in den Einstellungen die Mitteilungen für areuout ein, dann bekommst du donnerstags das Wochenende und Neues zu deinen Partys.")
        }
    }
}
