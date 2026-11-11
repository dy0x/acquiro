import Flutter
import FoundationModels
import UIKit
import os

final class AppleAiPlugin: NSObject, FlutterPlugin {
  private var generation: Task<Void, Never>?
  private var generationID: UUID?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "acquiro/apple_ai", binaryMessenger: registrar.messenger())
    let instance = AppleAiPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
    registrar.addApplicationDelegate(instance)
  }

  func applicationDidEnterBackground(_ application: UIApplication) {
    generation?.cancel()
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard #available(iOS 26.0, *) else {
      if call.method == "availability" {
        result("Requires iOS 26 or later and an Apple Intelligence compatible device.")
      } else {
        result(FlutterError(code: "unavailable", message: "Apple AI requires iOS 26 or later. Choose a provider in More → AI API.", details: nil))
      }
      return
    }
    switch call.method {
    case "availability":
      result(unavailableReason() ?? "Available · Runs on this device")
    case "cancel":
      generation?.cancel()
      result(nil)
    case "generate":
      guard let args = call.arguments as? [String: Any],
            let prompt = args["prompt"] as? String,
            let locale = args["locale"] as? String,
            let maxTokens = args["maxTokens"] as? Int else {
        result(FlutterError(code: "arguments", message: "Invalid AI request.", details: nil))
        return
      }
      if let reason = unavailableReason() {
        result(FlutterError(code: "unavailable", message: reason, details: nil))
        return
      }
      let model = SystemLanguageModel.default
      guard model.supportsLocale(Locale(identifier: locale)), model.supportsLocale(Locale(identifier: "en")) else {
        result(FlutterError(code: "language", message: "Apple AI does not support this language on this device. Choose OpenAI or DeepSeek in More → AI API.", details: nil))
        return
      }
      generation?.cancel()
      let previous = generation
      let id = UUID()
      generationID = id
      generation = Task { @MainActor in
        defer {
          if self.generationID == id {
            self.generation = nil
            self.generationID = nil
          }
        }
        await previous?.value
        do {
          try Task.checkCancellation()
          let log = OSLog(subsystem: "com.dyox.acquiro", category: "AppleAI")
          let signpost = OSSignpostID(log: log)
          os_signpost(.begin, log: log, name: "Generation", signpostID: signpost)
          defer { os_signpost(.end, log: log, name: "Generation", signpostID: signpost) }
          let session = LanguageModelSession(model: model)
          let response = try await session.respond(to: prompt,
            options: GenerationOptions(maximumResponseTokens: min(maxTokens, 360)))
          try Task.checkCancellation()
          result(response.content)
        } catch {
          result(FlutterError(code: "generation", message: "Apple AI could not complete the request: \(error.localizedDescription)", details: nil))
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  @available(iOS 26.0, *)
  private func unavailableReason() -> String? {
    switch SystemLanguageModel.default.availability {
    case .available:
      return nil
    case .unavailable(let reason):
      switch reason {
      case .deviceNotEligible: return "This device does not support Apple on-device AI."
      case .appleIntelligenceNotEnabled: return "Enable Apple Intelligence in your device settings."
      case .modelNotReady: return "Apple AI is still preparing. Try again after the model downloads."
      @unknown default: return "Apple on-device AI is currently unavailable."
      }
    }
  }
}
