import Supabase
import SwiftUI

/// Wächst areuout, und wo gehen Leute verloren? Der Trichter je Woche, nur für Admins
/// (get_growth_stats prüft das selbst). Nur Summen, keine Personen.
struct GrowthView: View {
    var sample: [GrowthWeek]?
    @State private var weeks: [GrowthWeek] = []
    @State private var isLoading = true
    @State private var loadFailed = false

    var body: some View {
        List {
            if loadFailed {
                LoadFailedView(message: "Die Zahlen konnten nicht geladen werden.") { await load() }
                    .listRowBackground(Color.clear)
            }
            ForEach(weeks) { week in
                Section {
                    step("Ohne Konto geöffnet", week.guestStarts)
                    step("Party ohne Konto angesehen", week.guestParties)
                    step("Anmeldung gesehen", week.loginsShown)
                    step("Neue Konten", week.accounts, isKey: true)
                    step("Mit Profil", week.profiles, of: week.accounts)
                    step("In 7 Tagen aktiv", week.activated, of: week.accounts, isKey: true)
                    step("Nach 7 Tagen zurück", week.returned, of: week.accounts, isKey: true)
                    step("Geteilt", week.shares)
                } header: {
                    Text("Woche ab \(week.day)")
                }
            }
        }
        .overlay { if isLoading && weeks.isEmpty { PageLoader() } }
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
        .navigationTitle("Wachstum")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { await load() }
    }

    private func step(_ title: String, _ value: Int, of total: Int? = nil, isKey: Bool = false) -> some View {
        HStack {
            Text(title)
            Spacer()
            if let total, total > 0 {
                Text("\(Int((Double(value) / Double(total) * 100).rounded())) %").foregroundStyle(.secondary)
            }
            Text("\(value)").monospacedDigit().frame(minWidth: 36, alignment: .trailing)
        }
        .fontWeight(isKey ? .semibold : .regular)
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        defer { isLoading = false }
        if let sample { weeks = sample; return }
        do {
            weeks = try await supabase.rpc("get_growth_stats").execute().value
            loadFailed = false
        } catch {
            loadFailed = weeks.isEmpty
        }
    }
}

nonisolated struct GrowthWeek: Decodable, Identifiable {
    let week: String
    let accounts, profiles, activated, returned: Int
    let guestStarts, guestParties, loginsShown, shares: Int

    var id: String { week }
    /// `2026-12-21` → `21.12.`
    var day: String {
        let parts = week.split(separator: "-")
        return parts.count == 3 ? "\(parts[2]).\(parts[1])." : week
    }

    enum CodingKeys: String, CodingKey {
        case week, accounts, profiles, activated, returned, shares
        case guestStarts = "guest_starts"
        case guestParties = "guest_parties"
        case loginsShown = "logins_shown"
    }
}

#if DEBUG
extension GrowthWeek {
    static let samples = [
        GrowthWeek(week: "2026-12-21", accounts: 40, profiles: 36, activated: 12, returned: 9, guestStarts: 180, guestParties: 96, loginsShown: 61, shares: 11),
    ]
}
#endif
