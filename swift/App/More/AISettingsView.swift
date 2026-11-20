import AIKit
import SettingsKit
import SwiftUI

/// More → AI API: the AI Powered switch, the provider, and for a cloud provider its key and
/// model, in Flutter's wording. A key typed here goes straight to the Keychain. The screen
/// only ever shows whether one is saved, and the field is emptied after every save, when the
/// provider changes, when the app leaves the foreground and when the screen closes.
struct AISettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var keyDraft = ""
    @State private var customModel = ""
    @State private var editsModel = false
    @State private var confirmsRemove = false

    var body: some View {
        let grouped = GroupedColors(theme: model.settings.theme)
        let ai = model.ai
        let provider = ai.settings.provider
        Form {
            Section {
                Toggle(isOn: Binding(get: { ai.settings.premiumEnabled }, set: { ai.setPremiumEnabled($0) })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("AI Powered features")
                        Text("Enable explanations and language learning tools.").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Picker("AI provider", selection: Binding(get: { provider }, set: { ai.chooseProvider($0) })) {
                    ForEach(AIProvider.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            } header: {
                Text("AI settings")
            } footer: {
                if ai.settingsUnreadable { Text("Your AI settings could not be read, so changes here are not saved.") }
            }
            .listRowBackground(grouped?.row)

            if provider.credentialAccount == nil {
                onDeviceSection(ai)
            } else {
                keySection(ai, provider: provider)
                modelSection(ai, provider: provider)
            }

            Section("What leaves your iPhone") {
                Text(Self.privacyNote(for: provider)).font(.subheadline).foregroundStyle(.secondary)
            }
            .listRowBackground(grouped?.row)
        }
        .id(model.settings.theme)
        .scrollContentBackground(grouped == nil ? .automatic : .hidden)
        .background { grouped?.background.ignoresSafeArea() }
        .navigationTitle("AI API")
        .toolbarTitleDisplayMode(.inline)
        .onAppear { ai.reload() }
        .task(id: provider) {
            if provider == .apple { await ai.refreshOnDevice() }
        }
        .onChange(of: provider) { keyDraft = "" }
        .onChange(of: scenePhase) { if scenePhase != .active { keyDraft = "" } }
        .onDisappear { keyDraft = "" }
        .alert("Custom model", isPresented: $editsModel) {
            TextField("Model ID", text: $customModel)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Cancel", role: .cancel) {}
            Button("Save") { ai.setModel(customModel, for: provider) }
        } message: {
            Text("Enter a model ID supported by \(provider.label).")
        }
        .confirmationDialog("Remove the \(provider.label) API key?", isPresented: $confirmsRemove, titleVisibility: .visible) {
            Button("Remove key", role: .destructive) { ai.removeKey(for: provider) }
        } message: {
            Text("AI tools that use \(provider.label) stop working until you add a key again.")
        }
        .alert("AI API", isPresented: Binding(get: { ai.notice != nil }, set: { if !$0 { ai.notice = nil } }), presenting: ai.notice) { _ in
            Button("OK", role: .cancel) {}
        } message: { notice in
            Text(notice.message)
        }
    }

    // MARK: Apple on-device

    private func onDeviceSection(_ ai: AISettingsModel) -> some View {
        Section {
            Text("Runs offline without an API key or per-request charges. Language explanations may be less reliable than cloud models.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack {
                Label(Self.availabilityText(ai.onDevice), systemImage: "info.circle")
                Spacer(minLength: 8)
                Button { Task { await ai.refreshOnDevice() } } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .disabled(ai.onDevice == nil)
                .accessibilityLabel("Check again")
            }
        }
        .listRowBackground(GroupedColors(theme: model.settings.theme)?.row)
    }

    private static func availabilityText(_ status: OnDeviceModelStatus?) -> String {
        switch status {
        case nil: "Checking availability…"
        case .available: "Available · Runs on this device"
        case .unavailable(let reason): reason
        // Until the on-device adapter is in; not Flutter text.
        case .notChecked: "Availability is not checked in this build yet."
        }
    }

    // MARK: Cloud providers

    private func keySection(_ ai: AISettingsModel, provider: AIProvider) -> some View {
        let state = ai.keyState(for: provider)
        let canSave = !AISettingsEditor.trimmedModelName(keyDraft).isEmpty
        let save = {
            ai.saveKey(keyDraft, for: provider)
            keyDraft = ""
        }
        return Section {
            switch state {
            case .saved:
                Label("Key saved", systemImage: "checkmark.circle.fill")
            case .notSaved:
                Label("Not set", systemImage: "key")
                    .foregroundStyle(.secondary)
            case .unreadable:
                Label("Could not read your saved API key.", systemImage: "exclamationmark.triangle")
                Button("Check again") { ai.reload() }
            }
            SecureField(state == .saved ? "New API key" : "API key", text: $keyDraft)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .privacySensitive()
                .submitLabel(.done)
                .onSubmit { if canSave { save() } }
            Button(state == .saved ? "Replace key" : "Save key", action: save)
                .disabled(!canSave)
            if ai.offersLegacyKey(for: provider) {
                Button("Use the key from the old app") { ai.useLegacyKey(for: provider) }
            }
            if state == .saved {
                Button("Remove key", role: .destructive) { confirmsRemove = true }
            }
        } header: {
            Text("\(provider.label) API key")
        } footer: {
            Text("Used only with \(Self.host(provider)). API usage is billed by the provider.")
        }
        .listRowBackground(GroupedColors(theme: model.settings.theme)?.row)
    }

    private func modelSection(_ ai: AISettingsModel, provider: AIProvider) -> some View {
        Section {
            Picker("Model", selection: Binding(get: { ai.settings.model(for: provider) }, set: { ai.setModel($0, for: provider) })) {
                ForEach(ai.modelChoices(for: provider), id: \.self) { Text($0).tag($0) }
            }
            Button("Enter another model ID") {
                customModel = ai.settings.model(for: provider)
                editsModel = true
            }
        } footer: {
            if provider == .deepSeek {
                Text("Flash is the lower-cost choice. deepseek-flash is the current name for the successor to deepseek-v4-flash.")
            }
        }
        .listRowBackground(GroupedColors(theme: model.settings.theme)?.row)
    }

    private static func host(_ provider: AIProvider) -> String {
        provider == .deepSeek ? "api.deepseek.com" : "api.openai.com"
    }

    /// What docs/swift-ai-privacy.md says leaves the device, in plain words. Nothing more.
    private static func privacyNote(for provider: AIProvider) -> String {
        guard provider.credentialAccount != nil else {
            return "The on-device model sends nothing off your iPhone."
        }
        let name = provider.label
        let stored = provider == .openAi ? " The app asks OpenAI not to keep the response for later retrieval." : ""
        return "Only when you ask an AI tool for help, the app sends \(name) the selected word, the verse it is in "
            + "(shortened around the word when the verse is long), its pinyin and up to three dictionary meanings, "
            + "with the model name and your API key. The book, chapter and verse number, saved verses, reading position, "
            + "search history and settings are not sent. \(name) also sees your IP address, as with any web request. "
            + "What \(name) does with the data is set by its own terms.\(stored) "
            + "Answers stay in memory on this iPhone until the app quits."
    }
}
