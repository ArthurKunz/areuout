import SwiftUI

// Filterleiste in Parties und Explore (Arthur 2026-12-08): eine Reihe aus Glas-Chips.
// `Heute` und `Wochenende` schalten direkt um, Datum öffnet den Kalender. Zugang und Preis wählen einen Wert und schließen sich,
// Art und Alter erlauben mehrere. Der Preis lässt sich auch frei eingeben. Ganz rechts
// setzt × alles zurück.

/// Was gefiltert wird. Nichts gewählt heißt: kein Filter. Die Zeit liegt getrennt (`when`).
struct PartyFilter: Equatable {
    /// "public" oder "private"; nil = beide.
    var visibility: String?
    var categories: Set<String> = []
    /// Höchstpreis in Euro (0 = kostenlos); nil = egal.
    var maxPrice: Double?
    /// Mindestalter der Party; 0 steht für „ohne Altersgrenze“.
    var ages: Set<Int> = []

    static let pricePresets: [Double] = [0, 10, 20]

    static func priceLabel(_ price: Double) -> String {
        price == 0 ? "Kostenlos" : "Bis \(price.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "de_DE")))) €"
    }

    static let categoryOptions = [("house", "Hausparty"), ("birthday", "Geburtstag"), ("club", "Club"), ("school", "Schul- / Uni-Party"), ("open_air", "Open-air"), ("festival", "Festival"), ("other", "Sonstiges")]
    static let ageOptions = [(0, "Ohne Altersgrenze"), (16, "Ab 16"), (18, "Ab 18"), (21, "Ab 21")]

    var isActive: Bool { visibility != nil || !categories.isEmpty || maxPrice != nil || !ages.isEmpty }

    func apply(_ parties: [PartySummary]) -> [PartySummary] {
        parties.filter { party in
            let visibilityOK = visibility.map { $0 == (party.isPublic ? "public" : "private") } ?? true
            let categoryOK = categories.isEmpty || categories.contains(party.category ?? "")
            // Ohne Preisangabe passt eine Party zu keinem Preisfilter: unbekannt ist nicht kostenlos.
            let priceOK = maxPrice.map { limit in party.price.map { $0 <= limit } ?? false } ?? true
            // Ohne Angabe gilt: keine Altersgrenze.
            let ageOK = ages.isEmpty || ages.contains(party.minAge ?? 0)
            return visibilityOK && categoryOK && priceOK && ageOK
        }
    }
}

struct PartyFilterBar: View {
    @Binding var filter: PartyFilter
    @Binding var when: PartyWhen?
    @AppStorage(PartyAge.key) private var under18 = false
    @State private var showCalendar = false
    @State private var showPriceInput = false
    @State private var priceText = ""

    private var calendar: Calendar { .berlin }
    private static let german = Locale(identifier: "de_DE")

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                quickChip("Heute", .today)
                quickChip("Wochenende", .weekend)
                under18Chip
                dateChip
                visibilityChip
                categoryChip
                priceChip
                ageChip
                if filter.isActive || when != nil || under18 {
                    Button {
                        under18 = false
                        filter = PartyFilter()
                        when = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color(.label))
                            .frame(width: 38, height: 38)
                            .glassEffect(.regular.interactive(), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Filter zurücksetzen")
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.vertical, 4)
            .motion(.snappy, value: filter)
            .motion(.snappy, value: when)
        }
        .scrollIndicators(.hidden)
        .contentMargins(.horizontal, 20, for: .scrollContent)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .sheet(isPresented: $showCalendar) { calendarSheet }
        .alert("Höchstpreis", isPresented: $showPriceInput) {
            TextField("Betrag in €", text: $priceText)
                .keyboardType(.decimalPad)
            Button("Abbrechen", role: .cancel) {}
            Button("Übernehmen") {
                if let value = Double(priceText.replacingOccurrences(of: ",", with: ".")), value >= 0 {
                    filter.maxPrice = value
                }
            }
        } message: {
            Text("Partys bis zu diesem Eintritt.")
        }
    }

    // MARK: Chips

    /// Der gewählte Kalendertag; nil bei `Heute`, `Wochenende` oder ohne Auswahl.
    private var day: Date? {
        if case .day(let date) = when { date } else { nil }
    }

    /// Ein Tipp schaltet ein, der nächste wieder aus.
    private func quickChip(_ title: String, _ value: PartyWhen) -> some View {
        let isOn = when == value
        return Button {
            when = isOn ? nil : value
        } label: {
            chipLabel(nil, title, isActive: isOn)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// Bleibt an, auch nach dem Schließen der App: das Alter ändert sich nicht jeden Abend.
    private var under18Chip: some View {
        Button {
            under18.toggle()
        } label: {
            chipLabel(nil, "Unter 18", isActive: under18)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: under18)
        .accessibilityAddTraits(under18 ? .isSelected : [])
        .accessibilityHint("Blendet Partys ab 18 aus")
    }

    private var dateChip: some View {
        Button {
            showCalendar = true
        } label: {
            chipLabel("calendar", day.map(dayLabel) ?? "Datum", isActive: day != nil)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Datum")
    }

    private var visibilityChip: some View {
        Menu {
            toggle("Öffentlich", isOn: filter.visibility == "public") {
                filter.visibility = filter.visibility == "public" ? nil : "public"
            }
            toggle("Privat", isOn: filter.visibility == "private") {
                filter.visibility = filter.visibility == "private" ? nil : "private"
            }
        } label: {
            chipLabel(filter.visibility == "private" ? "lock" : "lock.open", filter.visibility.map { $0 == "public" ? "Öffentlich" : "Privat" } ?? "Zugang", isActive: filter.visibility != nil)
        }
        .accessibilityLabel("Zugang")
    }

    private var categoryChip: some View {
        Menu {
            ForEach(PartyFilter.categoryOptions, id: \.0) { value, label in
                toggle(label, isOn: filter.categories.contains(value)) { flip(&filter.categories, value) }
            }
        } label: {
            let chosen = PartyFilter.categoryOptions.filter { filter.categories.contains($0.0) }.map(\.1)
            chipLabel("tag", summary(chosen) ?? "Art", isActive: !chosen.isEmpty)
        }
        .menuActionDismissBehavior(.disabled)
        .accessibilityLabel("Art")
    }

    private var priceChip: some View {
        Menu {
            ForEach(PartyFilter.pricePresets, id: \.self) { limit in
                toggle(PartyFilter.priceLabel(limit), isOn: filter.maxPrice == limit) {
                    filter.maxPrice = filter.maxPrice == limit ? nil : limit
                }
            }
            Section {
                let custom = filter.maxPrice.flatMap { PartyFilter.pricePresets.contains($0) ? nil : $0 }
                Button {
                    priceText = custom.map { $0.formatted(.number.precision(.fractionLength(0...2)).locale(Self.german)) } ?? ""
                    showPriceInput = true
                } label: {
                    if let custom {
                        Label(PartyFilter.priceLabel(custom), systemImage: "checkmark")
                    } else {
                        Label("Höchstpreis eingeben …", systemImage: "pencil")
                    }
                }
            }
        } label: {
            chipLabel("eurosign", filter.maxPrice.map(PartyFilter.priceLabel) ?? "Preis", isActive: filter.maxPrice != nil)
        }
        .accessibilityLabel("Preis")
    }

    private var ageChip: some View {
        Menu {
            ForEach(PartyFilter.ageOptions, id: \.0) { value, label in
                toggle(label, isOn: filter.ages.contains(value)) { flip(&filter.ages, value) }
            }
        } label: {
            let chosen = PartyFilter.ageOptions.filter { filter.ages.contains($0.0) }.map { $0.0 == 0 ? "Ohne Grenze" : $0.1 }
            chipLabel("person.text.rectangle", summary(chosen) ?? "Alter", isActive: !chosen.isEmpty)
        }
        .menuActionDismissBehavior(.disabled)
        .accessibilityLabel("Alter")
    }

    /// Ohne Symbol auch ohne Pfeil: der Chip schaltet um und öffnet nichts.
    private func chipLabel(_ icon: String?, _ title: String, isActive: Bool) -> some View {
        HStack(spacing: 6) {
            if let icon { Image(systemName: icon).font(.system(size: 13, weight: .semibold)) }
            Text(title).font(.subheadline.weight(.semibold))
            if icon != nil { Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)) }
        }
        .foregroundStyle(isActive ? Color.white : Color(.label))
        .padding(.horizontal, 14)
        .frame(height: 38)
        .glassEffect(isActive ? .regular.tint(Color.appPink).interactive() : .regular.interactive(), in: Capsule())
        .contentShape(Capsule())
    }

    /// `Club`, `Club +1`; nil, wenn nichts gewählt ist.
    private func summary(_ chosen: [String]) -> String? {
        guard let first = chosen.first else { return nil }
        return chosen.count == 1 ? first : "\(first) +\(chosen.count - 1)"
    }

    private func toggle(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if isOn {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }

    private func flip<T: Hashable>(_ set: inout Set<T>, _ value: T) {
        if set.contains(value) { set.remove(value) } else { set.insert(value) }
    }

    // MARK: Datum

    /// Morgen, sonst z. B. „Fr., 11. Dez.“. `Heute` hat seinen eigenen Chip.
    private func dayLabel(_ date: Date) -> String {
        if calendar.isDateInTomorrow(date) { return "Morgen" }
        var style = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Self.german)
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }

    private var calendarSheet: some View {
        NavigationStack {
            DatePicker(
                "Datum",
                selection: Binding(
                    get: { day ?? calendar.startOfDay(for: .now) },
                    set: { newValue in
                        // Heute gewählt ist dasselbe wie der Chip `Heute`; nachts meint der noch gestern.
                        when = calendar.isDateInToday(newValue) && !PartyWhen.isNight(.now)
                            ? .today : .day(calendar.startOfDay(for: newValue))
                        showCalendar = false
                    }
                ),
                in: calendar.startOfDay(for: .now)...,
                displayedComponents: .date
            )
            .datePickerStyle(.graphical).tint(Color.appPink)
            .labelsHidden()
            .environment(\.locale, Self.german)
            .environment(\.timeZone, calendar.timeZone)
            .padding(.horizontal, 16)
            .navigationTitle("Datum")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen", systemImage: "xmark") { showCalendar = false }
                }
                if day != nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Alle Tage") {
                            when = nil
                            showCalendar = false
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .presentationDetents([.medium])
    }
}

extension Array where Element == PartySummary {
    /// Partys in diesem Zeitraum; ohne Auswahl alle.
    func on(_ when: PartyWhen?) -> [PartySummary] {
        guard let when else { return self }
        return filter { when.matches(start: $0.eventDate, end: $0.endsAt, allDay: $0.isAllDay ?? false) }
    }
}

extension PartySummary {
    var isOver: Bool { PartyWhen.end(start: eventDate, end: endsAt, allDay: isAllDay ?? false) <= .now }
}
