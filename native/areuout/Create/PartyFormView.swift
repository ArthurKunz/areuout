import PhotosUI
import SwiftUI

/// Party erstellen und bearbeiten (Native Redesign 5.6): Bild, Name, Privat, dann
/// die Pflichtangaben und darunter alles Optionale. Jede Karte öffnet ein Sheet von unten.
struct PartyFormView: View {
    enum Mode {
        case create
        case edit(partyID: UUID)
    }

    enum Editor: String, Identifiable {
        case dateTime, location, category
        case description, dresscode, motto, maxGuests, minAge, polls, website, organizer
        case tickets, prices, genres, floors, schedule, whatsApp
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
    /// Die weiteren Bilder beim Öffnen; entfernte löscht PartySaver nach dem Sichern.
    /// Als State: `draft` ist eine Klasse, ein neues init sähe schon die Änderungen.
    @State private var previousMore: [String]
    /// Das Titelbild beim Öffnen.
    @State private var previousPicture: String?

    init(mode: Mode, draft: PartyDraft = PartyDraft(), onSaved: @escaping (UUID) -> Void) {
        self.mode = mode
        self.onSaved = onSaved
        _draft = State(initialValue: draft)
        _previousMore = State(initialValue: draft.morePictures.compactMap(\.url))
        _previousPicture = State(initialValue: draft.currentPictureURL)
    }

    private var isEdit: Bool {
        if case .edit = mode { return true }
        return false
    }

    private struct PictureChoice: Equatable {
        let own: ObjectIdentifier?
        let url: String?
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
                    groupTitle("Pflichtangaben")
                    VStack(alignment: .leading, spacing: 8) {
                        sectionLabel("Titelbild *")
                        coverCard
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        sectionLabel("Wann und wo")
                        requiredCard
                    }
                    groupTitle("Optional")
                    optionalSections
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
        // Neu bei jeder Wahl; die vorige wird dabei abgebrochen.
        .task(id: PictureChoice(own: draft.picture.map(ObjectIdentifier.init), url: draft.currentPictureURL)) {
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
                guard let item, let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data),
                      item == photoItem else { return }
                draft.picture = image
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
                .foregroundStyle(draft.isComplete ? Color.white : Color(.label).opacity(0.4))
            }
            .glassEffect(draft.isComplete ? .regular.tint(Color.appPink).interactive() : .regular, in: Circle())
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
                    if text.count > draft.titleLimit { text = String(text.prefix(draft.titleLimit)) }
                    if text != value { draft.title = text }
                }
            // Von öffentlich auf privat: der Name kann zu lang sein, das muss man sehen.
            if draft.title.count > draft.titleLimit, let problem = draft.titleProblem {
                Text(problem).font(.footnote).foregroundStyle(Color.appDestructive)
            }
            // Partys von areuout sind immer öffentlich.
            if !draft.isListed { PrivacyBar(isPrivate: $draft.isPrivate) }
            Text(draft.isPrivate
                 ? "Nur wer den Link hat oder angenommen wird, sieht die Adresse."
                 : "Jeder in Leipzig kann die Party finden und zusagen.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    /// Trennt Pflicht und Optional auf einen Blick.
    private func groupTitle(_ text: String) -> some View {
        Text(text)
            .font(.title2.weight(.bold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            .padding(.top, 10)
            .padding(.bottom, -8)
            .accessibilityAddTraits(.isHeader)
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

    // MARK: Titelbild

    /// Beim Bearbeiten steht das bisherige eigene Bild vorn, damit man zu ihm zurückkann.
    private var coverChoices: [String] {
        guard let previousPicture, !PartyDraft.presetPictures.contains(previousPicture) else { return PartyDraft.presetPictures }
        return [previousPicture] + PartyDraft.presetPictures
    }

    /// Eigenes Bild oder eine der Vorlagen: ein Tipp genügt.
    private var coverCard: some View {
        GlassCard(padding: 0) {
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        coverTile(isSelected: draft.picture != nil) {
                            if let picture = draft.picture {
                                Image(uiImage: picture).resizable().scaledToFill()
                            } else {
                                Color(.label).opacity(0.1).overlay {
                                    Image(systemName: "photo.badge.plus")
                                        .font(.system(size: 22, weight: .semibold))
                                        .foregroundStyle(Color(.label).opacity(0.6))
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Eigenes Bild wählen")
                    ForEach(coverChoices, id: \.self) { choice in
                        let isSelected = draft.picture == nil && draft.currentPictureURL == choice
                        Button {
                            photoItem = nil
                            draft.picture = nil
                            draft.currentPictureURL = choice
                        } label: {
                            coverTile(isSelected: isSelected) {
                                RemoteImage(url: Self.pictureURL(choice), size: .thumb) { $0.resizable().scaledToFill() } placeholder: { Color.appPlaceholder }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(PartyDraft.presetPictures.firstIndex(of: choice).map { "Vorlage \($0 + 1)" } ?? "Bisheriges Bild")
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .padding(.vertical, 16)
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .sensoryFeedback(.selection, trigger: draft.currentPictureURL)
    }

    private func coverTile(isSelected: Bool, @ViewBuilder content: () -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Color.clear
            .frame(width: 84, height: 84)
            .overlay { content() }
            .clipShape(shape)
            .overlay { if isSelected { shape.strokeBorder(Color.appPink, lineWidth: 3) } }
            .contentShape(shape)
    }

    // MARK: Optional

    @ViewBuilder
    private var optionalSections: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("Über die Party")
            aboutCard
        }
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("Weitere Bilder (max. \(PartyDraft.Limits.morePictures))")
            MorePicturesCard(draft: draft)
        }
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("Gäste")
            guestsCard
        }
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("Eintritt")
            entryCard
        }
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("Weitere Angaben")
            detailsCard
        }
    }

    // MARK: Karten

    private var requiredCard: some View {
        GlassCard(padding: 0) {
            FormRow(icon: "calendar", title: "Datum und Uhrzeit", value: dateText, placeholder: "Wann geht es los?", isRequired: true) { editor = .dateTime }
                .zoomSource(Editor.dateTime, in: zoom, cornerRadius: 26)
            FormDivider()
            FormRow(icon: "mappin.and.ellipse", title: "Location", value: draft.location?.label, placeholder: "Wo wird gefeiert?", isRequired: true) { editor = .location }
                .zoomSource(Editor.location, in: zoom, cornerRadius: 26)
            FormDivider()
            FormRow(icon: "tag", title: "Kategorie",
                    value: PartyFormat.category(draft.category, other: draft.categoryOther),
                    placeholder: "Was für eine Party?", isRequired: true) { editor = .category }
                .zoomSource(Editor.category, in: zoom, cornerRadius: 26)
        }
    }

    // Alle Zusatzfelder gibt es bei privaten und öffentlichen Partys (Arthur 2026-12-18).
    // Sortiert nach Kategorien, oben das, was fast jede Party braucht, unten das Spezielle.
    // Leer mit ＋, gefüllt mit Wert und × zum Entfernen.

    private typealias Row = (icon: String, title: String, value: String?, editor: Editor, clear: () -> Void)

    private static func joined(_ list: [String]) -> String? { list.isEmpty ? nil : list.joined(separator: ", ") }

    /// Worum es geht: Beschreibung, Motto, Dresscode, Musik, Ablauf.
    private var aboutCard: some View {
        rowsCard([
            ("text.alignleft", "Beschreibung", draft.description, .description, { draft.description = nil }),
            ("lightbulb", "Motto", draft.motto, .motto, { draft.motto = nil }),
            ("tshirt", "Dresscode", draft.dresscode, .dresscode, { draft.dresscode = nil }),
            ("music.note", "Musik", Self.joined(draft.genres), .genres, { draft.genres = [] }),
            ("clock", "Ablauf", Self.joined(draft.schedule.map { "\($0.time) \($0.title)" }), .schedule, { draft.schedule = [] }),
        ])
    }

    /// Wer kommt und wie man sich abstimmt.
    private var guestsCard: some View {
        let polls = draft.cleanedPolls
        return rowsCard([
            ("person.2", "Max. Teilnehmer", draft.maxGuests.map { "\($0) Plätze" }, .maxGuests, { draft.maxGuests = nil }),
            ("person.text.rectangle", "Mindestalter", draft.minAge.map(PartyFormat.minAge), .minAge, { draft.minAge = nil }),
            ("chart.bar", "Umfragen", polls.isEmpty ? nil : polls.map(\.question).joined(separator: " · "), .polls, { draft.polls = [] }),
            ("phone.bubble", "WhatsApp-Gruppe", draft.whatsAppURL, .whatsApp, {
                draft.whatsAppURL = nil
                draft.whatsAppKnown = true
            }),
        ])
    }

    /// Was es kostet und wo es Tickets gibt.
    private var entryCard: some View {
        rowsCard([
            ("eurosign", "Eintritt", draft.pricesText, .prices, {
                draft.priceEarly = nil
                draft.price = nil
                draft.priceDoor = nil
                draft.priceNote = nil
            }),
            ("ticket", "Ticket-Link", draft.ticketURL, .tickets, { draft.ticketURL = nil }),
        ])
    }

    /// Eher für größere Partys und Veranstaltungen.
    private var detailsCard: some View {
        rowsCard([
            ("square.stack.3d.up", "Floors", Self.joined(draft.floors), .floors, { draft.floors = [] }),
            ("building.2", "Veranstalter", draft.organizer, .organizer, { draft.organizer = nil }),
            ("globe", "Website", draft.websiteTitle ?? draft.websiteURL, .website, {
                draft.websiteURL = nil
                draft.websiteTitle = nil
            }),
        ])
    }

    private func rowsCard(_ rows: [Row]) -> some View {
        GlassCard(padding: 0) {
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
        case .website: WebsiteSheet(draft: draft)
        case .tickets: TicketLinkSheet(draft: draft)
        case .prices: PricesSheet(draft: draft)
        case .genres: TextListSheet(title: "Musik", placeholder: "z. B. Techno", values: draft.genres) { draft.genres = $0 }
        case .floors: TextListSheet(title: "Floors", placeholder: "z. B. Keller", values: draft.floors) { draft.floors = $0 }
        case .schedule: ScheduleSheet(draft: draft)
        case .whatsApp: WhatsAppSheet(draft: draft)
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
                    try await PartySaver.update(draft, partyID: partyID, userID: userID, previousPicture: previousPicture, previousMore: previousMore)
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
    /// Pflichtfeld: Stern hinter dem Titel (Arthur 2026-12-18).
    var isRequired = false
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
                        Text(isRequired ? "\(title) *" : title)
                            .accessibilityLabel(isRequired ? "\(title), Pflichtfeld" : title)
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
                .foregroundStyle(isOn ? Color.white : Color(.label))
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(isOn ? Color.appPink : Color.clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
