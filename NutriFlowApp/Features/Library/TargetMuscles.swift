import SwiftUI

/// "Target muscles": the body map, then the most-worked muscles as small cards
/// ("Glutes · 4 exercises"). For a plan, or for the week's training.
struct TargetMusclesPanel: View {
    let title: String
    var detail: String?
    let levels: [String: Double]
    /// Exercises working each muscle as a main one.
    let counts: [String: Int]
    var countNoun = "exercise"

    private var top: [String] {
        levels.filter { $0.value > 0 }.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(4).map(\.key)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.group) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.nfHeadline)
                    .foregroundStyle(.ink)
                if let detail {
                    Text(detail)
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                }
            }
            MuscleMap(levels: levels, height: 190)
            if !top.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(top, id: \.self) { muscle in
                        HStack(spacing: 10) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Flow.train.solid.opacity(0.3 + 0.7 * (levels[muscle] ?? 0)))
                                .frame(width: 6, height: 32)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(Anatomy.name(muscle))
                                    .font(.nfLabel)
                                    .foregroundStyle(.ink)
                                let count = counts[muscle] ?? 0
                                Text(count == 0 ? "Helping" : "\(count) \(countNoun)\(count == 1 ? "" : "s")")
                                    .font(.nfCaption)
                                    .foregroundStyle(.inkMuted)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .background(Flow.train.subtle, in: .rect(cornerRadius: Radius.control))
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .panel()
    }
}
