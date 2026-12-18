import SwiftUI

/// Die gemeinsamen Bausteine der Sheets aus den Mockups: weißes Kapselfeld, dunkler
/// `Weiter`-Knopf. Alles System-Komponenten, nur in Farbe und Form gesetzt.
extension View {
    func capsuleField() -> some View {
        padding(.horizontal, 20)
            .frame(minHeight: 50)
            .background(Color.appSurface, in: Capsule())
    }

    /// Eine Zeile in `FieldGroup`.
    func groupRow() -> some View {
        padding(.horizontal, 20).frame(minHeight: 50)
    }
}

/// Zusammengehörige Eingaben in einem Block mit Trennlinien, wie Apple sie in Kontakte und
/// Einstellungen stapelt (HIG Text fields: mehrere Felder untereinander). Einzelne Angaben
/// stehen weiter für sich in `capsuleField` (Arthur 2026-12-18).
struct FieldGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    row.groupRow()
                    if row.id != rows.last?.id { Divider().padding(.leading, 20) }
                }
            }
        }
        .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}

struct PrimaryButton: View {
    let title: String
    var isLoading = false
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            // Der Kreisel liegt über dem Text statt daneben: so bleibt der Knopf beim Laden
            // genau so groß wie vorher (Arthur, 2026-11-22).
            Text(title)
                .foregroundStyle(Color.appOnPrimaryButton)
                .opacity(isLoading ? 0 : 1)
                .frame(maxWidth: .infinity)
                .overlay {
                    if isLoading { ProgressView().controlSize(.regular).tint(Color.appOnPrimaryButton) }
                }
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.extraLarge)
        .tint(Color.appPrimaryButton)
        .disabled(!isEnabled || isLoading)
    }
}

/// Die E-Mail des Kontos, nur zum Lesen, über einem Passwortfeld. Stehen Benutzername und
/// Passwort nicht auf demselben Bildschirm, füllt die Passwörter-App nichts aus und speichert
/// neue Passwörter ohne Benutzernamen (Apple: Password AutoFill, Arthur 2026-12-05).
struct UsernameField: View {
    let email: String

    var body: some View {
        // Unsichtbar (Arthur 2026-12-10: E-Mail und Passwort auf getrennten Seiten), aber im
        // Bildschirm vorhanden, damit AutoFill weiß, zu welchem Konto das Passwort gehört.
        // Nicht .hidden und nicht .disabled: beides übergeht AutoFill.
        TextField("Email", text: .constant(email))
            .textContentType(.username)
            .keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .allowsHitTesting(false)
            .frame(width: 1, height: 1)
            // Ohne clipped ragt der Text über den 1-pt-Rahmen hinaus und ist schwach sichtbar.
            .clipped()
            .opacity(0.01)
            .accessibilityHidden(true)
    }
}

/// Passwortfeld mit Auge rechts: zeigt das Passwort an oder versteckt es wieder.
/// Der Fokus bleibt beim Umschalten im Feld.
struct PasswordField<Focus: Hashable>: View {
    let placeholder: String
    @Binding var text: String
    var contentType: UITextContentType = .password
    let focus: FocusState<Focus?>.Binding
    let focusValue: Focus
    var onSubmit: () -> Void = {}

    @State private var isVisible = false

    var body: some View {
        HStack(spacing: 12) {
            // Gleich breit wie das Auge rechts, damit der Text genau in der Mitte steht.
            Color.clear.frame(width: 28, height: 28)
            Group {
                if isVisible {
                    TextField(placeholder, text: $text)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } else {
                    SecureField(placeholder, text: $text)
                }
            }
            .multilineTextAlignment(.center)
            .textContentType(contentType)
            .submitLabel(.go)
            .onSubmit(onSubmit)
            .focused(focus, equals: focusValue)

            Button {
                isVisible.toggle()
                focus.wrappedValue = focusValue
            } label: {
                Image(systemName: isVisible ? "eye.slash" : "eye")
                    .font(.system(size: 17))
                    .foregroundStyle(Color(.secondaryLabel))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isVisible ? "Passwort verstecken" : "Passwort anzeigen")
        }
        .capsuleField()
    }
}

extension View {
    /// Setzt den Fokus kurz nach dem Erscheinen. Direkt in `onAppear` greift er in Sheets oft
    /// nicht, weil das Sheet noch hereinfährt.
    func focusSoon(_ action: @escaping () -> Void) -> some View {
        task {
            try? await Task.sleep(for: .milliseconds(350))
            action()
        }
    }
}

/// Großer Titel in der Mitte eines Sheets, wie `Log in oder sign up`.
/// Kopf eines Login- oder Onboarding-Schritts (Mockup A, 2026-12-09): große Überschrift,
/// darunter ein Satz Erklärung, beides zentriert.
struct SheetTitle: View {
    let text: String
    var subtitle: String?

    var body: some View {
        VStack(spacing: 10) {
            Text(text)
                .font(.system(size: 32, weight: .heavy))
                .tracking(-0.6)
            if let subtitle {
                Text(subtitle)
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Sechs einzelne Kästchen für den Code aus der Mail. Darunter liegt ein unsichtbares
/// Textfeld, damit Einfügen und der Code-Vorschlag der Tastatur weiter gehen.
struct CodeBoxes<Focus: Hashable>: View {
    @Binding var code: String
    let length: Int
    var focus: FocusState<Focus?>.Binding
    let focusValue: Focus

    var body: some View {
        let digits = Array(code)
        let isFocused = focus.wrappedValue == focusValue
        ZStack {
            TextField("", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused(focus, equals: focusValue)
                .foregroundStyle(.clear)
                .tint(.clear)
                .accessibilityLabel("Code")
            HStack(spacing: 8) {
                ForEach(0..<length, id: \.self) { index in
                    let isCurrent = isFocused && index == min(digits.count, length - 1)
                    Text(index < digits.count ? String(digits[index]) : "")
                        .font(.system(size: 28, weight: .heavy))
                        .monospacedDigit()
                        .frame(maxWidth: .infinity)
                        .frame(height: 64)
                        .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(Color(.label), lineWidth: isCurrent ? 2 : 0)
                        }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .onTapGesture { focus.wrappedValue = focusValue }
        .animation(.snappy(duration: 0.15), value: code)
    }
}
