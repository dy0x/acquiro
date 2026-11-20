import MigrationKit
import SettingsKit
import SwiftUI

/// "Data from the old app": what the import from the Flutter app brought across, what it
/// kept for later and what needs the owner. Pushed from the reader settings sheet and from
/// More, and themed like either. The words come from `MigrationStatusSummary`.
struct MigrationStatusView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors
    @State private var confirming: MigrationStep?
    @State private var showsAdvanced = false

    var body: some View {
        let summary = model.migration
        let grouped = GroupedColors(theme: model.settings.theme)
        Form {
            Section {
                Label {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(summary.headline).font(.headline)
                        Text(summary.detail).font(.subheadline).foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: summary.tone.symbol).foregroundStyle(tint(summary.tone))
                }
                .padding(.vertical, 4)
                if let lastRun = summary.lastRun {
                    LabeledContent("Last checked") {
                        Text(lastRun.formatted(date: .abbreviated, time: .shortened))
                    }
                }
            }
            .listRowBackground(grouped?.row)

            if !summary.stores.isEmpty {
                Section("What was imported") {
                    ForEach(summary.stores) { StoreRow(store: $0, tint: tint($0.tone)) }
                }
                .listRowBackground(grouped?.row)
            }

            if !summary.keptForLater.isEmpty {
                Section {
                    ForEach(summary.keptForLater) { LabeledContent($0.title, value: $0.value) }
                } header: {
                    Text("Kept for later")
                } footer: {
                    Text("References not in this app's Chinese Bible, and settings it cannot use yet. They are still kept.")
                }
                .listRowBackground(grouped?.row)
            }

            if !summary.credentials.isEmpty {
                Section {
                    ForEach(summary.credentials) { LabeledContent($0.title, value: $0.value) }
                } header: {
                    Text("API keys")
                } footer: {
                    Text(["Keys stay in the old app's Keychain entry. This screen never shows them.",
                          summary.credentialNote].compactMap(\.self).joined(separator: " "))
                }
                .listRowBackground(grouped?.row)
            }

            if !summary.transcripts.isEmpty {
                Section {
                    ForEach(summary.transcripts) { LabeledContent($0.title, value: $0.value) }
                } header: {
                    Text("Transcripts")
                } footer: {
                    Text("Listen arrives in a later version. Until then the files stay where the old app saved them.")
                }
                .listRowBackground(grouped?.row)
            }

            if summary.canRetry || !summary.resolvable.isEmpty {
                Section {
                    if summary.canRetry {
                        Button("Try Again") { model.retryMigration() }
                    }
                    ForEach(summary.resolvable, id: \.self) { step in
                        Button("Mark “\(MigrationStatusSummary.title(of: step))” as Resolved") { confirming = step }
                    }
                } footer: {
                    Text("Nothing from the old app is ever deleted.")
                }
                .listRowBackground(grouped?.row)
            }

            // REHEARSAL ONLY: remove this section, `AppModel.checkRehearsalKeys` and
            // MigrationKit's RehearsalKeyCheck once the Dev migration rehearsal has passed.
            Section {
                DisclosureGroup("Advanced", isExpanded: $showsAdvanced) {
                    Button("Check rehearsal keys (fake test keys only)") { model.checkRehearsalKeys() }
                    ForEach(model.rehearsalChecks ?? [], id: \.accountTitle) { check in
                        LabeledContent(check.accountTitle) {
                            Text(verbatim: "\(check.resultText), OSStatus \(check.status.map(String.init) ?? "none")")
                        }
                    }
                }
            } footer: {
                if showsAdvanced {
                    Text("For the migration rehearsal. Compares the old app's keys with the two fake test strings and shows only whether they match.")
                }
            }
            .listRowBackground(grouped?.row)
        }
        // As in the settings sheet: rows keep their first background unless the Form is rebuilt.
        .id(model.settings.theme)
        .scrollContentBackground(grouped == nil ? .automatic : .hidden)
        .background { grouped?.background.ignoresSafeArea() }
        .navigationTitle("Data from the old app")
        .onAppear { model.migrationStatusOpened() }
        .toolbarTitleDisplayMode(.inline)
        .alert(confirmTitle, isPresented: Binding { confirming != nil } set: { if !$0 { confirming = nil } }, presenting: confirming) { step in
            Button("Mark as Resolved") { model.resolveMigration(step) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The app will stop trying to import this. The old app's data stays on this phone and is never deleted.")
        }
    }

    private var confirmTitle: String {
        confirming.map { "Mark “\(MigrationStatusSummary.title(of: $0))” as resolved?" } ?? ""
    }

    private func tint(_ tone: MigrationStatusSummary.Tone) -> Color {
        switch tone {
        case .done: colors.accent
        case .attention: .orange
        case .neutral, .waiting: .secondary
        }
    }
}

/// The row that opens the status screen: its name and the import's state in a few words.
struct MigrationStatusLabel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        LabeledContent("Data from the old app") {
            Text(model.migration.headline)
                .foregroundStyle(model.migration.tone == .attention ? Color.orange : .secondary)
        }
    }
}

/// One store: its name and step status, then its counts and the reasons behind them.
private struct StoreRow: View {
    let store: MigrationStatusSummary.Store
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(store.title) {
                Text(store.status).foregroundStyle(tint)
            }
            if !store.counts.isEmpty {
                Text(store.counts.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(store.notes) { note in
                Text(verbatim: "\(note.title): \(note.value)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

extension MigrationStatusSummary.Tone {
    var symbol: String {
        switch self {
        case .neutral: "tray"
        case .done: "checkmark.circle.fill"
        case .waiting: "clock.arrow.circlepath"
        case .attention: "exclamationmark.triangle.fill"
        }
    }
}
