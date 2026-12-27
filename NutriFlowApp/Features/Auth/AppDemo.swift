import SwiftUI

/// The welcome's demo: the app doing its three jobs, one after another. A sentence is typed and
/// turns into logged food with the day's calories filling; a set line turns into an exercise
/// with what changed since last time; a tap on how you feel turns into today's session. The
/// labels under it show where it is, and a tap jumps there. With Reduce Motion each scene
/// appears whole.
struct AppDemo: View {
    enum Scene: Int, CaseIterable, Identifiable {
        case eat, train, recover
        var id: Int { rawValue }

        var label: String {
            switch self {
            case .eat: "Eat"
            case .train: "Train"
            case .recover: "Recover"
            }
        }

        var flow: Flow {
            switch self {
            case .eat: .fuel
            case .train: .train
            case .recover: .recover
            }
        }

        var caption: String {
            switch self {
            case .eat: "Say what you ate."
            case .train: "Write sets like a notebook."
            case .recover: "Tap how you feel. Today’s session follows."
            }
        }
    }

    static let sceneLength: Duration = .seconds(5)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scene = Scene.eat
    /// Bumped on a tap, so the cycle starts again from the scene picked.
    @State private var restart = 0
    @State private var progress = 0.0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(scene.caption)
                .nfFont(.headline)
                .foregroundStyle(.ink)
                .contentTransition(.opacity)
                .animation(.nfBase, value: scene)
                .accessibilityIdentifier("demoCaption")
            ZStack(alignment: .topLeading) {
                // Every scene finished and unseen, so the card is always as tall as the tallest
                // and the labels under it never move from under a finger.
                ForEach(Scene.allCases) { view(for: $0, animated: false) }
                    .hidden()
                view(for: scene, animated: !reduceMotion)
                    .id(scene)
                    .transition(sceneTransition)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(20)
            .background(.themeSurface, in: .rect(cornerRadius: Radius.panel, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).strokeBorder(.border))
            .clipped()

            HStack(spacing: 10) {
                ForEach(Scene.allCases) { item in
                    Button {
                        withAnimation(.nfBase) { scene = item }
                        restart += 1
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            GeometryReader { proxy in
                                Capsule().fill(Color.border)
                                    .overlay(alignment: .leading) {
                                        Capsule().fill(item.flow.solid)
                                            .frame(width: proxy.size.width * fill(for: item))
                                    }
                            }
                            .frame(height: 3)
                            Text(item.label)
                                .nfFont(.label)
                                .foregroundStyle(item == scene ? .ink : .inkMuted)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(item == scene ? .isSelected : [])
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("What NutriFlow does: \(scene.caption)")
        .task(id: restart) { await cycle() }
    }

    @ViewBuilder private func view(for scene: Scene, animated: Bool) -> some View {
        switch scene {
        case .eat: EatScene(animated: animated)
        case .train: TrainScene(animated: animated)
        case .recover: RecoverScene(animated: animated)
        }
    }

    private var sceneTransition: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                              removal: .move(edge: .leading).combined(with: .opacity))
    }

    /// How far a label's bar is filled: done, filling, or not yet.
    private func fill(for item: Scene) -> Double {
        item.rawValue < scene.rawValue ? 1 : item == scene ? progress : 0
    }

    /// Each scene for its length, its bar filling, then on to the next, round and round.
    private func cycle() async {
        while !Task.isCancelled {
            progress = 0
            withAnimation(.linear(duration: 5)) { progress = 1 }
            try? await Task.sleep(for: Self.sceneLength)
            guard !Task.isCancelled else { return }
            withAnimation(.nfExpand) {
                scene = Scene(rawValue: scene.rawValue + 1) ?? .eat
            }
        }
    }
}

// MARK: - Scenes

/// A line typed a letter at a time, with a caret while it types.
private struct Typed: View {
    let text: String
    let animated: Bool
    var onDone: () -> Void = {}

    @State private var count = 0

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "mic.fill")
                .font(.footnote)
                .foregroundStyle(.inkMuted)
            Text(String(text.prefix(count)) + (count < text.count ? "|" : ""))
                .nfFont(.body)
                .foregroundStyle(.ink)
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.surfaceMuted, in: .capsule)
        .task {
            guard animated else { count = text.count; onDone(); return }
            try? await Task.sleep(for: .milliseconds(250))
            for next in 1...text.count {
                guard !Task.isCancelled else { return }
                count = next
                try? await Task.sleep(for: .milliseconds(38))
            }
            onDone()
        }
    }
}

private struct EatScene: View {
    let animated: Bool
    @State private var shown = 0

    private let foods = [("Eggs, 2 large", 143), ("Sourdough toast", 160), ("Flat white", 120)]
    private let before = 840
    private let goal = 2_400

    var body: some View {
        let added = foods.prefix(shown).reduce(0) { $0 + $1.1 }
        VStack(alignment: .leading, spacing: 14) {
            Typed(text: "two eggs, toast and a flat white", animated: animated) { reveal() }
            VStack(spacing: 0) {
                ForEach(Array(foods.enumerated()), id: \.offset) { index, food in
                    if index > 0 { RowDivider() }
                    HStack {
                        Text(food.0).nfFont(.body).foregroundStyle(.ink)
                        Spacer()
                        Text("\(food.1) kcal").nfFont(.label).foregroundStyle(Flow.fuel.text)
                    }
                    .padding(.vertical, 8)
                    .opacity(index < shown ? 1 : 0)
                    .offset(y: index < shown ? 0 : 8)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\((before + added).formatted())")
                        .nfFont(.title)
                        .foregroundStyle(.ink)
                        .contentTransition(.numericText(value: Double(before + added)))
                    Text("of \(goal.formatted()) kcal today")
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                }
                FillBar(fraction: Double(before + added) / Double(goal), color: Flow.fuel.solid,
                        track: Color.ink.opacity(0.06), height: 6)
            }
        }
    }

    private func reveal() {
        Task {
            for count in 1...foods.count {
                if animated { try? await Task.sleep(for: .milliseconds(280)) }
                withAnimation(.nfBase) { shown = count }
            }
        }
    }
}

private struct TrainScene: View {
    let animated: Bool
    @State private var kept = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Typed(text: "bench 135 x 8, 8, 6", animated: animated) {
                withAnimation(.nfExpand.delay(animated ? 0.2 : 0)) { kept = true }
            }
            if kept {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Bench Press").nfFont(.headline).foregroundStyle(.ink)
                        Spacer()
                        Text("135 lb × 8, 8, 6").nfFont(.label).foregroundStyle(.inkMuted)
                    }
                    HStack(spacing: 6) {
                        ForEach(["8", "8", "6"], id: \.self) { reps in
                            Text(reps)
                                .nfFont(.label)
                                .foregroundStyle(Flow.train.text)
                                .frame(width: 36, height: 30)
                                .background(Flow.train.subtle, in: .rect(cornerRadius: 8, style: .continuous))
                        }
                        Spacer()
                    }
                    Label("5 lb more than last time", systemImage: "arrow.up.right")
                        .nfFont(.caption)
                        .foregroundStyle(Flow.train.text)
                }
                .padding(14)
                .background(.surfaceMuted, in: .rect(cornerRadius: Radius.control, style: .continuous))
                .transition(.nfArrive)
            }
        }
    }
}

private struct RecoverScene: View {
    let animated: Bool
    @State private var picked = false
    @State private var planned = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How do you feel?")
                .nfFont(.headline)
                .foregroundStyle(.ink)
            HStack(spacing: 8) {
                ForEach(["Tired", "Fine", "Great"], id: \.self) { feeling in
                    let on = picked && feeling == "Fine"
                    Text(feeling)
                        .nfFont(.label)
                        .foregroundStyle(on ? Flow.recover.text : .ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(on ? AnyShapeStyle(Flow.recover.subtle) : AnyShapeStyle(.surfaceMuted),
                                    in: .rect(cornerRadius: Radius.control, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .strokeBorder(on ? Flow.recover.solid.opacity(0.5) : .clear))
                        .scaleEffect(on && animated ? 0.97 : 1)
                }
            }
            if planned {
                HStack(spacing: 12) {
                    FlowIcon(flow: .train)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Pull, 45 min").nfFont(.headline).foregroundStyle(.ink)
                        Text("Moderate. Legs rest.").nfFont(.caption).foregroundStyle(.inkMuted)
                    }
                    Spacer()
                }
                .padding(14)
                .background(.surfaceMuted, in: .rect(cornerRadius: Radius.control, style: .continuous))
                .transition(.nfArrive)
            }
        }
        .task {
            guard animated else { picked = true; planned = true; return }
            try? await Task.sleep(for: .milliseconds(900))
            withAnimation(.nfFast) { picked = true }
            try? await Task.sleep(for: .milliseconds(600))
            withAnimation(.nfExpand) { planned = true }
        }
    }
}
