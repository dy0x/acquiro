import AVFoundation
import Observation
import UIKit
import WordAudioKit

@Observable @MainActor final class AVSpeechWordSpeaker: NSObject, WordSpeaker, AVSpeechSynthesizerDelegate {
    /// Read again at launch, when the app comes to the front and before every request, because a
    /// voice downloaded in Settings only shows up after the reader returns.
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
        let voices = MandarinVoices.available(from: AVSpeechSynthesisVoice.speechVoices().map { voice in
            SystemVoice(
                identifier: voice.identifier, name: voice.name, language: voice.language,
                quality: voice.quality.rawValue > AVSpeechSynthesisVoiceQuality.enhanced.rawValue ? .premium
                    : voice.quality == .enhanced ? .enhanced : .standard,
                gender: voice.gender == .male ? .male : voice.gender == .female ? .female : nil)
        })
        // Observation does not compare values, so assigning an equal list would redraw every view.
        if voices != availableVoices { availableVoices = voices }
    }

    func speak(_ text: String, voiceID: String?) async throws {
        refreshVoices()
        let request = try WordSpeechRequest(text: text, voiceID: voiceID, voices: availableVoices)
        guard let voice = AVSpeechSynthesisVoice(identifier: request.voice.id) else { throw WordAudioError.missingVoice }
        if utterance != nil {
            synthesizer.stopSpeaking(at: .immediate)
            finish(deactivating: false)
        }
        guard !Task.isCancelled else { return }
        do { try AudioSessionCoordinator.shared.wordStarted() } catch { throw WordAudioError.audioFailed(error.localizedDescription) }
        let next = AVSpeechUtterance(string: request.text)
        next.voice = voice
        next.rate = AVSpeechUtteranceDefaultSpeechRate
        nonisolated(unsafe) let mine = next
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                utterance = next
                finished = continuation
                synthesizer.speak(next)
            }
        } onCancel: {
            Task { @MainActor [self] in if utterance === mine { stop() } }
        }
    }

    func stop() {
        guard utterance != nil else { return }
        synthesizer.stopSpeaking(at: .immediate)
        finish(deactivating: true)
    }

    private func finish(deactivating: Bool) {
        let continuation = finished
        finished = nil
        utterance = nil
        if deactivating { AudioSessionCoordinator.shared.wordEnded() }
        continuation?.resume()
    }

    // The synthesizer reports on its own queue.
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        nonisolated(unsafe) let ended = utterance
        Task { @MainActor in if self.utterance === ended { finish(deactivating: true) } }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        nonisolated(unsafe) let ended = utterance
        Task { @MainActor in if self.utterance === ended { finish(deactivating: true) } }
    }
}
