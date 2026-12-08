import SwiftUI

/// A bottle that fills a cup at a time: tap it to add one. The water rises with a spring.
struct WaterBottle: View {
    let cups: Int
    let goal: Int
    var height: CGFloat = 96
    let onAdd: () -> Void
    var onRemove: (() -> Void)?

    private var fraction: Double { goal > 0 ? min(Double(cups) / Double(goal), 1) : 0 }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Button(action: onAdd) {
                ZStack(alignment: .bottom) {
                    BottleShape().fill(Flow.recover.subtle)
                    GeometryReader { proxy in
                        Rectangle()
                            .fill(LinearGradient(colors: [Flow.recover.solid.opacity(0.7), Flow.recover.solid],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(height: proxy.size.height * 0.86 * fraction)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                    .mask(BottleShape())
                    BottleShape().stroke(Flow.recover.solid.opacity(0.35), lineWidth: 1.5)
                    // Tick marks, a cup each, up the side.
                    VStack(spacing: 0) {
                        ForEach(0..<max(goal - 1, 0), id: \.self) { _ in
                            Spacer(minLength: 0)
                            Capsule().fill(Color.white.opacity(0.5)).frame(width: 6, height: 1.5)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(height: height * 0.86)
                    .offset(x: -height * 0.13)
                }
                .frame(width: height * 0.5, height: height)
                .animation(.nfFill, value: cups)
                .contentShape(.rect)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Water")
            .accessibilityValue("\(cups) of \(goal) cups")
            .accessibilityHint("Adds a cup. Swipe up or down to change it.")
            // VoiceOver's swipe up and down add and remove a cup.
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: onAdd()
                case .decrement: onRemove?()
                @unknown default: break
                }
            }
            .accessibilityIdentifier("waterBottle")
            .haptic(.selection, trigger: cups)

            VStack(alignment: .leading, spacing: 4) {
                Text("\(cups) of \(goal) cups")
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                    .contentTransition(.numericText(value: Double(cups)))
                Text(cups >= goal ? "Goal reached" : "Tap the bottle for a cup")
                    .nfFont(.caption)
                    .foregroundStyle(cups >= goal ? Flow.recover.text : .inkMuted)
                if let onRemove, cups > 0 {
                    Button("Remove one", action: onRemove)
                        .nfFont(.caption)
                        .foregroundStyle(.ink)
                        .underline()
                        .frame(minHeight: 32)
                        .accessibilityIdentifier("waterRemove")
                }
            }
            .animation(.nfBase, value: cups)
        }
    }
}

/// A plain water bottle: a cap, a neck, rounded shoulders and a body.
nonisolated struct BottleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let neckWidth = w * 0.42, neckHeight = h * 0.12
        let shoulder = h * 0.1
        var path = Path()
        let neckLeft = rect.midX - neckWidth / 2, neckRight = rect.midX + neckWidth / 2
        path.move(to: CGPoint(x: neckLeft, y: rect.minY + 2))
        path.addLine(to: CGPoint(x: neckRight, y: rect.minY + 2))
        path.addLine(to: CGPoint(x: neckRight, y: rect.minY + neckHeight))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + neckHeight + shoulder),
                          control: CGPoint(x: rect.maxX, y: rect.minY + neckHeight))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - w * 0.18))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - w * 0.18, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.18, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - w * 0.18), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + neckHeight + shoulder))
        path.addQuadCurve(to: CGPoint(x: neckLeft, y: rect.minY + neckHeight), control: CGPoint(x: rect.minX, y: rect.minY + neckHeight))
        path.closeSubpath()
        return path
    }
}
