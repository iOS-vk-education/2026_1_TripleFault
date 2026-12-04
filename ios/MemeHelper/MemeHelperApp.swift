import MemeFeatures
import SwiftUI

@main
struct MemeHelperApp: App {
    @State private var root = CompositionRoot()

    var body: some Scene {
        WindowGroup {
            RootView(analyze: root.analyze, history: root.history)
        }
    }
}
