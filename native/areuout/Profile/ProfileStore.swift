import Foundation
import Observation
import Supabase
import UIKit

/// Das eigene Profil, geladen einmal nach dem Login. Profil- und Parties-Tab lesen daraus.
@Observable
final class ProfileStore {
    nonisolated struct Profile: Decodable {
        var firstname: String?
        var lastname: String?
        var avatarURL: String?
        var avatarColor: String

        enum CodingKeys: String, CodingKey {
            case firstname, lastname
            case avatarURL = "avatar_url"
            case avatarColor = "avatar_color"
        }
    }

    private(set) var profile: Profile?
    private(set) var userID: UUID?
    /// Konten nur über Apple oder Google haben kein Passwort; ihre Zeile `Password` fehlt.
    private(set) var hasPassword = false
    /// Admins geben Partys des Agents frei und verwalten sie wie ein Host (private.admins).
    private(set) var isAdmin = false
    /// Von einer Mitteilung des Agents gesetzt: den Admin-Bereich öffnen.
    var showAdmin = false
    /// Von einer Mitteilung `Neue Freundschaftsanfrage` gesetzt: News öffnen.
    var showNews = false
    private(set) var usesApple = false

    var fullName: String {
        [profile?.firstname, profile?.lastname].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    var initials: String { FullName.initials(first: profile?.firstname, last: profile?.lastname) }

    #if DEBUG
    /// Nur für Vorschauen ohne Login: ein Beispielprofil mit Stockfoto.
    private(set) var isSample = false

    static func sample() -> ProfileStore {
        let store = ProfileStore()
        store.isSample = true
        store.userID = UUID(uuidString: "00000000-0000-4000-8000-000000000001")
        store.profile = Profile(firstname: "Lena", lastname: "Schmidt",
                                avatarURL: "https://www.areuout.com/website/avatars/lena.jpg", avatarColor: "#F27BA6")
        return store
    }
    #endif

    func load() async {
        guard let user = try? await supabase.auth.session.user else { return }
        userID = user.id
        let providers = Set(user.identities?.map(\.provider) ?? [])
        hasPassword = providers.contains("email")
        usesApple = providers.contains("apple")
        isAdmin = (try? await supabase.rpc("am_i_admin").execute().value) ?? false
        profile = try? await supabase
            .from("profiles")
            .select("firstname, lastname, avatar_url, avatar_color")
            .eq("id", value: user.id)
            .single()
            .execute()
            .value
    }

    func updateName(_ text: String) async throws {
        guard let userID else { return }
        let parts = FullName.split(text)
        try await supabase
            .from("profiles")
            .update(["firstname": parts.first, "lastname": parts.last], returning: .minimal)
            .eq("id", value: userID)
            .execute()
        profile?.firstname = parts.first
        profile?.lastname = parts.last
    }

    /// Erst hochladen und die Zeile umstellen, dann die alte Datei löschen (wie uploadAvatar
    /// der Web-App), damit das Profil nie auf eine fehlende Datei zeigt.
    func updatePicture(_ image: UIImage) async throws {
        guard let userID else { return }
        let previous = profile?.avatarURL
        let url = try await AvatarStorage.upload(image, userID: userID)
        try await supabase
            .from("profiles")
            .update(["avatar_url": url], returning: .minimal)
            .eq("id", value: userID)
            .execute()
        profile?.avatarURL = url
        await AvatarStorage.remove(publicURL: previous)
    }

    func clear() {
        profile = nil
        userID = nil
        hasPassword = false
        isAdmin = false
        usesApple = false
    }
}
