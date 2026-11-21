import AboutKit
import AIKit
import SwiftUI

/// Screens pushed inside the More tab.
enum MoreRoute: Hashable {
    case savedVerses
    case aiAPI
    case audio
    case migration
    case acknowledgements
    case privacyPolicy
    case licence(Licence)
}

/// The More tab: the app, the library, reader settings, acknowledgements and legal text,
/// grouped as in the Flutter More screen.
struct MoreTab: View {
    @Environment(AppModel.self) private var model
    @State private var showsSettings = false

    var body: some View {
        @Bindable var model = model
        let grouped = GroupedColors(theme: model.settings.theme)
        NavigationStack(path: $model.morePath) {
            List {
                Section { AppHeader() }
                    .listRowBackground(Color.clear)

                Section("Library") {
                    NavigationLink(value: MoreRoute.savedVerses) {
                        Label {
                            LabeledContent("Saved Verses", value: savedVersesSummary)
                        } icon: {
                            Image(systemName: "bookmark.fill")
                        }
                    }
                }
                .listRowBackground(grouped?.row)

                Section("Learning tools") {
                    // Flutter's row: the label, with the chosen provider beneath.
                    NavigationLink(value: MoreRoute.aiAPI) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("AI API")
                                Text(model.ai.settings.provider.label).font(.subheadline).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "sparkles")
                        }
                    }
                    NavigationLink(value: MoreRoute.audio) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Audio")
                                Text("Word pronunciation and voice").font(.subheadline).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "speaker.wave.2")
                        }
                    }
                }
                .listRowBackground(grouped?.row)

                Section("Reader") {
                    // Opens the same sheet as the reader's toolbar button.
                    Button { showsSettings = true } label: {
                        Label {
                            Text("Reader settings").foregroundStyle(.primary)
                        } icon: {
                            Image(systemName: "slider.horizontal.3")
                        }
                    }
                    NavigationLink(value: MoreRoute.migration) {
                        Label { MigrationStatusLabel() } icon: { Image(systemName: "tray.and.arrow.down") }
                    }
                }
                .listRowBackground(grouped?.row)

                Section("About") {
                    NavigationLink(value: MoreRoute.acknowledgements) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Acknowledgements")
                                Text("Data sources and licences").font(.subheadline).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "rosette")
                        }
                    }
                }
                .listRowBackground(grouped?.row)

                Section("Legal") {
                    NavigationLink(value: MoreRoute.privacyPolicy) {
                        Label("Privacy Policy", systemImage: "hand.raised")
                    }
                }
                .listRowBackground(grouped?.row)
            }
            // As in the settings sheet: rows keep their first background unless the List is rebuilt.
            .id(model.settings.theme)
            .navigationDestination(for: MoreRoute.self) { route in
                switch route {
                case .savedVerses: SavedVersesView()
                case .aiAPI: AISettingsView()
                case .audio: AudioSettingsView()
                case .migration: MigrationStatusView()
                case .acknowledgements: AcknowledgementsView()
                case .privacyPolicy: LegalTextView(title: "Privacy Policy", resource: BundledText(name: "privacy_policy", fileExtension: "txt"), kind: .policy)
                case .licence(let licence):
                    LegalTextView(title: licence.name, resource: licence.bundledText ?? BundledText(name: "", fileExtension: nil), kind: .licence)
                }
            }
            .scrollContentBackground(grouped == nil ? .automatic : .hidden)
            .background { grouped?.background.ignoresSafeArea() }
            .navigationTitle("More")
            .sheet(isPresented: $showsSettings) { ReaderSettingsSheet() }
        }
    }

    private var savedVersesSummary: String {
        let saved = model.savedVerses
        if saved.isUnreadable { return "Could not be read" }
        return saved.rows.isEmpty ? "None saved yet" : "\(saved.rows.count) saved"
    }
}

/// The app's name, what it is for, and the version and build from the bundle.
private struct AppHeader: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Acquiro").font(.title2.weight(.semibold))
            Text("Learn languages with the Bible").font(.subheadline).foregroundStyle(.secondary)
            Text(Self.version).font(.footnote).foregroundStyle(.secondary).padding(.top, 4)
        }
        .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))
        .accessibilityElement(children: .combine)
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "Version \(version) (\(build))"
    }
}
