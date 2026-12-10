import SwiftUI

/// The exercise library: search by name, or narrow to a muscle group.
struct ExerciseList: View {
    let library: ExerciseLibrary?

    @State private var query = ""
    @State private var group: String?

    private var matches: [LibraryExercise] {
        let words = query.lowercased().split(separator: " ")
        return (library?.exercises ?? []).filter { exercise in
            (group == nil || exercise.muscleGroup == group)
                && words.allSatisfy { word in
                    [exercise.name, exercise.muscleGroup, exercise.equipment].contains { $0.lowercased().contains(word) }
                }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.inkMuted)
                TextField("Search exercises", text: $query, prompt: .placeholder("Search exercises"))
                    .nfFont(.body)
                    .autocorrectionDisabled()
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(.surface, in: .rect(cornerRadius: Radius.control))
            .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(.border))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip("All", isSelected: group == nil) { group = nil }
                    ForEach(library?.filters.muscleGroups ?? [], id: \.self) { name in
                        chip(name, isSelected: group == name) { group = group == name ? nil : name }
                    }
                }
            }
            .scrollClipDisabled()
            .haptic(.selection, trigger: group)

            if matches.isEmpty {
                Text(library == nil ? "Loading exercises." : "No exercises match.")
                    .nfFont(.body)
                    .foregroundStyle(.inkMuted)
                    .padding(.vertical, 8)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(matches.enumerated()), id: \.element.id) { index, exercise in
                        if index > 0 { Divider().overlay(Color.border) }
                        NavigationLink(value: exercise) {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(exercise.name)
                                        .nfFont(.headline)
                                        .foregroundStyle(.ink)
                                    Text("\(exercise.muscleGroup), \(exercise.equipment.lowercased()), \(exercise.difficulty.lowercased())")
                                        .nfFont(.caption)
                                        .foregroundStyle(.inkMuted)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.inkMuted)
                            }
                            .padding(.vertical, 10)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .panel()
            }
        }
        .animation(.nfBase, value: group)
    }

    private func chip(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .nfFont(.label)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .accentFill(.capsule, isOn: isSelected)
            .overlay(Capsule().strokeBorder(isSelected ? Color.clear : Color.border))
            .buttonStyle(PressableStyle())
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// One exercise: what it trains, how to do it well, and a video.
struct ExerciseDetailView: View {
    let exercise: LibraryExercise

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(exercise.name)
                        .nfFont(.title)
                        .foregroundStyle(.ink)
                    Text("\(exercise.muscleGroup), \(exercise.equipment.lowercased()), \(exercise.difficulty.lowercased())")
                        .nfFont(.label)
                        .foregroundStyle(Flow.train.text)
                    Text(exercise.summary)
                        .nfFont(.body)
                        .foregroundStyle(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("What it trains")
                        .nfFont(.headline)
                        .foregroundStyle(.ink)
                    MuscleMap(primary: exercise.primary, secondary: exercise.secondary, height: 190)
                        .padding(.vertical, 4)
                    MuscleChips(title: "Main", muscles: exercise.primary, emphasis: true)
                    if !exercise.secondary.isEmpty {
                        MuscleChips(title: "Helping", muscles: exercise.secondary, emphasis: false)
                    }
                }
                .panel()

                VStack(alignment: .leading, spacing: 10) {
                    Text("How to do it")
                        .nfFont(.headline)
                        .foregroundStyle(.ink)
                    ExerciseFigure(exercise: exercise)
                        .padding(.vertical, 4)
                        .accessibilityIdentifier("exerciseFigure")
                    ForEach(Array(exercise.cues.enumerated()), id: \.offset) { index, cue in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(index + 1)")
                                .nfFont(.number(20, relativeTo: .headline))
                                .foregroundStyle(Flow.train.text)
                            Text(cue)
                                .nfFont(.body)
                                .foregroundStyle(.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .panel()

                if let link = exercise.videoUrl.flatMap(URL.init(string:)) {
                    Link(destination: link) {
                        Label("Watch a demo", systemImage: "play.rectangle")
                    }
                    .buttonStyle(OutlineButtonStyle())
                }
            }
            .screenPadding()
        }
        .themedBackground()
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct MuscleChips: View {
    let title: String
    let muscles: [String]
    let emphasis: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .nfFont(.caption)
                .foregroundStyle(.inkMuted)
            FlowLayout(spacing: 6) {
                ForEach(muscles, id: \.self) { muscle in
                    Text(Self.name(of: muscle))
                        .nfFont(.label)
                        .foregroundStyle(emphasis ? Color.onInk : Flow.train.text)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(emphasis ? Flow.train.solid : Flow.train.subtle, in: .capsule)
                }
            }
        }
    }

    /// "upperBack" reads as "Upper back".
    static func name(of muscle: String) -> String {
        let spaced = muscle.replacing(/([a-z])([A-Z])/) { "\($0.output.1) \($0.output.2.lowercased())" }
        return spaced.prefix(1).uppercased() + spaced.dropFirst()
    }
}
