import SettingsKit
import Testing
@testable import WordAudioKit

private let female = MandarinVoice(id: "female", name: "Mandarin test voice", language: "zh-CN", quality: .standard, gender: .female)
private let male = MandarinVoice(id: "male", name: "Male voice", language: "zh-TW", quality: .standard, gender: .male)

@Suite struct WordAudioErrorTests {
    // The wording is Flutter's; the phone shows these to the reader.
    @Test func messagesMatchFlutter() {
        #expect(WordAudioError.invalidText.message == "Select a word to hear its pronunciation.")
        #expect(WordAudioError.missingVoice.message == "Download a Mandarin voice in Settings → Accessibility → Read & Speak → Voices.")
        #expect(WordAudioError.audioFailed("session busy").message == "Could not start word audio: session busy")
        #expect(WordAudioText.noVoiceInstalled == "No Mandarin voice installed")
        #expect(WordAudioText.addVoicesTitle == "Add a Mandarin voice")
        #expect(WordAudioText.addVoicesMessage == "Open Settings › Accessibility › Read & Speak › Voices › Chinese, then download a Mandarin voice. Come back here and reopen this screen.")
    }

    @Test func otherErrorsShowTheCallersFallback() {
        struct Other: Error {}
        #expect(WordAudioText.message(for: Other(), fallback: WordAudioText.Fallback.play) == "Could not play word audio.")
        #expect(WordAudioText.message(for: WordAudioError.missingVoice, fallback: WordAudioText.Fallback.play)
                == WordAudioError.missingVoice.message)
    }
}

@MainActor @Suite struct WordSpeakerContractTests {
    @Test func blankTextIsRejectedBeforeAnythingPlays() async {
        let speaker = FakeWordSpeaker(voices: [female])
        for text in ["", "  ", "\n\t "] {
            await #expect(throws: WordAudioError.invalidText) { try await speaker.speak(text, voiceID: nil) }
        }
        #expect(speaker.spoken.isEmpty)
    }

    @Test func noInstalledVoiceIsAMissingVoiceError() async {
        let speaker = FakeWordSpeaker(voices: [])
        await #expect(throws: WordAudioError.missingVoice) { try await speaker.speak("你好", voiceID: nil) }
    }

    @Test func aVoiceThatIsNoLongerInstalledIsNotQuietlyReplaced() async {
        let speaker = FakeWordSpeaker(voices: [female])
        await #expect(throws: WordAudioError.missingVoice) { try await speaker.speak("你好", voiceID: "gone") }
        #expect(speaker.spoken.isEmpty)
    }

    @Test func noVoiceIDUsesTheFirstVoiceAndTheTextIsKeptAsGiven() async throws {
        let speaker = FakeWordSpeaker(voices: [female, male])
        try await speaker.speak(" 你好 ", voiceID: nil)
        try await speaker.speak("谢谢", voiceID: "male")
        #expect(speaker.spoken.map(\.voice.id) == ["female", "male"])
        #expect(speaker.spoken.first?.text == " 你好 ")
    }

    @Test func aNewRequestStopsTheOneInProgress() async throws {
        let speaker = FakeWordSpeaker(voices: [female])
        speaker.finishesImmediately = false
        let first = Task { try await speaker.speak("你好", voiceID: nil) }
        while !speaker.isSpeaking { await Task.yield() }
        let second = Task { try await speaker.speak("谢谢", voiceID: nil) }
        try await first.value
        #expect(speaker.stopCount == 1)
        while speaker.spoken.count < 2 || !speaker.isSpeaking { await Task.yield() }
        speaker.finish()
        try await second.value
        #expect(speaker.spoken.map(\.text) == ["你好", "谢谢"])
    }
}

/// Flutter's 'selects installed voice, saves it' and 'new lookup reloads a voice selected
/// elsewhere': a choice made once is what the next lookup plays.
@MainActor @Suite struct ChosenVoicePersistsTests {
    @Test func theSavedChoiceIsWhatNextPlays() async throws {
        let store = InMemoryExtendedSettingsStore()
        let speaker = FakeWordSpeaker(voices: [female, male])
        func play() async throws {
            let saved = try store.load()?.mandarinVoiceId
            try await speaker.speak("你好", voiceID: MandarinVoices.resolve(saved: saved, in: speaker.availableVoices)?.id)
        }
        try await play()
        try store.saveMandarinVoiceID("male")
        try await play()
        #expect(speaker.spoken.map(\.voice.id) == ["female", "male"])
        // Removing the saved voice in Settings falls back without forgetting the choice.
        speaker.availableVoices = [female]
        try await play()
        #expect(speaker.spoken.last?.voice.id == "female")
        #expect(try store.load()?.mandarinVoiceId == "male")
    }
}
