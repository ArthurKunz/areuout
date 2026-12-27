import Foundation

/// Wann: `Heute` und `Wochenende` mit einem Tipp, sonst ein Tag aus dem Kalender.
/// Eine Partynacht endet um 6 Uhr: wer um 1 Uhr nachts auf `Heute` tippt, sieht, was gerade läuft.
nonisolated enum PartyWhen: Equatable {
    case today, weekend
    case day(Date)

    private static let nightEnd = 6

    /// Ob eine Party in diesen Zeitraum fällt. `Heute` und `Wochenende` lassen Vergangenes weg.
    func matches(start: Date, end: Date?, allDay: Bool, now: Date = .now, calendar: Calendar = .berlin) -> Bool {
        func midnight(_ days: Int, after date: Date) -> Date { calendar.date(byAdding: .day, value: days, to: date)! }
        // Bis 6 Uhr gehört die Nacht noch zum Vortag, auch in der Nacht auf Montag.
        let today = midnight(Self.isNight(now, calendar: calendar) ? -1 : 0, after: calendar.startOfDay(for: now))
        /// Beginnt vor dem Ende der Nacht auf diesen Tag; ganztägig zählt nur der Kalendertag.
        func starts(before day: Date) -> Bool {
            start < (allDay ? day : calendar.date(bySettingHour: Self.nightEnd, minute: 0, second: 0, of: day)!)
        }
        let over = Self.end(start: start, end: end, allDay: allDay, calendar: calendar)

        switch self {
        case .today:
            return starts(before: midnight(1, after: today)) && over > now
        case .weekend:
            // 1 = Sonntag … 6 = Freitag, 7 = Samstag. Am Wochenende selbst das laufende.
            let weekday = calendar.component(.weekday, from: today)
            let friday = midnight(weekday == 1 ? -2 : weekday == 7 ? -1 : 6 - weekday, after: today)
            // Ab Freitagmittag, damit die Nacht von Donnerstag auf Freitag nicht mitzählt.
            let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: friday)!
            return starts(before: midnight(3, after: friday)) && over > max(now, noon)
        case .day(let date):
            let first = calendar.startOfDay(for: date)
            return start < midnight(1, after: first) && (end ?? start) >= first
        }
    }

    static func isNight(_ now: Date, calendar: Calendar = .berlin) -> Bool {
        calendar.component(.hour, from: now) < nightEnd
    }

    /// Wann eine Party vorbei ist. Ohne Ende zählt sie 6 Stunden, ganztägig bis Mitternacht.
    static func end(start: Date, end: Date?, allDay: Bool, calendar: Calendar = .berlin) -> Date {
        if let end { return end }
        guard allDay else { return start.addingTimeInterval(6 * 3600) }
        return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: start))!
    }

    /// Leerer Zustand, wenn in diesem Zeitraum nichts stattfindet.
    var emptyText: String {
        switch self {
        case .today: "Heute gibt es keine Party"
        case .weekend: "Am Wochenende gibt es noch keine Party"
        case .day: "An diesem Tag gibt es keine Party"
        }
    }
}

nonisolated extension Calendar {
    /// Die Partys sind in Leipzig: `Heute` meint den Tag dort, wie alle Uhrzeiten in der App.
    static let berlin: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "de_DE")
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()
}
