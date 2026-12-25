import SwiftUI

@main
struct TeleprompterApp: App {
    @StateObject private var store = AppStore()

    init() {
        UserDefaults.registerDefaults()
    }

    var body: some Scene {
        WindowGroup {
            PrompterView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
    }
}
