import Foundation
import ListenKit
import SettingsKit

extension Listen {
    /// Apple's speech recognizer, saving to `Application Support/Listen`. A Debug build launched with
    /// `-ListenScriptedSpeech` hears scripted lines instead and saves to a scratch folder.
    static func onDevice(preferences: Preferences) -> Listen {
        #if DEBUG
        if ScriptedSpeechEngine.isRequested {
            return make(ScriptedSpeechEngine(), preferences: preferences, savingTo: URL.temporaryDirectory
                .appendingPathComponent("ListenScripted-\(UUID().uuidString)", isDirectory: true))
        }
        #endif
        return make(AppleSpeechEngine(), preferences: preferences, savingTo: URL.applicationSupportDirectory.appendingPathComponent("Listen", isDirectory: true))
    }

    private static func make(_ engine: any SpeechEngine, preferences: Preferences, savingTo directory: URL) -> Listen {
        Listen(engine: engine, openStore: { try await TranscriptStoreHandle.open(directory: directory) },
               recognition: { TranscriptSettings(preferences.choices).transcriptRecognitionMode })
    }
}
