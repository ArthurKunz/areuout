import AuthenticationServices
import PhotosUI
import Supabase
import SwiftUI

/// Rahmen der Profil-Sheets aus den Mockups: Titel in der Mitte, ✗ links, Bestätigen rechts.
private struct ProfileSheetFrame<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var confirm: (() -> Void)?
    var canConfirm = true
    var isBusy = false
    @ViewBuilder let content: Content

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(Color.appBackground)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                    }
                    if let confirm {
                        ToolbarItem(placement: .confirmationAction) {
                            if isBusy {
                                ProgressView()
                            } else {
                                Button(role: .confirm, action: confirm)
                                    .disabled(!canConfirm)
                            }
                        }
                    }
                }
        }
    }
}

private func errorBinding(_ value: Binding<String?>) -> Binding<Bool> {
    Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
}

// MARK: Name

struct NameSheet: View {
    @Environment(ProfileStore.self) private var profile
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var isBusy = false
    @State private var errorMessage: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        ProfileSheetFrame(title: "Name", confirm: save, canConfirm: FullName.problem(in: text) == nil, isBusy: isBusy) {
            VStack(spacing: 8) {
                TextField("Vor- und Nachname", text: $text)
                    .multilineTextAlignment(.center)
                    .textContentType(.name)
                    .submitLabel(.done)
                    .onSubmit(save)
                    .focused($isFocused)
                    .capsuleField()
                if let problem = FullName.problem(in: text), !text.isEmpty {
                    Text(problem).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            }
            .padding(24)
        }
        .onAppear {
            text = profile.fullName
        }
        .focusSoon { isFocused = true }
        .alert("Das ging nicht", isPresented: errorBinding($errorMessage)) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func save() {
        guard FullName.problem(in: text) == nil, !isBusy else { return }
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                try await profile.updateName(text)
                dismiss()
            } catch {
                errorMessage = "Dein Name konnte nicht gespeichert werden."
            }
        }
    }
}

// MARK: Password

struct PasswordSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var email = ""
    @State private var isBusy = false
    @State private var errorMessage: String?
    @FocusState private var focused: Bool?

    var body: some View {
        ProfileSheetFrame(
            title: "Password",
            confirm: save,
            canConfirm: PasswordRules.firstProblem(in: password) == nil,
            isBusy: isBusy
        ) {
            VStack(alignment: .leading, spacing: 8) {
                if !email.isEmpty {
                    UsernameField(email: email)
                }
                PasswordField(placeholder: "Neues Password", text: $password, contentType: .newPassword, focus: $focused, focusValue: true, onSubmit: save)
                if let problem = PasswordRules.firstProblem(in: password), !password.isEmpty {
                    Text(problem).font(.footnote).foregroundStyle(.secondary).padding(.leading, 20)
                }
            }
            .padding(24)
        }
        .focusSoon { focused = true }
        .task { email = supabase.auth.currentUser?.email ?? "" }
        .alert("Das ging nicht", isPresented: errorBinding($errorMessage)) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func save() {
        guard PasswordRules.firstProblem(in: password) == nil, !isBusy else { return }
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                try await AuthService.setPassword(password)
                dismiss()
            } catch {
                errorMessage = AuthService.message(for: error)
            }
        }
    }
}

// MARK: Blockierte Personen

struct BlockedSheet: View {
    nonisolated private struct BlockedUser: Decodable, Identifiable {
        let id: UUID
        let firstname: String?
        let lastname: String?
        let avatarURL: String?
        let avatarColor: String

        enum CodingKeys: String, CodingKey {
            case id, firstname, lastname
            case avatarURL = "avatar_url"
            case avatarColor = "avatar_color"
        }

        var name: String { [firstname, lastname].compactMap { $0 }.joined(separator: " ") }
    }

    @State private var people: [BlockedUser] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        ProfileSheetFrame(title: "Blockierte Personen") {
            Group {
                if isLoading {
                    PageLoader()
                } else if people.isEmpty {
                    ContentUnavailableView("Niemand blockiert", systemImage: "person.crop.circle.badge.checkmark")
                } else {
                    List(people) { person in
                        HStack(spacing: 12) {
                            AvatarView(
                                url: person.avatarURL,
                                color: person.avatarColor,
                                initials: FullName.initials(first: person.firstname, last: person.lastname),
                                size: 32
                            )
                            Text(person.name)
                            Spacer()
                            Button("Entsperren") {
                                Task { await unblock(person) }
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .controlSize(.small)
                        }
                        .swipeActions {
                            Button("Entsperren", systemImage: "person.crop.circle.badge.checkmark") {
                                Task { await unblock(person) }
                            }
                            .tint(.accentColor)
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                }
            }
        }
        .task { await load() }
        .alert("Das ging nicht", isPresented: errorBinding($errorMessage)) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func load() async {
        defer { isLoading = false }
        do {
            people = try await supabase.rpc("get_my_blocked_users").execute().value
        } catch {
            errorMessage = "Die Liste konnte nicht geladen werden."
        }
    }

    private func unblock(_ person: BlockedUser) async {
        do {
            try await supabase.rpc("unblock_user", params: ["p_user_id": person.id]).execute()
            withAnimation { people.removeAll { $0.id == person.id } }
        } catch {
            errorMessage = "\(person.name) konnte nicht entsperrt werden."
        }
    }
}

// MARK: Account verwalten

struct AccountSheet: View {
    @Environment(AuthModel.self) private var auth
    @Environment(ProfileStore.self) private var profile
    @State private var askDelete = false
    @State private var askDeleteWithoutApple = false
    @State private var isBusy = false
    @State private var errorMessage: String?

    var body: some View {
        ProfileSheetFrame(title: "Account verwalten") {
            List {
                Button("Ausloggen") {
                    Task { await auth.signOut() }
                }
                .foregroundStyle(.primary)
                Button("Account Löschen", role: .destructive) {
                    askDelete = true
                }
                .foregroundStyle(Color.appDestructive)
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .disabled(isBusy)
            .overlay { if isBusy { ProgressView().controlSize(.large) } }
        }
        .alert(deleteQuestion, isPresented: $askDelete) {
            Button("Account löschen", role: .destructive) { Task { await startDelete() } }
            Button("Abbrechen", role: .cancel) {}
        }
        .alert("Trotzdem löschen?", isPresented: $askDeleteWithoutApple) {
            Button("Trotzdem löschen", role: .destructive) { Task { await finishDelete() } }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Bei Apple hat das gerade nicht geklappt. Die Anmeldung mit Apple kannst du danach selbst in den iPhone-Einstellungen unter „Mit Apple anmelden“ beenden.")
        }
        .alert("Das ging nicht", isPresented: errorBinding($errorMessage)) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    /// Dieselben Sätze wie MeAccountScreen der Web-App.
    private var deleteQuestion: String {
        let question = "Account wirklich löschen? Alle deine Partys und Antworten gehen verloren."
        guard profile.usesApple else { return question }
        return question + "\n\nDanach bestätigst du einmal mit Apple, damit areuout auch dort abgemeldet wird."
    }

    /// Apple-Konten bestätigen einmal mit Apple; der Code geht an die Edge Function
    /// revoke-apple, die die Anmeldung bei Apple beendet (App Store 5.1.1(v)).
    private func startDelete() async {
        guard profile.usesApple else { return await finishDelete() }
        isBusy = true
        do {
            let credential = try await AppleAuthorization.request(scopes: [], nonceHashed: AuthService.makeNonce().hashed)
            guard let data = credential.authorizationCode, let code = String(data: data, encoding: .utf8) else {
                throw AuthFailure("Apple hat keinen Code geschickt.")
            }
            try await supabase.functions.invoke("revoke-apple", options: FunctionInvokeOptions(body: ["code": code]))
            await finishDelete()
        } catch {
            isBusy = false
            // Apple-Fenster geschlossen: nichts löschen, nichts sagen.
            if (error as? ASAuthorizationError)?.code == .canceled { return }
            askDeleteWithoutApple = true
        }
    }

    /// Erst die Bilder, dann das Konto: danach darf niemand mehr an die Dateien
    /// (die Storage-Regeln prüfen auth.uid()), und delete_self verweigert, solange welche da sind.
    private func finishDelete() async {
        guard let userID = profile.userID?.uuidString.lowercased() else { return }
        isBusy = true
        defer { isBusy = false }
        try? await AvatarStorage.removeFolder(bucket: "avatars", prefix: userID)
        try? await AvatarStorage.removeFolder(bucket: "event-backgrounds", prefix: userID)
        do {
            try await supabase.rpc("delete_self").execute()
            await auth.signOut()
        } catch {
            errorMessage = "Dein Account konnte nicht gelöscht werden."
        }
    }
}

// MARK: Rechtliches

/// Die drei Rechtstexte in unserem Design. Die Wörter kommen von der Website
/// (app/legal/[doc]/route.ts), damit sie nie älter sind als dort.
struct LegalSheet: View {
    fileprivate struct Page: Hashable, Identifiable {
        let title: String
        let slug: String
        var id: String { slug }
    }

    private let pages = [
        Page(title: "Impressum", slug: "impressum"),
        Page(title: "Datenschutzerklärung", slug: "datenschutz"),
        Page(title: "Nutzungsbedingungen", slug: "nutzungsbedingungen"),
    ]

    var body: some View {
        ProfileSheetFrame(title: "Rechtliches") {
            List(pages) { page in
                NavigationLink(value: page) {
                    Text(page.title).foregroundStyle(Color(.label))
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .navigationDestination(for: Page.self) { page in
                LegalDocumentView(slug: page.slug, fallbackTitle: page.title)
            }
        }
    }
}

nonisolated struct LegalDocument: Decodable {
    struct Section: Decodable {
        let heading: String?
        let paragraphs: [String]
    }

    let title: String
    let updated: String
    let sections: [Section]
}

struct LegalDocumentView: View {
    let slug: String
    let fallbackTitle: String

    @State private var document: LegalDocument?
    @State private var failed = false

    var body: some View {
        Group {
            if let document {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Stand: \(document.updated)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                        ForEach(Array(document.sections.enumerated()), id: \.offset) { _, section in
                            VStack(alignment: .leading, spacing: 8) {
                                if let heading = section.heading {
                                    Text(verbatim: heading)
                                        .font(.headline)
                                }
                                ForEach(Array(section.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                                    Text(verbatim: paragraph)
                                        .font(.subheadline)
                                        .foregroundStyle(Color(.label))
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .textSelection(.enabled)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
            } else if failed {
                LoadFailedView(message: "Der Text konnte nicht geladen werden. Prüf deine Verbindung.") { await load() }
            } else {
                PageLoader()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.appBackground)
        .navigationTitle(document?.title ?? fallbackTitle)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        failed = false
        let url = AppConfig.websiteURL.appending(path: "legal/\(slug)")
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            document = try JSONDecoder().decode(LegalDocument.self, from: data)
        } catch {
            failed = true
        }
    }
}

// MARK: Bearbeiten

/// `Bearbeiten` im Profil (Arthur 2026-12-07): Bild und Name an einer Stelle.
struct EditProfileSheet: View {
    @Environment(ProfileStore.self) private var profile
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var photoItem: PhotosPickerItem?
    @State private var isUploading = false
    @State private var isBusy = false
    @State private var errorMessage: String?

    var body: some View {
        ProfileSheetFrame(title: "Profil bearbeiten", confirm: save, canConfirm: FullName.problem(in: text) == nil && !isUploading, isBusy: isBusy) {
            VStack(spacing: 24) {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    VStack(spacing: 10) {
                        AvatarView(
                            url: profile.profile?.avatarURL,
                            color: profile.profile?.avatarColor ?? "#C4C4C6",
                            initials: profile.initials,
                            size: 120
                        )
                        .overlay {
                            if isUploading { ProgressView().controlSize(.large) }
                        }
                        Text("Bild ändern").font(.subheadline.weight(.semibold))
                    }
                }
                .disabled(isUploading)
                .accessibilityLabel("Profilbild ändern")

                VStack(spacing: 8) {
                    TextField("Vor- und Nachname", text: $text)
                        .multilineTextAlignment(.center)
                        .textContentType(.name)
                        .submitLabel(.done)
                        .onSubmit(save)
                        .capsuleField()
                    if let problem = FullName.problem(in: text), !text.isEmpty {
                        Text(problem).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                }
            }
            .padding(24)
        }
        .onAppear { text = profile.fullName }
        .onChange(of: photoItem) { _, item in
            Task { await changePicture(item) }
        }
        .alert("Das ging nicht", isPresented: errorBinding($errorMessage)) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func save() {
        guard FullName.problem(in: text) == nil, !isBusy else { return }
        if text.trimmingCharacters(in: .whitespaces) == profile.fullName {
            dismiss()
            return
        }
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                try await profile.updateName(text)
                dismiss()
            } catch {
                errorMessage = "Dein Name konnte nicht gespeichert werden."
            }
        }
    }

    private func changePicture(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        defer { photoItem = nil }
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
            errorMessage = "Dieses Bild konnte nicht geladen werden. Versuch es mit einem anderen."
            return
        }
        isUploading = true
        defer { isUploading = false }
        do {
            try await profile.updatePicture(image)
        } catch {
            errorMessage = AuthService.message(for: error)
        }
    }
}

// MARK: Einstellungen

/// Der Zahnrad-Knopf im Profil (Arthur 2026-12-07): alles, was früher als Liste im Profil stand.
struct SettingsSheet: View {
    enum Page: String, Identifiable {
        case password, blocked, account, legal
        var id: String { rawValue }
    }

    @Environment(ProfileStore.self) private var profile
    @AppStorage(Appearance.storageKey) private var appearance: Appearance = .system
    @State private var page: Page?
    @State private var noticeDenied = false
    /// Neue Events öffnet das Profil selbst, damit auch die Mitteilung des Agents dorthin kommt.
    var openAdmin: () -> Void = {}

    var body: some View {
        ProfileSheetFrame(title: "Einstellungen") {
            List {
                Section {
                    if profile.hasPassword {
                        row("Passwort", icon: "key", page: .password)
                    }
                    Picker(selection: $appearance) {
                        ForEach(Appearance.allCases) { option in
                            Label(option.title, systemImage: option.icon).tag(option)
                        }
                    } label: {
                        Label("Darstellung", systemImage: "circle.lefthalf.filled").foregroundStyle(Color(.label))
                    }
                    .pickerStyle(.menu)
                    .tint(Color(.secondaryLabel))
                    row("Blockierte Personen", icon: "hand.raised", page: .blocked)
                    Toggle(isOn: Binding(
                        get: { WeekendNotice.shared.isOn },
                        set: { isOn in
                            if isOn { Task { noticeDenied = await !WeekendNotice.shared.turnOn() } } else { WeekendNotice.shared.turnOff() }
                        }
                    )) {
                        Label("Donnerstags: das Wochenende", systemImage: "bell").foregroundStyle(Color(.label))
                    }
                    .tint(Color.appPink)
                    .weekendNoticeDenied($noticeDenied)
                }
                Section {
                    row("Account verwalten", icon: "person.crop.circle", page: .account)
                    row("Rechtliches", icon: "doc.text", page: .legal)
                }
                if profile.isAdmin {
                    Section {
                        Button(action: openAdmin) {
                            rowLabel("Neue Events", icon: "sparkles")
                        }
                    }
                }
                // Ganz unten klein das Logo mit der Version (Logo-Mockup Stelle 8).
                Section {
                    VStack(spacing: 6) {
                        Image("LogoCombined")
                            .resizable()
                            .scaledToFit()
                            .frame(height: 24)
                            .foregroundStyle(Color(.tertiaryLabel))
                            .accessibilityLabel("areuout")
                        Text("Version \(Self.version) · Made in Leipzig")
                            .font(.caption)
                            .foregroundStyle(Color(.tertiaryLabel))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
                    .listRowBackground(Color.clear)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
        }
        .sheet(item: $page) { page in
            switch page {
            case .password: PasswordSheet()
            case .blocked: BlockedSheet()
            case .account: AccountSheet()
            case .legal: LegalSheet()
            }
        }
    }

    private func row(_ title: String, icon: String, page target: Page) -> some View {
        Button { page = target } label: { rowLabel(title, icon: icon) }
    }

    private static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    private func rowLabel(_ title: String, icon: String) -> some View {
        HStack {
            Label(title, systemImage: icon).foregroundStyle(Color(.label))
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color(.tertiaryLabel))
        }
    }
}
