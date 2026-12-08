import SwiftUI

/// The spacing every screen uses, so pages feel the same and never crowd as they grow. The
/// app is roomier than the website: a phone shows one thing at a time, so sections get air.
enum Space {
    /// From the screen's edges.
    static let page: CGFloat = 24
    /// Between the sections of a screen.
    static let section: CGFloat = 40
    /// Between things inside a section or a form.
    static let group: CGFloat = 20
    /// Inside a panel, from its edges.
    static let inset: CGFloat = 20
    /// Below the last section, so it scrolls clear of the floating tab bar.
    static let end: CGFloat = 56
}

extension View {
    /// The edges every scrolling screen has: the sides, a little air at the top, room at the end.
    func screenPadding() -> some View {
        padding(.horizontal, Space.page)
            .padding(.top, 12)
            .padding(.bottom, Space.end)
    }
}

/// Corner radii: softer than the website's 6 and 10, which read as boxy at phone size.
enum Radius {
    static let control: CGFloat = 12
    static let panel: CGFloat = 18
}

/// The one primary action on a screen: ink fill (black in light mode, near-white in dark).
struct InkButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .nfFont(.headline)
            .frame(maxWidth: .infinity, minHeight: 50)
            .accentFill(.rect(cornerRadius: Radius.control))
            .opacity(isEnabled ? 1 : 0.35)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.nfPress, value: configuration.isPressed)
            .animation(.nfBase, value: isEnabled)
    }
}

/// Secondary actions: ink text on the surface with a 1px border.
struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .nfFont(.headline)
            .foregroundStyle(.ink)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(configuration.isPressed ? Color.surfaceMuted : Color.surface, in: .rect(cornerRadius: Radius.control))
            .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(.border))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.nfPress, value: configuration.isPressed)
    }
}

/// For tappable tiles and custom buttons: gives a little under the finger, like the primary buttons.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.nfPress, value: configuration.isPressed)
    }
}

extension View {
    /// A panel: surface fill on the canvas, no shadow, and an outline only if Settings asks
    /// for one, so a screen reads as a few calm shapes rather than a stack of boxes.
    func panel(padding: CGFloat = Space.inset) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(Card())
    }

    /// Rows in a panel, as in Settings: the rows keep their own height, separated by `RowDivider`.
    func rowGroup() -> some View {
        padding(.horizontal, Space.inset)
            .modifier(Card())
    }
}

/// The surface behind a panel or a group of rows, in the card style chosen in Settings.
struct Card: ViewModifier {
    @AppStorage(CardStyle.storageKey) private var style = CardStyle.soft
    @AppStorage(AppTheme.storageKey) private var theme = AppTheme.plain.rawValue
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
        content
            .background {
                shape.fill(.surface)
                    // A theme tints its cards faintly, so they belong to it.
                    .overlay {
                        if let tint = AppTheme.current(theme).cardTint {
                            shape.fill(tint.opacity(colorScheme == .dark ? 0.1 : 0.05))
                        }
                    }
            }
            .overlay {
                if style == .outlined {
                    RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).strokeBorder(.border)
                }
            }
    }
}

/// A labeled text field with an optional hint or error underneath.
struct FormField<Field: View>: View {
    let label: String
    var hint: String?
    var error: String?
    var isFocused = false
    @ViewBuilder let field: Field

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .nfFont(.label)
                .foregroundStyle(.ink)
            field
                .nfFont(.body)
                .foregroundStyle(.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 48)
                .background(.surface, in: .rect(cornerRadius: Radius.control))
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.control)
                        .strokeBorder(error != nil ? Color.danger : isFocused ? Color.borderStrong : Color.border)
                )
            if let message = error ?? hint {
                Text(message)
                    .nfFont(.caption)
                    .foregroundStyle(error != nil ? Color.danger : Color.inkMuted)
                    .transition(.nfArrive)
            }
        }
        .animation(.nfFast, value: isFocused)
        .animation(.nfBase, value: error)
    }
}

/// A password input with a show/hide toggle.
struct PasswordInput: View {
    let placeholder: String
    @Binding var text: String
    var contentType: UITextContentType = .password
    @State private var isVisible = false

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if isVisible {
                    TextField(placeholder, text: $text, prompt: .placeholder(placeholder))
                } else {
                    SecureField(placeholder, text: $text, prompt: .placeholder(placeholder))
                }
            }
            .textContentType(contentType)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()

            Button(isVisible ? "Hide password" : "Show password", systemImage: isVisible ? "eye.slash" : "eye") {
                isVisible.toggle()
            }
            .labelStyle(.iconOnly)
            .foregroundStyle(.inkMuted)
            .contentTransition(.symbolEffect(.replace))
            .accessibilityIdentifier("passwordVisibility")
        }
    }
}

/// A message about something that went wrong, in place of a toast.
struct ErrorNote: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.circle")
            .nfFont(.label)
            .foregroundStyle(.danger)
            .panel(padding: 16)
            .transition(.nfArrive)
    }
}

extension View {
    /// Animates an error note in and out, with a warning tap when one arrives.
    func errorFeedback(_ message: String?) -> some View {
        self
            .animation(.nfBase, value: message)
            .haptic(.error, trigger: message) { _, new in new != nil }
    }
}

extension Text {
    /// A field's example value, shown as plain text (a string literal with an email address
    /// would otherwise be styled as a link).
    static func placeholder(_ example: String) -> Text {
        Text(verbatim: example).foregroundStyle(.inkMuted)
    }
}
