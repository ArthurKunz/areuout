import Foundation
import Observation
import Supabase

/// Universal Links von www.areuout.com (und älteren www.areuout.de-Links) (Native Redesign 6):
/// - `/e/<code>` Host-Link: gibt Zugang, auch zu einer privaten Party.
/// - `/p/<party>` Gast-Link: öffnet nur die Party; privat heißt dann anfragen.
/// - `/u/<user>` Profil-Link: öffnet das Profil zum Folgen (Arthur 2026-12-07).
/// Kommt der Link ohne Login, wartet er hier, bis die App eingeloggt ist.
@Observable
final class DeepLinkRouter {
    /// Eine Instanz für die ganze App, damit auch Tipps auf Mitteilungen hier landen.
    static let shared = DeepLinkRouter()

    enum Target: Equatable {
        case party(UUID)
        /// Mitteilung `Neue Nachricht im Chat`: die Party und darüber gleich ihr Chat.
        case chat(UUID)
        case invite(String)
        /// Geteiltes Profil (`/u/<user>`).
        case profile(UUID)
        /// Mitteilung des Agents an den Admin (path `/admin`).
        case admin
        /// Mitteilung `Neue Freundschaftsanfrage` (open = `news`).
        case news
        /// Mitteilung `Neue Nachricht` einer Direktnachricht (open = `dm`).
        case dm(UUID)
        /// Mitteilung am Donnerstag: die Partys am Wochenende.
        case weekend
    }

    var pending: Target?
    /// Die Party, deren Chat sich öffnen soll, sobald ihr Detail weiß, dass man darf.
    var chatToOpen: UUID?

    /// true, wenn der Link zu areuout gehört (sonst ist er z. B. für Google).
    func handle(_ url: URL) -> Bool {
        // Seit 2026-12-19 ist areuout.com die Hauptadresse; ältere geteilte Links tragen noch .de.
        guard let host = url.host(), ["www.areuout.com", "areuout.com", "www.areuout.de", "areuout.de"].contains(host) else { return false }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count >= 2 else { return true }
        switch parts[0] {
        case "e": pending = .invite(parts[1])
        case "p": if let id = UUID(uuidString: parts[1]) { pending = .party(id) }
        case "u": if let id = UUID(uuidString: parts[1]) { pending = .profile(id) }
        default: break
        }
        return true
    }

    /// Host-Link auflösen. get_party_by_invite_code merkt sich dabei, dass dieser Nutzer
    /// den Link geöffnet hat; das gibt ihm den Zugang (private.invite_opens).
    static func resolveInvite(_ code: String) async -> UUID? {
        let rows: [InviteRow]? = try? await supabase
            .rpc("get_party_by_invite_code", params: ["p_invite_code": code])
            .execute()
            .value
        return rows?.first?.id
    }

    /// Worum es in einem Einladungslink geht, für die Startseite. Geht ohne Konto.
    static func invitation(_ code: String) async -> Invitation? {
        let rows: [Invitation]? = try? await supabase
            .rpc("get_party_by_invite_code", params: ["p_invite_code": code])
            .execute()
            .value
        return rows?.first
    }

    /// Der Link, den jemand teilt: der Host seinen Einladungslink, alle anderen den Gast-Link
    /// ohne Code, damit niemand den Zugang des Hosts weitergibt.
    static func guestURL(for partyID: UUID) -> URL {
        AppConfig.websiteURL.appending(path: "p/\(partyID.uuidString.lowercased())")
    }
}

nonisolated struct Invitation: Decodable {
    let title: String
    let eventDate: Date
    let backgroundURL: String?

    enum CodingKeys: String, CodingKey {
        case title
        case eventDate = "event_date"
        case backgroundURL = "background_url"
    }

    var imageURL: URL? {
        guard let backgroundURL else { return nil }
        if backgroundURL.hasPrefix("/") { return AppConfig.websiteURL.appending(path: String(backgroundURL.dropFirst())) }
        return URL(string: backgroundURL)
    }
}

private nonisolated struct InviteRow: Decodable {
    let id: UUID
}
