import Foundation
import SettingsKit
import Testing
@testable import WordAudioKit

private let premium = MandarinVoice(id: "premium", name: "Lilian (Premium)", language: "zh-CN", quality: .premium, gender: .female)
private let standard = MandarinVoice(id: "standard", name: "Tingting", language: "zh-CN", quality: .standard, gender: .female)

@MainActor private func waitUntil(_ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async {
    for _ in 0..<10_000 {
        if condition() { return }
        await Task.yield()
    }
    Issue.record("Timed out waiting", sourceLocation: sourceLocation)
}

@MainActor private final class ScriptedSpeaker: WordSpeaker {
    let availableVoices = [premium]
    private(set) var requests: [CheckedContinuation<Void, any Error>] = []
    private(set) var stopCount = 0

    func speak(_ text: String, voiceID: String?) async throws {
        try await withCheckedThrowingContinuation { requests.append($0) }
    }

    func stop() { stopCount += 1 }

    func end(_ index: Int, throwing error: (any Error)? = nil) {
        if let error { requests[index].resume(throwing: error) } else { requests[index].resume() }
    }
}

@MainActor private func preferences(voice: String? = nil) -> Preferences {
    var choices = PreferenceChoices()
    choices.mandarinVoiceID = voice
    return Preferences(storage: InMemoryPreferencesStorage(choices))
}

@MainActor @Suite struct WordAudioPlayerTests {
    @Test func theWordPlaysWithTheSavedVoiceAndThePlayerGoesIdleAfter() async throws {
        let speaker = FakeWordSpeaker(voices: [premium, standard])
        speaker.finishesImmediately = false
        let player = WordAudioPlayer(speaker: speaker, preferences: preferences(voice: "standard"))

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
        let player = WordAudioPlayer(speaker: speaker, preferences: preferences())
        player.toggle(.word("神"))
        await waitUntil { speaker.isSpeaking }
        player.toggle(.word("神"))
        #expect(player.playing == nil)
        #expect(speaker.stopCount == 1)
        #expect(!speaker.isSpeaking)
    }

    @Test func aReplacedPlayDoesNotEndTheOneAfterIt() async {
        let speaker = FakeWordSpeaker(voices: [premium])
        speaker.finishesImmediately = false
        let player = WordAudioPlayer(speaker: speaker, preferences: preferences())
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
        let player = WordAudioPlayer(speaker: FakeWordSpeaker(voices: []), preferences: preferences())
        player.play(.word("神"))
        await waitUntil { player.playing == nil }
        #expect(player.failure == .init(clip: .word("神"), alert: WordAudioAlert(
            title: "No Mandarin voice installed",
            message: "Download a Mandarin voice in Settings → Accessibility → Read & Speak → Voices.")))
    }

    @Test func anAudioFailureShowsTheSystemReason() async {
        let speaker = FakeWordSpeaker(voices: [premium])
        speaker.failure = .audioFailed("session busy")
        let player = WordAudioPlayer(speaker: speaker, preferences: preferences())
        player.play(.preview)
        await waitUntil { player.playing == nil }
        #expect(player.failure == .init(clip: .preview, alert: WordAudioAlert(
            title: "Word audio", message: "Could not start word audio: session busy")))
        player.play(.preview)
        #expect(player.failure == nil)
    }

    @Test func aFailureFromAReplacedPlayIsDropped() async {
        struct Other: Error {}
        let speaker = ScriptedSpeaker()
        let player = WordAudioPlayer(speaker: speaker, preferences: preferences())
        player.play(.word("神"))
        await waitUntil { speaker.requests.count == 1 }
        player.play(.preview)
        await waitUntil { speaker.requests.count == 2 }
        speaker.end(0, throwing: WordAudioError.audioFailed("late"))
        for _ in 0..<20 { await Task.yield() }
        #expect(player.failure == nil)
        #expect(player.playing == .preview)
        speaker.end(1, throwing: Other())
        await waitUntil { player.playing == nil }
        #expect(player.failure == .init(clip: .preview, alert: WordAudioAlert(title: "Word audio", message: "Could not preview this voice.")))
    }

    @Test func aFailureFromAStoppedPlayIsDropped() async {
        let speaker = ScriptedSpeaker()
        let player = WordAudioPlayer(speaker: speaker, preferences: preferences())
        player.play(.word("神"))
        await waitUntil { speaker.requests.count == 1 }
        player.stop()
        #expect(speaker.stopCount == 1)
        speaker.end(0, throwing: WordAudioError.audioFailed("late"))
        for _ in 0..<20 { await Task.yield() }
        #expect(player.failure == nil)
        #expect(player.playing == nil)
    }

    @Test func thePreviewSpeaksFluttersSamplePhrase() async {
        let speaker = FakeWordSpeaker(voices: [premium])
        let player = WordAudioPlayer(speaker: speaker, preferences: preferences())
        player.play(.preview)
        await waitUntil { player.playing == nil }
        #expect(speaker.spoken.map(\.text) == ["你好，很高兴认识你。"])
    }
}

@MainActor @Suite struct WordAudioVoiceChoiceTests {
    @Test func aChosenVoiceIsSavedAndReadByTheNextLaunch() {
        let storage = InMemoryPreferencesStorage()
        let speaker = FakeWordSpeaker(voices: [premium, standard])
        let player = WordAudioPlayer(speaker: speaker, preferences: Preferences(storage: storage))
        #expect(player.voice == premium)

        player.choose(standard)
        #expect(player.voice == standard)
        let relaunched = WordAudioPlayer(speaker: speaker, preferences: Preferences(storage: storage))
        #expect(relaunched.voice == standard)
    }

    @Test func choosingAVoiceStopsThePreview() async {
        let speaker = FakeWordSpeaker(voices: [premium, standard])
        speaker.finishesImmediately = false
        let player = WordAudioPlayer(speaker: speaker, preferences: preferences())
        player.play(.preview)
        await waitUntil { speaker.isSpeaking }
        player.choose(standard)
        #expect(player.playing == nil)
        #expect(speaker.stopCount == 1)
    }

    @Test func aFailedSaveKeepsTheVoiceSavedBeforeAndIsReported() {
        let storage = InMemoryPreferencesStorage()
        let preferences = Preferences(storage: storage)
        let player = WordAudioPlayer(speaker: FakeWordSpeaker(voices: [premium, standard]), preferences: preferences)
        player.choose(standard)
        storage.failWrites = true
        player.choose(premium)
        #expect(player.voice == standard && preferences.saveFailure != nil)
    }

    @Test func aSavedVoiceThatIsGoneFallsBackWithoutBeingForgotten() {
        let speaker = FakeWordSpeaker(voices: [premium])
        let player = WordAudioPlayer(speaker: speaker, preferences: preferences(voice: "standard"))
        #expect(player.voice == premium)
        #expect(player.savedVoiceID == "standard")
        speaker.availableVoices = [premium, standard]
        #expect(player.voice == standard)
    }

    @Test func aVoiceSavedElsewhereIsUsedWithoutReloading() throws {
        let preferences = preferences()
        let player = WordAudioPlayer(speaker: FakeWordSpeaker(voices: [premium, standard]), preferences: preferences)
        try preferences.update { $0.mandarinVoiceID = "standard" }
        #expect(player.voice == standard)
    }
}
