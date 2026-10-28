import SwiftUI

@main
struct NutriFlow: App {
    @State private var store: SessionStore
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system.rawValue

    init() {
        Font.registerNutriFlowFonts()
        #if DEBUG
        if CommandLine.arguments.contains("-resetSession") {
            SessionStore.clearSavedState()
        }
        #endif
        _store = State(initialValue: SessionStore())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .preferredColorScheme(Appearance(rawValue: appearance)?.colorScheme)
        }
    }
}
