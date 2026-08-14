import SwiftUI

@main
struct LetItPlayApp: App {
    @State private var session = AppSession()
    @State private var player = Player()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .environment(player)
                .tint(.pink)
                .task { await session.restore() }
        }
    }
}
