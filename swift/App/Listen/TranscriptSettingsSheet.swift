import ListenKit
import SettingsKit
import SwiftUI
import Translation

extension View {
    /// The Transcript settings button for a Listen screen's toolbar, and the sheet it opens.
    /// `locale` is the speech being read, which decides Simplified or Traditional translation.
    func transcriptSettingsButton(locale: TranscriptLocale?) -> some View {
        modifier(TranscriptSettingsButton(locale: locale))
    }
}

private struct TranscriptSettingsButton: ViewModifier {
    let locale: TranscriptLocale?
    @Environment(AppModel.self) private var app
    @State private var isPresented = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { app.lookup.dismiss { isPresented = true } } label: {
                        Label("Transcript Settings", systemImage: "slider.horizontal.3")
                    }
                    .accessibilityIdentifier("listen.settings")
                }
            }
            .sheet(isPresented: $isPresented) {
                TranscriptSettingsSheet(locale: locale ?? TranscriptLocale(identifier: "zh-CN")!)
            }
            // The transcript stays live under the sheet; word taps wait until it closes.
            .onChange(of: isPresented) { _, presented in app.lookup.suspended = presented }
    }
}

/// Text size, reading aids and English translation for transcripts. Every change applies to
/// the transcript behind the sheet at once and is saved through SettingsKit. Flutter's
/// `transcript_settings_sheet.dart`.
struct TranscriptSettingsSheet: View {
    let locale: TranscriptLocale
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    /// Set by Download or Retry; `.translationTask` then runs Apple's download prompt.
    @State private var setup: TranslationSession.Configuration?

    var body: some View {
        let model = app.transcript
        let settings = model.settings
        NavigationStack {
            Form {
                if let notice = model.notice {
                    Section {
                        Label(notice.message, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Text size") {
                    SizeStepper(title: "Chinese", size: Binding {
                        TextSize(settings.transcriptFontSize)
                    } set: { model.setChineseSize($0.points) })
                    SizeStepper(title: "English", size: Binding {
                        TextSize(settings.transcriptEnglishFontSize)
                    } set: { model.setEnglishSize($0.points) })
                }

                Section("Reading aids") {
                    Toggle(isOn: Binding { settings.transcriptToneColoring } set: { model.setToneColoring($0) }) {
                        Text("Tone colouring")
                        ToneSamples(dark: colorScheme == .dark)
                    }
                    Toggle(isOn: Binding { settings.transcriptShowPinyin } set: { model.setShowPinyin($0) }) {
                        Text("Pinyin")
                        Text("Pronunciation above the Chinese characters.")
                    }
                }

                Section {
                    Toggle(isOn: Binding { settings.transcriptShowTranslation } set: { model.setShowTranslation($0) }) {
                        Text("English translation")
                        Text("Under each passage.")
                    }
                    .accessibilityIdentifier("listen.settings.translation")
                    Picker(selection: Binding { settings.transcriptTranslationMode } set: { mode in
                        Task { await model.setTranslationMode(mode) }
                    }) {
                        Text("Fast").tag(TranscriptTranslationMode.fast)
                        Text("Fluent").tag(TranscriptTranslationMode.fluent)
                    } label: {
                        Text("Translation quality")
                        Text("Fluent uses Apple Intelligence on iOS 26.4+ when available; otherwise uses Fast.")
                    }
                    .pickerStyle(.menu)
                    ReadinessRow(readiness: model.readiness)
                    if let action = model.readiness.setupAction {
                        Button(action.title) {
                            if model.beginSetup() {
                                setup = AppleTranslator.setupConfiguration(for: TranslationSource(locale))
                            }
                        }
                        .accessibilityIdentifier("listen.settings.setup")
                    }
                } header: {
                    Text("Translation")
                } footer: {
                    Text("English translation runs on your iPhone. Download Chinese–English once before using it offline.")
                }
            }
            .navigationTitle("Transcript Settings")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .task(id: locale) { await model.checkReadiness(for: locale) }
        .translationTask(setup) { session in
            // The framework hands this session to this closure alone, and nothing else keeps it.
            nonisolated(unsafe) let session = session
            let outcome = await AppleTranslator.prepare(session)
            await model.finishSetup(outcome)
            setup = nil
        }
        // Closing the sheet ends Apple's prompt with it; the row must not stay on Preparing.
        .onDisappear {
            if model.readiness == .preparing { Task { await model.finishSetup(.cancelled) } }
        }
        .presentationDetents([.medium, .large])
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        .sheetAppearance()
    }
}

/// Whether Chinese–English is ready offline. Announced when it changes.
private struct ReadinessRow: View {
    let readiness: TranslationReadiness

    var body: some View {
        HStack(spacing: 12) {
            switch readiness {
            case .checking, .preparing:
                ProgressView()
            case .ready:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            case .downloadRequired:
                Image(systemName: "arrow.down.circle").foregroundStyle(.secondary)
            case .unavailable, .failed:
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
            Text(readiness.statusText)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("listen.settings.readiness")
        .onChange(of: readiness) {
            AccessibilityNotification.Announcement(readiness.statusText).post()
        }
    }
}
