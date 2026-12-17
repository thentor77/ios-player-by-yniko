import SwiftUI

@main
struct DeezerAmoledApp: App {
    @StateObject private var player = PlayerStore()
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(player).preferredColorScheme(.dark).tint(.orange)
        }
    }
}
