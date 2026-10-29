import SwiftUI

/// Corner radii from DESIGN.md: 6 on controls, 10 on panels.
/// The spacing every screen uses, so pages feel the same and never crowd as they grow.
enum Space {
    /// From the screen's edges.
    static let page: CGFloat = 20
    /// Between the sections of a screen.
    static let section: CGFloat = 24
    /// Between things inside a section or a form.
    static let group: CGFloat = 16
    /// Below the last section, so it scrolls clear of the floating tab bar.
    static let end: CGFloat = 48
}

extension View {
    /// The edges every scrolling screen has: the sides, a little air at the top, room at the end.
    func screenPadding() -> some View {
        padding(.horizontal, Space.page)
            .padding(.top, 8)
            .padding(.bottom, Space.end)
    }
}

enum Radius {
    static let control: CGFloat = 6
    static let panel: CGFloat = 10
}

/// The one primary action on a screen: ink fill (black in light mode, near-white in dark).
struct InkButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.nfHeadline)
            .foregroundStyle(.onInk)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(.ink, in: .rect(cornerRadius: Radius.control))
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
            .font(.nfHeadline)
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
    /// A panel: surface fill, 1px border, no shadow.
    func panel(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.surface, in: .rect(cornerRadius: Radius.panel))
            .overlay(RoundedRectangle(cornerRadius: Radius.panel).strokeBorder(.border))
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
                .font(.nfLabel)
                .foregroundStyle(.ink)
            field
                .font(.nfBody)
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
                    .font(.nfCaption)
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
            .font(.nfLabel)
            .foregroundStyle(.danger)
            .panel(padding: 12)
            .transition(.nfArrive)
    }
}

extension View {
    /// Animates an error note in and out, with a warning tap when one arrives.
    func errorFeedback(_ message: String?) -> some View {
        self
            .animation(.nfBase, value: message)
            .sensoryFeedback(.error, trigger: message) { _, new in new != nil }
    }
}

extension Text {
    /// A field's example value, shown as plain text (a string literal with an email address
    /// would otherwise be styled as a link).
    static func placeholder(_ example: String) -> Text {
        Text(verbatim: example).foregroundStyle(.inkMuted)
    }
}
