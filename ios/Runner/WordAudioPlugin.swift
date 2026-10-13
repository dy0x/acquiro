import AVFoundation
import Flutter
import UIKit

final class WordAudioPlugin: NSObject, FlutterPlugin, AVSpeechSynthesizerDelegate {
  private let synthesizer = AVSpeechSynthesizer()
  private var completion: FlutterResult?

  static func register(with registrar: FlutterPluginRegistrar) {
    let plugin = WordAudioPlugin()
    plugin.synthesizer.delegate = plugin
    let channel = FlutterMethodChannel(name: "acquiro/word_audio", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(plugin, channel: channel)
  }

  private var mandarinVoices: [AVSpeechSynthesisVoice] {
    AVSpeechSynthesisVoice.speechVoices().filter {
      ["zh-CN", "zh-TW", "zh-SG", "cmn-CN", "cmn-TW"].contains($0.language)
        && ($0.quality.rawValue >= AVSpeechSynthesisVoiceQuality.enhanced.rawValue)
    }.sorted {
      if $0.quality.rawValue != $1.quality.rawValue {
        return $0.quality.rawValue > $1.quality.rawValue
      }
      return $0.identifier < $1.identifier
    }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "voices":
      result(mandarinVoices.map { voice in
        ["id": voice.identifier, "name": voice.name, "language": voice.language,
         "quality": voice.quality.rawValue > AVSpeechSynthesisVoiceQuality.enhanced.rawValue ? "Premium" : "Enhanced",
         "gender": voice.gender == .male ? "Male" : voice.gender == .female ? "Female" : ""]
      })
    case "availability":
      result(mandarinVoices.first?.name)
    case "openSettings":
      guard let url = URL(string: UIApplication.openSettingsURLString) else {
        result(false)
        return
      }
      UIApplication.shared.open(url, options: [:]) { result($0) }
    case "stop":
      synthesizer.stopSpeaking(at: .immediate)
      finish()
      result(nil)
    case "speak":
      guard let args = call.arguments as? [String: Any],
            let text = args["text"] as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        result(FlutterError(code: "invalid_text", message: "Select a word to hear its pronunciation.", details: nil))
        return
      }
      let voiceId = args["voiceId"] as? String
      let selectedVoice = voiceId == nil ? mandarinVoices.first : mandarinVoices.first { $0.identifier == voiceId }
      guard let voice = selectedVoice else {
        result(FlutterError(code: "missing_voice", message: "Download an Enhanced or Premium Mandarin voice in Settings → Accessibility → Read & Speak → Voices.", details: nil))
        return
      }
      guard completion == nil else {
        result(FlutterError(code: "busy", message: "Word audio is already playing.", details: nil))
        return
      }
      do {
        let session = AVAudioSession.sharedInstance()
        if session.category != .playAndRecord {
          try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        }
        try session.setActive(true)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = args["slow"] as? Bool == true ? 0.35 : AVSpeechUtteranceDefaultSpeechRate
        completion = result
        synthesizer.speak(utterance)
      } catch {
        result(FlutterError(code: "audio_failed", message: "Could not start word audio: \(error.localizedDescription)", details: nil))
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func finish() {
    let result = completion
    completion = nil
    if AVAudioSession.sharedInstance().category == .playback {
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    result?(nil)
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    finish()
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
    finish()
  }
}
