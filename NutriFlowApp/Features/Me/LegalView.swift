import SwiftUI

/// The privacy policy or terms, set like the rest of the app.
struct LegalView: View {
    let document: LegalDocument

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(document.title)
                        .nfFont(.title)
                        .foregroundStyle(.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(document.summary)
                        .nfFont(.body)
                        .foregroundStyle(.inkMuted)
                    Text("Updated \(document.updated)")
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                }
                ForEach(document.sections, id: \.self) { section in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(section.title)
                            .nfFont(.headline)
                            .foregroundStyle(.ink)
                            .accessibilityAddTraits(.isHeader)
                        if let text = section.text {
                            Text(text)
                                .nfFont(.body)
                                .foregroundStyle(.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        ForEach(section.points, id: \.self) { point in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Circle()
                                    .fill(Color.inkMuted)
                                    .frame(width: 4, height: 4)
                                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
                                Text(point)
                                    .nfFont(.body)
                                    .foregroundStyle(.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            .screenPadding()
        }
        .background(.canvas)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("legal-\(document.id)")
    }
}

extension View {
    /// Opens the app's own privacy policy and terms when a link to them is tapped
    /// (`nutriflow-legal://privacy`), in a sheet; every other link opens as usual.
    func legalLinks() -> some View {
        modifier(LegalLinks())
    }
}

private struct LegalLinks: ViewModifier {
    @State private var shown: LegalDocument?

    func body(content: Content) -> some View {
        content
            .environment(\.openURL, OpenURLAction { url in
                guard let document = LegalDocument.from(url) else { return .systemAction }
                shown = document
                return .handled
            })
            .sheet(item: $shown) { document in
                NavigationStack {
                    LegalView(document: document)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { shown = nil }
                                    .accessibilityIdentifier("closeLegal")
                            }
                        }
                }
            }
    }
}
