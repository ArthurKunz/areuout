import Foundation
import Supabase

// Ohne Konto umschauen (2026-12-25): wer die App zum ersten Mal öffnet, sieht sofort Partys.
// Der Server gibt dafür nur Partys heraus, die areuout selbst listet, nie die von Nutzern.

enum PublicParties {
    static var isSignedOut: Bool { supabase.auth.currentUser == nil }

    /// Alle Partys für Karte und Liste: mit Konto alle, ohne Konto die von areuout.
    static func explore() async throws -> [PartySummary] {
        let list: [PartySummary] = try await supabase
            .rpc(isSignedOut ? "get_public_parties" : "get_explore_parties")
            .execute()
            .value
        WeekendNotice.shared.update(list)
        return list
    }

    /// Eine einzelne Party ohne Konto. Nil heißt: privat, vorbei oder nicht von areuout.
    static func detail(_ id: UUID) async throws -> GuestParty? {
        try await supabase.rpc("get_public_party", params: ["p_event_id": id]).execute().value
    }

    /// Ob die App ohne Konto etwas zu zeigen hat. Der letzte Stand reicht; sonst einmal laden,
    /// höchstens 3 Sekunden. Ohne Partys oder ohne Netz bleibt es bei der Startseite.
    static func isAvailable() async -> Bool {
        if FeedCache.shared.snapshot.explore?.contains(where: { !$0.isOver }) == true { return true }
        let list = await withTaskGroup(of: [PartySummary]?.self) { group in
            group.addTask { try? await explore() }
            group.addTask {
                try? await Task.sleep(for: .seconds(3))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        guard let list, !list.isEmpty, isSignedOut else { return false }
        FeedCache.shared.update { $0.explore = list }
        return true
    }
}

/// get_public_party liefert Party und Listen-Angaben in einem Objekt.
nonisolated struct GuestParty: Decodable {
    let detail: PartyDetail
    let agent: AgentInfo

    init(from decoder: Decoder) throws {
        detail = try PartyDetail(from: decoder)
        agent = try AgentInfo(from: decoder)
    }
}

/// Zählt, wie oft etwas passiert: eine Zahl pro Tag auf dem Server, ohne Kennung und ohne Person.
enum Growth {
    enum Event: String {
        case guestStart = "guest_start"
        case guestParty = "guest_party"
        case loginShown = "login_shown"
        case share
    }

    static func count(_ event: Event) {
        #if !DEBUG
        Task { _ = try? await supabase.rpc("count_event", params: ["p_name": event.rawValue]).execute() }
        #endif
    }
}
