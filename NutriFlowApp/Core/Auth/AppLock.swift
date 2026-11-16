import LocalAuthentication
import Observation
import SwiftUI

/// The optional Face ID (or Touch ID, or passcode) lock: with it on, NutriFlow covers itself
/// whenever it leaves the screen and opens again only for the phone's owner.
@Observable
final class AppLock {
    static let enabledKey = "appLock.enabled"

    private(set) var isLocked: Bool
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // A cold launch with the lock on starts locked.
        isLocked = defaults.bool(forKey: Self.enabledKey)
    }

    var isEnabled: Bool { defaults.bool(forKey: Self.enabledKey) }

    /// "Face ID", "Touch ID" or "Passcode", for labels.
    static var methodName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "Passcode"
        }
    }

    /// Whether the phone has a passcode at all; without one there is nothing to lock with.
    static var isAvailable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    func lockIfEnabled() {
        if isEnabled { isLocked = true }
    }

    /// Asks for Face ID, falling back to the passcode. True when it opened.
    @discardableResult
    func unlock() async -> Bool {
        guard isLocked else { return true }
        let opened = await Self.confirmOwner(reason: "Unlock NutriFlow")
        if opened { isLocked = false }
        return opened
    }

    /// Turning the lock on asks first, so it can't be switched on by someone who can't open it.
    func setEnabled(_ on: Bool) async -> Bool {
        if on, !(await Self.confirmOwner(reason: "Lock NutriFlow with \(Self.methodName)")) { return false }
        defaults.set(on, forKey: Self.enabledKey)
        if !on { isLocked = false }
        return true
    }

    private static func confirmOwner(reason: String) async -> Bool {
        (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }
}

/// What shows while NutriFlow is locked, or off screen with the lock on: the mark and one button.
struct LockScreen: View {
    let lock: AppLock

    var body: some View {
        VStack(spacing: Space.section) {
            Spacer()
            Image(systemName: "lock.fill")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(.ink)
            Text("NutriFlow is locked")
                .nfFont(.title)
                .foregroundStyle(.ink)
            Spacer()
            Button("Unlock with \(AppLock.methodName)") { Task { await lock.unlock() } }
                .buttonStyle(InkButtonStyle())
                .accessibilityIdentifier("unlock")
        }
        .screenPadding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.canvas)
    }
}
