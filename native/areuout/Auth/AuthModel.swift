import Foundation
import Observation
import Supabase

/// Wo der Nutzer gerade steht. Die App zeigt danach Start, Onboarding oder die App selbst.
@Observable
final class AuthModel {
    enum Phase: Equatable {
        case loading
        case signedOut
        case onboarding
        case signedIn
        case failed(String)
    }

    private(set) var phase: Phase = .loading
    /// Name aus Apple oder Google, als Vorschlag im Onboarding.
    private(set) var suggestedName = ""

    /// Während der E-Mail-Registrierung: nach dem Code ist der Nutzer schon eingeloggt, muss
    /// aber erst sein Passwort setzen. Solange bleibt die Phase stehen.
    var isSettingPassword = false

    /// Direkt nach dem Onboarding: Vorname für die Begrüßung beim ersten Eintritt in die App.
    /// Die Begrüßung setzt es danach wieder auf nil.
    var welcomeName: String?

    /// Onboarding fertig: Begrüßung vormerken, dann in die App.
    func finishOnboarding(firstname: String?) async {
        welcomeName = firstname ?? ""
        await refresh()
        if phase != .signedIn { welcomeName = nil }
    }

    func start() async {
        for await (_, session) in supabase.auth.authStateChanges {
            await update(for: session)
            // Auch wenn die Sitzung von selbst endet (z. B. abgelaufen), nicht nur bei `Ausloggen`.
            if session == nil { await PartyReminders.shared.clear() }
        }
    }

    /// Nach dem Passwort oder dem Onboarding: Phase neu bestimmen.
    func refresh() async {
        await update(for: try? await supabase.auth.session)
    }

    func signOut() async {
        isSettingPassword = false
        // Vorher, solange die Sitzung das Löschen des Tokens noch erlaubt.
        await PushManager.shared.forgetThisDevice()
        try? await supabase.auth.signOut()
        FeedCache.shared.clear()
        await PartyReminders.shared.clear()
        phase = .signedOut
    }

    private func update(for session: Session?) async {
        guard !isSettingPassword else { return }
        guard let session else {
            phase = .signedOut
            return
        }
        // Tempo (2026-12-11): Hatte dieses Konto auf dem Gerät schon ein Profil, geht die App
        // sofort auf; die Prüfung unten läuft dahinter und korrigiert, falls nötig.
        let isKnown = Self.knownProfiles.contains(session.user.id.uuidString)
        if isKnown { phase = .signedIn }
        do {
            let rows: [ProfileID] = try await supabase
                .from("profiles")
                .select("id")
                .eq("id", value: session.user.id)
                .execute()
                .value
            if rows.isEmpty {
                Self.knownProfiles.remove(session.user.id.uuidString)
                suggestedName = Self.name(from: session.user)
                phase = .onboarding
            } else {
                Self.knownProfiles.insert(session.user.id.uuidString)
                phase = .signedIn
            }
        } catch {
            // Bekanntes Konto ohne Netz: die App bleibt offen, die Seiten zeigen ihren letzten Stand.
            if !isKnown {
                phase = .failed("Dein Profil konnte nicht geladen werden. Prüf deine Verbindung.")
            }
        }
    }

    /// Konten, die auf diesem Gerät schon ein Profil hatten (nur IDs).
    private static var knownProfiles: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "knownProfiles") ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: "knownProfiles") }
    }

    /// Apple legt Vor- und Nachname in given_name/family_name ab (siehe AuthService),
    /// Google den ganzen Namen in full_name oder name.
    private static func name(from user: User) -> String {
        let meta = user.userMetadata
        let given = meta["given_name"]?.stringValue ?? ""
        let family = meta["family_name"]?.stringValue ?? ""
        let combined = "\(given) \(family)".trimmingCharacters(in: .whitespaces)
        if !combined.isEmpty { return combined }
        return meta["full_name"]?.stringValue ?? meta["name"]?.stringValue ?? ""
    }
}

nonisolated private struct ProfileID: Decodable {
    let id: UUID
}
