import SwiftUI

extension View {
    /// Fades and rises into place on appearing, a beat after the views ordered before it. With
    /// Reduce Motion it's simply there.
    func arrive(_ order: Int) -> some View {
        modifier(Arrive(order: order))
    }
}

private struct Arrive: ViewModifier {
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 14)
            .onAppear {
                guard !shown else { return }
                withAnimation(.nfBase.delay(Double(order) * 0.07)) { shown = true }
            }
    }
}
