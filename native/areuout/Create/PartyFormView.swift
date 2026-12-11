import PhotosUI
import SwiftUI

/// Party erstellen und bearbeiten (Native Redesign 5.6): Bild, Name, Privat, Pflichtkarten,
/// dann die optionalen Module. Jede Karte öffnet ein Sheet von unten.
struct PartyFormView: View {
    enum Mode {
        case create
        case edit(partyID: UUID)
    }

    enum Editor: String, Identifiable {
        case dateTime, location, category
        case description, dresscode, motto, maxGuests, minAge, polls, price, website, organizer
        var id: String { rawValue }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(ProfileStore.self) private var profile

    let mode: Mode
    /// Nach dem Speichern, mit der Party-ID.
    let onSaved: (UUID) -> Void

    @State private var draft: PartyDraft
    @State private var editor: Editor?
    @Namespace private var zoom
    @State private var photoItem: PhotosPickerItem?
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(mode: Mode, draft: PartyDraft = PartyDraft(), onSaved: @escaping (UUID) -> Void) {
        self.mode = mode
        self.onSaved = onSaved
        _draft = State(initialValue: draft)
    }

    private var isEdit: Bool {
        if case .edit = mode { return true }
        return false
    }

    @State private var hero = PartyHero()
    @Environment(\.colorScheme) private var colorScheme
    private static let heroHeight: CGFloat = 420
    private var pageColor: Color { hero.color ?? Color.appBackground }

    // Aufbau wie die Detailseite (Design Language, 2026-12-08): Bild mit Blur in seine Farbe,
    // Name groß und mittig, dann Karten mit Zeilen.
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                PartyHeroImage(image: hero.image, background: pageColor, height: Self.heroHeight)
                    .overlay {
                        // Variante A (Arthur 2026-12-09): ohne Bild ist die ganze leere Fläche der
                        // Knopf, mit einem großen blassen Symbol; der Knopf oben ist immer da.
                        if !draft.hasPicture { emptyPictureArea }
                    }
                    .visualEffect { content, proxy in
                        let pull = max(0, proxy.frame(in: .scrollView).minY)
                        return content.scaleEffect(1 + pull / Self.heroHeight, anchor: .bottom)
                    }
                VStack(spacing: 22) {
                    header
                    VStack(alignment: .leading, spacing: 8) {
                        sectionLabel("Wann und wo")
                        requiredCard
                        if !draft.isComplete {
                            Text("Datum, Location und Kategorie brauchst du, um die Party zu erstellen.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        sectionLabel("Mehr zur Party")
                        optionalCard
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, hero.image == nil ? -110 : -150)
                .padding(.bottom, 32)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .ignoresSafeArea(edges: .top)
        .background(pageColor)
        .environment(\.detailCardFill, hero.color == nil ? Color.appSurface : Color.white.opacity(0.1))
        .environment(\.colorScheme, hero.color == nil ? colorScheme : .dark)
        .overlay(alignment: .top) { topBar.dynamicTypeSize(...DynamicTypeSize.xxLarge) }
        .disabled(isSaving)
        .task {
            if let picture = draft.picture {
                await hero.use(picture)
            } else if let url = draft.currentPictureURL.flatMap({ Self.pictureURL($0) }) {
                await hero.load(url)
            }
        }
        // Jedes Feld öffnet seinen Editor aus seiner Zeile heraus.
        .sheet(item: $editor) { editor in
            editorSheet(editor).zoomDestination(editor, in: zoom)
        }
        .onChange(of: photoItem) { _, item in
            Task {
                guard let item, let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return }
                draft.picture = image
                await hero.use(image)
            }
        }
        .alert("Das ging nicht", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: Leiste oben

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .glassEffect(.regular.interactive(), in: Circle())
            .accessibilityLabel("Schließen")

            Spacer()

            PhotosPicker(selection: $photoItem, matching: .images) {
                Image(systemName: "photo")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .glassEffect(.regular.interactive(), in: Circle())
            .accessibilityLabel(draft.hasPicture ? "Bild ändern" : "Bild hinzufügen")
            .padding(.trailing, 4)

            // Fertig wie bei Apple: Häkchen, kräftig erst wenn alles Nötige da ist.
            Button(action: save) {
                Group {
                    if isSaving {
                        ProgressView()
                    } else {
                        Image(systemName: "checkmark")
                            .font(.system(size: 17, weight: .bold))
                    }
                }
                .frame(width: 44, height: 44)
                .foregroundStyle(draft.isComplete ? Color.black : Color(.label).opacity(0.4))
            }
            .glassEffect(draft.isComplete ? .regular.tint(.white).interactive() : .regular, in: Circle())
            .disabled(!draft.isComplete)
            .accessibilityLabel(isEdit ? "Sichern" : "Party erstellen")
        }
        .foregroundStyle(Color(.label))
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    // MARK: Bild und Kopf

    private var emptyPictureArea: some View {
        PhotosPicker(selection: $photoItem, matching: .images) {
            Image(systemName: "photo.badge.plus")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(Color(.label).opacity(0.35))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 60)
                .padding(.bottom, 110)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Bild hinzufügen")
    }

    private var header: some View {
        VStack(spacing: 14) {
            TextField("Party-Name", text: $draft.title, axis: .vertical)
                .font(.system(size: 38, weight: .heavy))
                .tracking(-0.8)
                .multilineTextAlignment(.center)
                .lineLimit(1...3)
                .submitLabel(.done)
                .onChange(of: draft.title) { _, value in
                    var text = value.replacingOccurrences(of: "\n", with: "")
                    if text.count > PartyDraft.Limits.title { text = String(text.prefix(PartyDraft.Limits.title)) }
                    if text != value { draft.title = text }
                }
            PrivacyBar(isPrivate: $draft.isPrivate)
            Text(draft.isPrivate
                 ? "Nur wer den Link hat oder angenommen wird, sieht die Adresse."
                 : "Jeder in Leipzig kann die Party finden und zusagen.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
    }

    static func pictureURL(_ value: String) -> URL? {
        value.hasPrefix("/") ? AppConfig.websiteURL.appending(path: String(value.dropFirst())) : URL(string: value)
    }

    // MARK: Karten

    private var requiredCard: some View {
        GlassCard(padding: 0) {
            FormRow(icon: "calendar", title: "Datum und Uhrzeit", value: dateText, placeholder: "Wann geht es los?") { editor = .dateTime }
                .zoomSource(Editor.dateTime, in: zoom, cornerRadius: 26)
            FormDivider()
            FormRow(icon: "mappin.and.ellipse", title: "Location", value: draft.location?.label, placeholder: "Wo wird gefeiert?") { editor = .location }
                .zoomSource(Editor.location, in: zoom, cornerRadius: 26)
            FormDivider()
            FormRow(icon: "tag", title: "Kategorie",
                    value: PartyFormat.category(draft.category, other: draft.categoryOther),
                    placeholder: "Was für eine Party?") { editor = .category }
                .zoomSource(Editor.category, in: zoom, cornerRadius: 26)
        }
    }

    /// Optionale Module als Liste: leer mit ＋, gefüllt mit Wert und × zum Entfernen.
    private var optionalCard: some View {
        let polls = draft.cleanedPolls
        let rows: [(icon: String, title: String, value: String?, editor: Editor, clear: () -> Void)] = [
            ("text.alignleft", "Beschreibung", draft.description, .description, { draft.description = nil }),
            ("lightbulb", "Motto", draft.motto, .motto, { draft.motto = nil }),
            ("tshirt", "Dresscode", draft.dresscode, .dresscode, { draft.dresscode = nil }),
            ("person.2", "Max. Teilnehmer", draft.maxGuests.map { "\($0) Plätze" }, .maxGuests, { draft.maxGuests = nil }),
            ("person.text.rectangle", "Mindestalter", draft.minAge.map(PartyFormat.minAge), .minAge, { draft.minAge = nil }),
            ("chart.bar", "Umfragen", polls.isEmpty ? nil : polls.map(\.question).joined(separator: " · "), .polls, { draft.polls = [] }),
            ("ticket", "Eintritt", draft.price.map { PartyFormat.price($0) }, .price, { draft.price = nil }),
            ("globe", "Website", draft.websiteTitle ?? draft.websiteURL, .website, {
                draft.websiteURL = nil
                draft.websiteTitle = nil
            }),
            ("building.2", "Veranstalter", draft.organizer, .organizer, { draft.organizer = nil }),
        ]
        return GlassCard(padding: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.title) { index, row in
                FormRow(icon: row.icon, title: row.title, value: row.value, clear: row.value == nil ? nil : row.clear) {
                    editor = row.editor
                }
                .zoomSource(row.editor, in: zoom, cornerRadius: 26)
                if index < rows.count - 1 { FormDivider() }
            }
        }
    }

    private var dateText: String? {
        guard let start = draft.start else { return nil }
        let times = PartySaver.times(for: draft)
        var text = PartyFormat.cardDate(times.start, allDay: draft.isAllDay)
        if !draft.isAllDay, let end = draft.end {
            text += " bis \(end.formatted(.dateTime.hour().minute().locale(Locale(identifier: "de_DE")))) Uhr"
        }
        _ = start
        return text
    }

    // MARK: Sheets

    @ViewBuilder
    private func editorSheet(_ editor: Editor) -> some View {
        switch editor {
        case .dateTime: DateTimeSheet(draft: draft)
        case .location: LocationSheet(draft: draft)
        case .category: CategorySheet(draft: draft)
        case .description:
            TextModuleSheet(title: "Beschreibung", placeholder: "Beschreibung", limit: PartyDraft.Limits.description, multiline: true,
                            value: draft.description) { draft.description = $0 }
        case .dresscode:
            TextModuleSheet(title: "Dresscode", placeholder: "Dresscode", limit: PartyDraft.Limits.dresscode,
                            value: draft.dresscode) { draft.dresscode = $0 }
        case .motto:
            TextModuleSheet(title: "Motto", placeholder: "Motto", limit: PartyDraft.Limits.motto,
                            value: draft.motto) { draft.motto = $0 }
        case .organizer:
            TextModuleSheet(title: "Veranstalter", placeholder: "Veranstalter", limit: PartyDraft.Limits.organizer,
                            value: draft.organizer) { draft.organizer = $0 }
        case .maxGuests: MaxGuestsSheet(draft: draft)
        case .minAge: MinAgeSheet(draft: draft)
        case .price: PriceSheet(draft: draft)
        case .website: WebsiteSheet(draft: draft)
        case .polls: PollsSheet(draft: draft)
        }
    }

    // MARK: Speichern

    private func save() {
        guard draft.isComplete, let userID = profile.userID, !isSaving else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                switch mode {
                case .create:
                    let id = try await PartySaver.create(draft, userID: userID)
                    PushManager.shared.ask()
                    dismiss()
                    onSaved(id)
                case .edit(let partyID):
                    try await PartySaver.update(draft, partyID: partyID, userID: userID)
                    dismiss()
                    onSaved(partyID)
                }
            } catch {
                errorMessage = isEdit ? "Deine Änderungen konnten nicht gespeichert werden." : "Deine Party konnte nicht erstellt werden."
            }
        }
    }
}

/// Eine Karte im Formular: Icon, Wert (falls gesetzt) und der graue Knopf, optional ×.
struct ModuleCard: View {
    let icon: String
    let color: Color
    let name: String
    let value: String?
    let open: () -> Void
    var clear: (() -> Void)?
    /// Statt des Werts eine eigene Vorschau, etwa die Umfragen mit ihren Optionen.
    var preview: AnyView?

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(color, in: Circle())
            if let preview {
                preview
            } else if let value {
                Text(value)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color(.label))
            }
            Button(action: open) {
                Text(value == nil ? name : "\(name) bearbeiten")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(.label))
                    .padding(.horizontal, 16)
                    .frame(height: 34)
                    .background(Color.appBackground, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if let clear {
                Button(action: clear) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Color.appPlaceholder)
                }
                .buttonStyle(.plain)
                .padding(10)
                .accessibilityLabel("\(name) entfernen")
            }
        }
    }
}

/// Vorschau der Umfragen auf der Karte, wie im Mockup `bearbeiten`: Frage, darunter jede
/// Option als graue Zeile mit einem leeren Kreis.
struct PollsPreview: View {
    let polls: [PartyDraft.Poll]

    var body: some View {
        VStack(spacing: 14) {
            ForEach(polls) { poll in
                VStack(spacing: 6) {
                    Text(poll.question)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                    ForEach(Array(poll.options.enumerated()), id: \.offset) { _, option in
                        HStack {
                            Text(option).font(.subheadline)
                            Spacer()
                            Image(systemName: "circle").foregroundStyle(Color(.secondaryLabel))
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(Color.appBackground, in: Capsule())
                    }
                }
            }
        }
        .foregroundStyle(Color(.label))
    }
}

extension View {
    /// Das Erstellen-Sheet, aus der getippten Quelle gezoomt. Die neue Party meldet es erst,
    /// wenn das Sheet ganz zu ist: erst dann darf die Tab-Leiste die Party zeigen.
    func createPartySheet(isPresented: Binding<Bool>, from source: ZoomSource, in namespace: Namespace.ID, onCreated: @escaping (UUID) -> Void) -> some View {
        modifier(CreatePartySheet(isPresented: isPresented, source: source, namespace: namespace, onCreated: onCreated))
    }
}

private struct CreatePartySheet: ViewModifier {
    @Binding var isPresented: Bool
    let source: ZoomSource
    let namespace: Namespace.ID
    let onCreated: (UUID) -> Void
    @State private var created: UUID?

    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: $isPresented, onDismiss: {
            if let created {
                self.created = nil
                onCreated(created)
            }
        }) {
            PartyFormView(mode: .create) { id in created = id }
                .withoutTabBarClearance()
                .zoomDestination(source, in: namespace)
        }
    }
}

/// Zeile im Formular nach dem Muster der Chat-Zeile: Symbol im Kreis, Titel, Wert darunter.
/// Leer: grauer Hinweis und ＋. Gefüllt: Wert und × zum Entfernen (optional) oder ›.
struct FormRow: View {
    let icon: String
    let title: String
    let value: String?
    var placeholder: String?
    var clear: (() -> Void)?
    let open: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Button(action: open) {
                HStack(spacing: 14) {
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color(.label))
                        .frame(width: 38, height: 38)
                        .background(Color(.label).opacity(0.14), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(value == nil ? .body : .subheadline.weight(.semibold))
                            .foregroundStyle(value == nil ? Color(.label) : .secondary)
                        if let value {
                            Text(value)
                                .font(.body)
                                .foregroundStyle(Color(.label))
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        } else if let placeholder {
                            Text(placeholder).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 8)
                    if value == nil {
                        Image(systemName: placeholder == nil ? "plus" : "chevron.right")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.tertiary)
                    } else if clear == nil {
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let clear {
                Button {
                    withAnimation(.snappy) { clear() }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Color(.label).opacity(0.5))
                        .frame(width: 32, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(title) entfernen")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 64)
    }
}

struct FormDivider: View {
    var body: some View { Divider().padding(.leading, 68) }
}

/// Privat oder Öffentlich als Glas-Leiste wie die Zusage im Detail.
struct PrivacyBar: View {
    @Binding var isPrivate: Bool

    var body: some View {
        HStack(spacing: 4) {
            segment(title: "Privat", icon: "lock.fill", isOn: isPrivate) { isPrivate = true }
            segment(title: "Öffentlich", icon: "globe", isOn: !isPrivate) { isPrivate = false }
        }
        .padding(4)
        .background { Capsule().fill(.clear).glassEffect(.regular, in: Capsule()) }
        .sensoryFeedback(.selection, trigger: isPrivate)
        .frame(maxWidth: 300)
    }

    private func segment(title: String, icon: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { action() } } label: {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isOn ? Color.black : Color(.label))
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(isOn ? Color.white : Color.clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
