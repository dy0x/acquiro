import SettingsKit
import SwiftUI

/// The one message every settings screen shows when a preference could not be saved. It
/// clears when a later save succeeds.
struct PreferencesSaveNotice: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let failure = model.preferences.saveFailure {
            Section {
                Label(failure.message, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
