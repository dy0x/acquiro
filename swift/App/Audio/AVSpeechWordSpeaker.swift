import AVFoundation
import Observation
import UIKit
import WordAudioKit

/// Speaks words with Apple's offline voices. A port of the Flutter app's `WordAudioPlugin`:
/// same voices, same session, same error cases. The rules (which voices count, their order,
/// the request checks, the messages) live in `WordAudioKit` and are tested there. What is left
/// here only calls AVFoundation, and only a phone can prove it works.
///
/// Nothing uses it yet; the definition sheet adopts it in the audio UI slice.
@Observable @MainActor final class AVSpeechWordSpeaker: NSObject, WordSpeaker, AVSpeechSynthesizerDelegate {
    /// Read again at launch, when the app comes to the front and before every request, because a
    /// voice downloaded in Settings only shows up after the reader returns. Observable, so a
    /// view showing it redraws.
    private(set) var availableVoices: [MandarinVoice] = []

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var utterance: AVSpeechUtterance?
    @ObservationIgnored private var finished: CheckedContinuation<Void, Never>?
    @ObservationIgnored private var foreground: Task<Void, Never>?

    override init() {
        super.init()
        synthesizer.delegate = self
        refreshVoices()
        foreground = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: UIApplication.didBecomeActiveNotification) {
                self?.refreshVoices()
            }
        }
    }

    deinit { foreground?.cancel() }

    func refreshVoices() {
        availableVoices = MandarinVoices.available(from: AVSpeechSynthesisVoice.speechVoices().map { voice in
            SystemVoice(
                identifier: voice.identifier, name: voice.name, language: voice.language,
                quality: voice.quality.rawValue > AVSpeechSynthesisVoiceQuality.enhanced.rawValue ? .premium
                    : voice.quality == .enhanced ? .enhanced : .standard,
                gender: voice.gender == .male ? .male : voice.gender == .female ? .female : nil)
        })
    }

    func speak(_ text: String, voiceID: String?) async throws {
        refreshVoices()
        let request = try WordSpeechRequest(text: text, voiceID: voiceID, voices: availableVoices)
        guard let voice = AVSpeechSynthesisVoice(identifier: request.voice.id) else { throw WordAudioError.missingVoice }
        // A new word replaces the one still playing. The plugin refused with "busy" instead,
        // but nothing could reach that state: the button was disabled while playing.
        if utterance != nil { stop() }
        guard !Task.isCancelled else { return }
        do { try WordAudioSession.activate() } catch { throw WordAudioError.audioFailed(error.localizedDescription) }
        let next = AVSpeechUtterance(string: request.text)
        next.voice = voice
        next.rate = AVSpeechUtteranceDefaultSpeechRate
        let token = ObjectIdentifier(next)
        // If the caller goes away (the sheet closes) stop this utterance, and only this one.
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                utterance = next
                finished = continuation
                synthesizer.speak(next)
            }
        } onCancel: {
            Task { @MainActor [self] in if utterance.map(ObjectIdentifier.init) == token { stop() } }
        }
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        finish()
    }

    private func finish() {
        let continuation = finished
        finished = nil
        utterance = nil
        WordAudioSession.deactivate()
        continuation?.resume()
    }

    // The synthesizer reports on its own queue. Only the utterance still in `utterance` ends the
    // speech: a cancel that arrives late for a replaced utterance must not end the new one.
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let token = ObjectIdentifier(utterance)
        Task { @MainActor in if self.utterance.map(ObjectIdentifier.init) == token { finish() } }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let token = ObjectIdentifier(utterance)
        Task { @MainActor in if self.utterance.map(ObjectIdentifier.init) == token { finish() } }
    }
}
