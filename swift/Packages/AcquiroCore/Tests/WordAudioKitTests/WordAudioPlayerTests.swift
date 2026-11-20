import Foundation
import SettingsKit
import Testing
@testable import WordAudioKit

private let premium = MandarinVoice(id: "premium", name: "Lilian (Premium)", language: "zh-CN", quality: .premium, gender: .female)
private let standard = MandarinVoice(id: "standard", name: "Tingting", language: "zh-CN", quality: .standard, gender: .female)

@MainActor private func waitUntil(_ condition: () -> Bool) async {
    while !condition() { await Task.yield() }
}

@MainActor @Suite struct WordAudioPlayerTests {
    @Test func theWordPlaysWithTheSavedVoiceAndThePlayerGoesIdleAfter() async throws {
        let store = InMemoryExtendedSettingsStore()
        try store.saveMandarinVoiceID("standard")
        let speaker = FakeWordSpeaker(voices: [premium, standard])
        speaker.finishesImmediately = false
        let player = WordAudioPlayer(speaker: speaker, store: store)

        player.toggle(.word("圣经"))
        #expect(player.playing == .word("圣经"))
        await waitUntil { speaker.isSpeaking }
        speaker.finish()
        await waitUntil { player.playing == nil }
        #expect(speaker.spoken.map(\.voice.id) == ["standard"])
        #expect(player.failure == nil)
    }

    @Test func tappingThePlayingWordStopsIt() async {
        let speaker = FakeWordSpeaker(voices: [premium])
        speaker.finishesImmediately = false
        let player = WordAudioPlayer(speaker: speaker, store: InMemoryExtendedSettingsStore())
        player.toggle(.word("神"))
        await waitUntil { speaker.isSpeaking }
        player.toggle(.word("神"))
        #expect(player.playing == nil)
        #expect(speaker.stopCount == 1)
        #expect(!speaker.isSpeaking)
    }

    // The next word interrupts the last: the first play's ending must not mark the second idle.
    @Test func aReplacedPlayDoesNotEndTheOneAfterIt() async {
        let speaker = FakeWordSpeaker(voices: [premium])
        speaker.finishesImmediately = false
        let player = WordAudioPlayer(speaker: speaker, store: InMemoryExtendedSettingsStore())
        player.play(.word("神"))
        await waitUntil { speaker.isSpeaking }
        player.play(.word("爱"))
        await waitUntil { speaker.spoken.count == 2 }
        for _ in 0..<20 { await Task.yield() }
        #expect(player.playing == .word("爱"))
        speaker.finish()
        await waitUntil { player.playing == nil }
    }

    @Test func noVoiceInstalledShowsTheDownloadGuidance() async {
        let player = WordAudioPlayer(speaker: FakeWordSpeaker(voices: []), store: InMemoryExtendedSettingsStore())
        player.play(.word("神"))
        await waitUntil { player.playing == nil }
        #expect(player.failure == .init(clip: .word("神"), alert: WordAudioAlert(
            title: "No Mandarin voice installed",
            message: "Download a Mandarin voice in Settings → Accessibility → Read & Speak → Voices.")))
    }

    @Test func anAudioFailureShowsTheSystemReason() async {
        let speaker = FakeWordSpeaker(voices: [premium])
        speaker.failure = .audioFailed("session busy")
        let player = WordAudioPlayer(speaker: speaker, store: InMemoryExtendedSettingsStore())
        player.play(.preview)
        await waitUntil { player.playing == nil }
        #expect(player.failure == .init(clip: .preview, alert: WordAudioAlert(
            title: "Word audio", message: "Could not start word audio: session busy")))
        player.play(.preview)
        #expect(player.failure == nil)
    }

    @Test func otherErrorsUseEachClipsFallback() {
        struct Other: Error {}
        #expect(WordAudioAlert.failure(Other(), fallback: WordAudioClip.word("神").fallback).message == "Could not play word audio.")
        #expect(WordAudioAlert.failure(Other(), fallback: WordAudioClip.preview.fallback).message == "Could not preview this voice.")
    }

    @Test func thePreviewSpeaksFluttersSamplePhrase() async {
        let speaker = FakeWordSpeaker(voices: [premium])
        let player = WordAudioPlayer(speaker: speaker, store: InMemoryExtendedSettingsStore())
        player.play(.preview)
        await waitUntil { player.playing == nil }
        #expect(speaker.spoken.map(\.text) == ["你好，很高兴认识你。"])
    }
}

/// The voice choice goes through the real UserDefaults store, as the app's does.
@MainActor @Suite struct WordAudioVoiceChoiceTests {
    private let key = "extendedSettings"

    private func defaults() -> UserDefaults {
        let name = "WordAudioVoiceChoiceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func aChosenVoiceIsSavedAndReadByTheNextLaunch() throws {
        let defaults = defaults()
        let store = UserDefaultsExtendedSettingsStore(key: key, defaults: defaults)
        let speaker = FakeWordSpeaker(voices: [premium, standard])
        let player = WordAudioPlayer(speaker: speaker, store: store)
        #expect(player.voice == premium)

        #expect(player.choose(standard) == nil)
        #expect(player.voice == standard)
        let relaunched = WordAudioPlayer(speaker: speaker, store: UserDefaultsExtendedSettingsStore(key: key, defaults: defaults))
        #expect(relaunched.voice == standard)
    }

    @Test func anUnreadableStoreIsNotWrittenAndTheChoiceStays() throws {
        let defaults = defaults()
        defaults.set("not settings", forKey: key)
        let store = UserDefaultsExtendedSettingsStore(key: key, defaults: defaults)
        let player = WordAudioPlayer(speaker: FakeWordSpeaker(voices: [premium, standard]), store: store)
        #expect(player.voice == premium)

        #expect(player.choose(standard) == WordAudioAlert(title: "Word audio", message: "Could not save the selected voice."))
        #expect(player.voice == premium)
        #expect(defaults.string(forKey: key) == "not settings")
    }

    // The import from the Flutter app runs after launch and can bring a voice across.
    @Test func reloadingPicksUpAVoiceSavedElsewhere() throws {
        let store = InMemoryExtendedSettingsStore()
        let player = WordAudioPlayer(speaker: FakeWordSpeaker(voices: [premium, standard]), store: store)
        try store.saveMandarinVoiceID("standard")
        #expect(player.voice == premium)
        player.reloadSavedVoice()
        #expect(player.voice == standard)
    }
}
