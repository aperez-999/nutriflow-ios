import SwiftUI

/// The morning check-in in one tap: how you feel. Everything else is optional, behind a link.
struct QuickCheckIn: View {
    let onPick: (EnergyChoice) async -> Void
    let onMore: () -> Void

    @State private var saving: EnergyChoice?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How do you feel?")
                .nfFont(.headline)
                .foregroundStyle(.ink)
            HStack(spacing: 10) {
                ForEach(EnergyChoice.allCases) { choice in
                    Button {
                        Task {
                            saving = choice
                            await onPick(choice)
                            saving = nil
                        }
                    } label: {
                        ZStack {
                            Text(label(choice)).opacity(saving == choice ? 0 : 1)
                            if saving == choice { ProgressView() }
                        }
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Flow.recover.subtle, in: .rect(cornerRadius: Radius.control, style: .continuous))
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(saving != nil)
                    .accessibilityIdentifier("quickCheckIn-\(choice.rawValue)")
                }
            }
            Button("Add sleep, soreness or time", action: onMore)
                .nfFont(.caption)
                .foregroundStyle(.inkMuted)
                .underline()
                .frame(minHeight: 32)
                .accessibilityIdentifier("fullCheckIn")
        }
        .panel()
    }

    private func label(_ choice: EnergyChoice) -> String {
        switch choice {
        case .low: "Tired"
        case .ok: "Fine"
        case .high: "Great"
        }
    }
}
