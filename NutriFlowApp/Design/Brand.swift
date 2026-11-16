import SwiftUI

/// The three flows. Color in NutriFlow only ever means one of these.
enum Flow {
    case fuel, train, recover

    var name: String {
        switch self {
        case .fuel: "Fuel"
        case .train: "Train"
        case .recover: "Recover"
        }
    }

    /// Its symbol, as on the tab bar where it has one.
    var icon: String {
        switch self {
        case .fuel: "fork.knife"
        case .train: "dumbbell.fill"
        case .recover: "moon.zzz.fill"
        }
    }

    /// Data marks: bars, rings, map cells.
    var solid: Color {
        switch self {
        case .fuel: .fuel
        case .train: .train
        case .recover: .recover
        }
    }

    /// Text-safe variant for labels and numbers.
    var text: Color {
        switch self {
        case .fuel: .fuelText
        case .train: .trainText
        case .recover: .recoverText
        }
    }

    /// Quiet fill for tiles and selected states.
    var subtle: Color {
        switch self {
        case .fuel: .fuelSubtle
        case .train: .trainSubtle
        case .recover: .recoverSubtle
        }
    }
}

/// The logo mark: three bars, one per flow (the website's favicon).
struct LogoMark: View {
    var size: CGFloat = 28

    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.06) {
            bar(.fuel, width: 1)
            bar(.train, width: 0.7)
            bar(.recover, width: 0.85)
        }
        .frame(width: size, height: size, alignment: .leading)
        .accessibilityHidden(true)
    }

    private func bar(_ flow: Flow, width: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: size * 0.07)
            .fill(flow.solid)
            .frame(width: size * width, height: size * 0.25)
    }
}

/// The wordmark: the logo mark next to "NutriFlow".
struct Wordmark: View {
    var body: some View {
        HStack(spacing: 10) {
            LogoMark()
            Text("NutriFlow")
                .nfFont(.title)
                .foregroundStyle(.ink)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
