import SwiftUI

// Einmaliger Hinweis nach dem Update mit Freunden und Profilen (Datenschutz § 17: bei
// wesentlichen Änderungen weisen wir in der App darauf hin; Arthur 2026-12-07).

extension View {
    /// Zeigt den Hinweis einmal pro Gerät, sobald die App eingeloggt ist.
    /// `force` nur für die Vorschau ohne Login.
    func profileNotice(force: Bool = false) -> some View {
        modifier(ProfileNoticeModifier(force: force))
    }
}

private struct ProfileNoticeModifier: ViewModifier {
    let force: Bool
    @AppStorage("notice.friendsAndProfiles.2026-12") private var seen = false
    @State private var isPresented = false

    func body(content: Content) -> some View {
        content
            .task {
                guard force || !seen else { return }
                // Erst die App aufbauen lassen, dann das Sheet.
                try? await Task.sleep(for: .milliseconds(600))
                isPresented = true
            }
            .sheet(isPresented: $isPresented, onDismiss: { seen = true }) {
                ProfileNoticeSheet { isPresented = false }
                    .withoutTabBarClearance()
            }
    }
}

struct ProfileNoticeSheet: View {
    let done: () -> Void
    @State private var showPolicy = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    VStack(spacing: 12) {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 44, weight: .semibold))
                            .foregroundStyle(Color(.label))
                        Text("Neu: Freunde und Profile")
                            .font(.title2.bold())
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 32)

                    VStack(alignment: .leading, spacing: 20) {
                        row("person.crop.circle", "Alle, die angemeldet sind, sehen deinen Namen, dein Bild, deine Zähler und die Partys, die du hostest.")
                        row("person.2", "Nur deine Freunde sehen deine Freundesliste und die Partys, zu denen du zugesagt hast.")
                        row("hand.raised", "Wen du blockierst, der sieht dein Profil nicht und findet dich nicht in der Suche.")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Button("Datenschutzerklärung ansehen") { showPolicy = true }
                        .font(.subheadline.weight(.semibold))
                        .tint(Color(.label))
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 24)
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: done) {
                    Text("Verstanden")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .tint(Color(.label))
                .foregroundStyle(Color(.systemBackground))
                .padding(.horizontal, 28)
                .padding(.bottom, 12)
            }
            .background(Color.appBackground)
            .navigationDestination(isPresented: $showPolicy) {
                LegalDocumentView(slug: "datenschutz", fallbackTitle: "Datenschutzerklärung")
            }
        }
        .presentationDetents([.large])
    }

    private func row(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .medium))
                .frame(width: 32)
                .foregroundStyle(Color(.label))
            Text(text)
                .font(.body)
                .foregroundStyle(Color(.label))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
