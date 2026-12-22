import SwiftUI

@main
struct TuneDeckApp: App {
    @StateObject private var app = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .environmentObject(app.store)
                .environmentObject(app.bluetooth)
                .preferredColorScheme(.dark)
        }
    }
}
