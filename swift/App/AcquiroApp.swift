import SwiftUI

@main
struct AcquiroApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            AppShell()
                .environment(model)
                .task { await model.loadIfNeeded() }
                .task { await model.liveActivity.follow(model.listen) }
                .onOpenURL { model.open($0) }
        }
    }
}
