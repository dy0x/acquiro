import SwiftUI
import WordAudioKit

struct AudioSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var alert: WordAudioAlert?

    var body: some View {
        let grouped = GroupedColors(theme: model.settings.theme)
        let audio = model.wordAudio
        let selected = audio.voice
        List {
            PreferencesSaveNotice()
            Section("Mandarin voice") {
                if audio.voices.isEmpty {
                    Text(WordAudioText.noVoiceInstalled).foregroundStyle(.secondary)
                } else {
                    ForEach(audio.voices) { voice in
                        Button {
                            audio.choose(voice)
                        } label: {
                            HStack {
                                Text(voice.displayLabel).foregroundStyle(.primary)
                                Spacer(minLength: 8)
                                if voice == selected {
                                    Image(systemName: "checkmark")
                                        .fontWeight(.semibold)
                                        .foregroundStyle(.tint)
                                        .accessibilityHidden(true)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .accessibilityAddTraits(voice == selected ? .isSelected : [])
                    }
                }
            }
            .listRowBackground(grouped?.row)

            if selected != nil {
                let isPlaying = audio.playing == .preview
                Section {
                    Button { audio.toggle(.preview) } label: {
                        Label(isPlaying ? "Stop" : "Preview voice", systemImage: isPlaying ? "stop.fill" : "play.fill")
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .alert(audio.failure?.alert.title ?? WordAudioText.title,
                           isPresented: Binding(get: { audio.failure?.clip == .preview }, set: { if !$0 { audio.dismissFailure() } }),
                           presenting: audio.failure) { _ in
                        Button("OK", role: .cancel) {}
                    } message: { failure in
                        Text(failure.alert.message)
                    }
                } footer: {
                    Text(WordAudioText.previewNote)
                }
                .listRowBackground(grouped?.row)
            }

            Section {
                Button { alert = .addVoices } label: {
                    Label("Add more voices", systemImage: "info.circle")
                }
            }
            .listRowBackground(grouped?.row)
        }
        .id(model.settings.theme)
        .scrollContentBackground(grouped == nil ? .automatic : .hidden)
        .readableContentMargins()
        .background { grouped?.background.ignoresSafeArea() }
        .navigationTitle("Audio")
        .toolbarTitleDisplayMode(.inline)
        .alert(alert?.title ?? "", isPresented: Binding(get: { alert != nil }, set: { if !$0 { alert = nil } }),
               presenting: alert) { _ in
            Button("OK", role: .cancel) {}
        } message: { alert in
            Text(alert.message)
        }
        .onDisappear { audio.stop() }
    }
}
