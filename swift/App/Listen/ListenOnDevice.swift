import Foundation
import ListenKit

extension Listen {
    /// Apple's speech recognizer, saving to `Application Support/Listen`. A Debug build launched with
    /// `-ListenScriptedSpeech` hears scripted lines instead and saves to a scratch folder.
    static func onDevice() -> Listen {
        #if DEBUG
        if ScriptedSpeechEngine.isRequested {
            return make(ScriptedSpeechEngine(), savingTo: URL.temporaryDirectory
                .appendingPathComponent("ListenScripted-\(UUID().uuidString)", isDirectory: true))
        }
        #endif
        return make(AppleSpeechEngine(), savingTo: URL.applicationSupportDirectory.appendingPathComponent("Listen", isDirectory: true))
    }

    private static func make(_ engine: any SpeechEngine, savingTo directory: URL) -> Listen {
        Listen(engine: engine, openStore: { try await TranscriptStoreHandle.open(directory: directory) })
    }
}
