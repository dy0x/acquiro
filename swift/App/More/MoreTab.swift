import AboutKit
import AIKit
import LibraryKit
import SwiftUI

enum MoreRoute: Hashable {
    case savedVerses
    case savedWords
    case savedWord(SavedWord.ID)
    case aiAPI
    case audio
    case migration
    case acknowledgements
    case privacyPolicy
    case licence(Licence)
}

struct MoreTab: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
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
                    NavigationLink(value: MoreRoute.savedWords) {
                        Label {
                            LabeledContent("Saved Words", value: savedWordsSummary)
                        } icon: {
                            Image(systemName: "star.fill")
                        }
                    }
                }
                .listRowBackground(grouped?.row)

                Section("Learning tools") {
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
            .id(model.settings.theme)
            .readableContentMargins()
            .navigationDestination(for: MoreRoute.self) { route in
                switch route {
                case .savedVerses: SavedVersesView()
                case .savedWords: SavedWordsView()
                case .savedWord(let id): SavedWordDetailView(id: id)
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
            .sheet(isPresented: $showsSettings) { ReaderSettingsSheet(regularWidth: sizeClass == .regular) }
        }
    }

    private var savedVersesSummary: String {
        let saved = model.savedVerses
        if saved.isUnreadable { return "Could not be read" }
        return saved.rows.isEmpty ? "None saved yet" : "\(saved.rows.count) saved"
    }

    private var savedWordsSummary: String {
        let saved = model.savedWords
        if saved.isUnreadable { return "Could not be read" }
        return saved.words.isEmpty ? "None saved yet" : "\(saved.words.count) saved"
    }
}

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
