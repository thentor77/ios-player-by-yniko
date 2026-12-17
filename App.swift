import SwiftUI

@main
struct DeezerAmoledApp: App {
    @StateObject private var store = PlayerStore()

    var body: some Scene {
        WindowGroup {
            PlayerRootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
    }
}
