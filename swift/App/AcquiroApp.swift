import SwiftUI

@main
struct AcquiroApp: App {
    var body: some Scene {
        WindowGroup {
            FoundationPlaceholderView()
        }
    }
}

/// Shown until the reader slices land. Proves signing, install and the shared package link.
struct FoundationPlaceholderView: View {
    var body: some View {
        ContentUnavailableView(
            "Acquiro Swift",
            systemImage: "book.closed",
            description: Text("Foundation build. The reader arrives in the next slices.")
        )
    }
}
