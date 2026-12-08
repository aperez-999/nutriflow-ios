import SwiftUI

/// Short confirmations at the top of the screen ("Food logged", "Workout updated"), which fade
/// after a moment. Saving closes its sheet, so the toast shows on the screen underneath.
@MainActor @Observable
final class Toaster {
    static let shared = Toaster()

    struct Toast: Identifiable, Equatable {
        let id = UUID()
        let message: String
        let systemImage: String
    }

    private(set) var current: Toast?
    private var hiding: Task<Void, Never>?
    /// When something was just kept on the phone to send later; the confirmation that follows
    /// says so instead of "logged".
    private var queuedAt: Date?

    /// Called by the offline outbox; the next `show` within a moment says it will send later.
    func noteQueued() { queuedAt = .now }

    func show(_ message: String, systemImage: String = "checkmark.circle.fill") {
        var message = message, systemImage = systemImage
        if let queuedAt, Date.now.timeIntervalSince(queuedAt) < 3 {
            message = "Saved. It'll send when you're online"
            systemImage = "icloud.slash"
        }
        queuedAt = nil
        let toast = Toast(message: message, systemImage: systemImage)
        current = toast
        AccessibilityNotification.Announcement(message).post()
        hiding?.cancel()
        hiding = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled, self?.current == toast else { return }
            self?.current = nil
        }
    }
}

/// The current toast, if any, under the top safe area. It never takes a touch.
private struct ToastOverlay: View {
    @State private var toaster = Toaster.shared

    var body: some View {
        VStack {
            if let toast = toaster.current {
                ToastView(toast: toast)
                    .id(toast.id)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
        .animation(.nfExpand, value: toaster.current)
        .haptic(.success, trigger: toaster.current?.id) { _, new in new != nil }
        .allowsHitTesting(false)
    }
}

private struct ToastView: View {
    let toast: Toaster.Toast
    @Environment(\.themeAccent) private var accent

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: toast.systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(accent ?? Flow.recover.solid)
            Text(toast.message)
                .nfFont(.label)
                .foregroundStyle(.ink)
                .lineLimit(2)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.surface, in: .capsule)
        .overlay(Capsule().strokeBorder((accent ?? Color.border).opacity(accent == nil ? 1 : 0.35)))
        .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
        .padding(.horizontal, Space.page)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("toast")
    }
}

extension View {
    /// Shows toasts over this view (once, at the app's root).
    func toastHost() -> some View {
        overlay(alignment: .top) { ToastOverlay() }
    }
}
