import SwiftUI

/// Motion from DESIGN.md: one ease-out curve on a short timing scale (the website's tokens),
/// plus a spring for things you touch. Motion shows data arriving or changing, never decoration.
extension Animation {
    static let nfFast = timingCurve(0.22, 1, 0.36, 1, duration: 0.15)
    static let nfBase = timingCurve(0.22, 1, 0.36, 1, duration: 0.25)
    /// Numbers counting up and bars filling.
    static let nfFill = timingCurve(0.22, 1, 0.36, 1, duration: 0.6)
    /// Presses and selections.
    static let nfPress = spring(response: 0.3, dampingFraction: 0.7)
    /// Rows opening and closing: a soft spring with no bounce, so the page settles instead of jumping.
    static let nfExpand = spring(response: 0.38, dampingFraction: 0.9)
}

extension AnyTransition {
    /// Content arriving: a short fade with a 6pt rise, as on the website (`SwapIn`).
    static let nfArrive = AnyTransition.asymmetric(
        insertion: .opacity.combined(with: .offset(y: 6)),
        removal: .opacity
    )
}

/// A number that counts up to its value when it appears, and rolls when it changes.
/// VoiceOver and Reduce Motion get the final value straight away.
struct CountingNumber: View {
    let value: Int
    var font: NFFont = .figure

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Int?

    var body: some View {
        Text(shown ?? 0, format: .number)
            .nfFont(font)
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(shown ?? 0)))
            .accessibilityLabel(Text(value, format: .number))
            .onAppear { show(value) }
            .onChange(of: value) { show(value) }
    }

    private func show(_ value: Int) {
        if reduceMotion {
            shown = value
        } else {
            withAnimation(.nfFill) { shown = value }
        }
    }
}

/// A bar that fills from zero to `fraction` when it appears.
struct FillBar: View {
    let fraction: Double
    let color: Color
    var track: Color = .clear
    var height: CGFloat = 8

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.0

    var body: some View {
        Capsule()
            .fill(track)
            .overlay(alignment: .leading) {
                // Sized, not scaled, so the rounded ends keep their shape while it fills.
                GeometryReader { proxy in
                    Capsule()
                        .fill(color)
                        .frame(width: proxy.size.width * shown)
                }
            }
            .frame(height: height)
            .accessibilityHidden(true)
            .onAppear { fill(fraction) }
            .onChange(of: fraction) { fill(fraction) }
    }

    private func fill(_ fraction: Double) {
        let target = min(max(fraction, 0), 1)
        if reduceMotion {
            shown = target
        } else {
            withAnimation(.nfFill) { shown = target }
        }
    }
}
