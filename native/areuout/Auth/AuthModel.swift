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
    /// Ohne Konto: es gibt Partys zum Umschauen. Sonst bleibt es bei der Startseite.
    private(set) var canLookAround = false
    /// Jemand ohne Konto wollte etwas, das eines braucht, oder hat sich gerade abgemeldet.
    private(set) var wantsLogin = false
    /// Was sich nach dem Anmelden (oder nach `Erst umschauen`) wieder öffnet.
    private var afterLogin: DeepLinkRouter.Target?

    /// Was jemand ohne Konto angetippt hat; passiert nach dem Anmelden von selbst.
    enum Wish: Equatable { case going(UUID), save(UUID) }
    var wish: Wish?

    var isGuest: Bool { phase == .signedOut }
    /// Der wartende Link, für die Startseite: `Du bist eingeladen`.
    var loginTarget: DeepLinkRouter.Target? { afterLogin }

    func askLogin(for target: DeepLinkRouter.Target? = nil, wish: Wish? = nil) {
        afterLogin = target
        self.wish = wish
        wantsLogin = true
        Growth.count(.loginShown)
    }

    /// `Erst umschauen`: zurück zu den Partys. Eine Party, von der man kam, geht wieder auf;
    /// ein Einladungslink nicht, der führt ohne Konto nur wieder hierher.
    func lookAround() {
        DeepLinkRouter.shared.pending = nil
        if case .party(let id) = afterLogin, openedAsGuest.contains(id) { DeepLinkRouter.shared.pending = .party(id) }
        afterLogin = nil
        wish = nil
        wantsLogin = false
    }

    /// Partys, die ohne Konto wirklich zu sehen waren.
    var openedAsGuest = Set<UUID>()

    private func signedIn() {
        // Ein Link, der inzwischen angetippt wurde, geht vor.
        if let afterLogin, DeepLinkRouter.shared.pending == nil { DeepLinkRouter.shared.pending = afterLogin }
        afterLogin = nil
        wantsLogin = false
        phase = .signedIn
    }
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
        // Der Hinweis auf die Änderungen vom Dezember ist für Konten, die es schon gab.
        UserDefaults.standard.set(true, forKey: "notice.friendsAndProfiles.2026-12")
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
        // Zuerst: sonst blitzt beim Abmelden kurz die Ansicht ohne Konto auf.
        wantsLogin = true
        // Vorher, solange die Sitzung das Löschen des Tokens noch erlaubt.
        await PushManager.shared.forgetThisDevice()
        try? await supabase.auth.signOut()
        FeedCache.shared.clear()
        await PartyReminders.shared.clear()
        phase = .signedOut
        canLookAround = await PublicParties.isAvailable()
    }

    private func update(for session: Session?) async {
        guard !isSettingPassword else { return }
        guard let session else {
            if phase != .signedOut {
                // Eine abgelaufene Sitzung führt zur Anmeldung, nicht still in die Ansicht ohne Konto.
                if phase == .signedIn { wantsLogin = true }
                canLookAround = await PublicParties.isAvailable()
                if canLookAround, !wantsLogin { Growth.count(.guestStart) }
            }
            phase = .signedOut
            return
        }
        // Tempo (2026-12-11): Hatte dieses Konto auf dem Gerät schon ein Profil, geht die App
        // sofort auf; die Prüfung unten läuft dahinter und korrigiert, falls nötig.
        let isKnown = Self.knownProfiles.contains(session.user.id.uuidString)
        if isKnown { signedIn() }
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
                signedIn()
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
