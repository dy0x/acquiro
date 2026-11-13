import AVFoundation
import CoreMedia
import Flutter
import Speech
import UIKit
import SwiftUI
import Translation
import os

struct TranscriptSegment: Codable, Equatable {
  let id: String
  let text: String
  let startMs: Int
  let endMs: Int
  let isFinal: Bool

  var map: [String: Any] {
    ["id": id, "text": text, "startMs": startMs, "endMs": endMs, "isFinal": isFinal]
  }
}

struct TranscriptSession: Codable {
  let id: String
  let title: String
  let locale: String
  let startedAt: String
  var endedAt: String?
  var segments: [TranscriptSegment]
  var interrupted: Bool

  var map: [String: Any] {
    ["id": id, "title": title, "locale": locale, "startedAt": startedAt,
     "endedAt": endedAt as Any? ?? NSNull(), "segments": segments.map(\.map),
     "interrupted": interrupted]
  }
}

final class TranscriptStore {
  private let directory: URL

  init(directory customDirectory: URL? = nil) throws {
    directory = try customDirectory ?? FileManager.default.url(for: .applicationSupportDirectory,
      in: .userDomainMask, appropriateFor: nil, create: true)
      .appendingPathComponent("Transcripts", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
      attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
    var url = directory
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try url.setResourceValues(values)
    for var session in try list() where session.endedAt == nil {
      session.interrupted = true
      session.endedAt = ISO8601DateFormatter().string(from: Date())
      try save(session)
    }
  }

  func save(_ session: TranscriptSession) throws {
    var saved = session
    saved.segments.removeAll { !$0.isFinal }
    try JSONEncoder().encode(saved).write(to: url(session.id),
      options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
  }

  func list() throws -> [TranscriptSession] {
    try FileManager.default.contentsOfDirectory(at: directory,
      includingPropertiesForKeys: nil).filter { $0.pathExtension == "json" }
      .map { try JSONDecoder().decode(TranscriptSession.self, from: Data(contentsOf: $0)) }
      .sorted { $0.startedAt > $1.startedAt }
  }

  func read(_ id: String) throws -> TranscriptSession? {
    let path = try url(id)
    guard FileManager.default.fileExists(atPath: path.path) else { return nil }
    return try JSONDecoder().decode(TranscriptSession.self, from: Data(contentsOf: path))
  }

  func delete(_ id: String) throws {
    let path = try url(id)
    if FileManager.default.fileExists(atPath: path.path) {
      try FileManager.default.removeItem(at: path)
    }
  }

  private func url(_ id: String) throws -> URL {
    guard UUID(uuidString: id) != nil else { throw TranscriptionFailure("Invalid session ID.") }
    return directory.appendingPathComponent(id).appendingPathExtension("json")
  }
}

struct TranscriptionFailure: LocalizedError {
  let message: String
  init(_ message: String) { self.message = message }
  var errorDescription: String? { message }
}

final class TranscriptionPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private var sink: FlutterEventSink?
  private var service: AnyObject?
  private var store: TranscriptStore?
  private var storeError: Error?

  static func register(with registrar: FlutterPluginRegistrar) {
    let instance = TranscriptionPlugin()
    let translation = FlutterMethodChannel(name: "acquiro/translation", binaryMessenger: registrar.messenger())
    translation.setMethodCallHandler { call, result in
      Task { @MainActor in
        guard #available(iOS 26.0, *) else {
          result(FlutterError(code: "unavailable", message: "On-device translation requires iOS 26 or later.", details: nil))
          return
        }
        await TranscriptTranslation.handle(call, result: result, presenter: registrar.viewController)
      }
    }
    let methods = FlutterMethodChannel(name: "acquiro/transcription", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: methods)
    FlutterEventChannel(name: "acquiro/transcription/events", binaryMessenger: registrar.messenger())
      .setStreamHandler(instance)
  }

  override init() {
    super.init()
    do { store = try TranscriptStore() } catch { storeError = error }
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    Task { @MainActor in
      events(["type": "snapshot"].merging(self.snapshot()) { _, new in new })
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    Task { @MainActor in
      do {
        let args = call.arguments as? [String: Any] ?? [:]
        switch call.method {
        case "capabilities":
          if #available(iOS 26.0, *) {
            let locales = await SpeechTranscriber.supportedLocales
            result(["supported": SpeechTranscriber.isAvailable,
              "reason": SpeechTranscriber.isAvailable ? NSNull() : "On-device transcription is unavailable on this device." as Any,
              "locales": locales.filter { $0.language.languageCode?.identifier == "zh" }
                .map { ["id": $0.identifier, "name": Locale.current.localizedString(forIdentifier: $0.identifier) ?? $0.identifier] },
              "microphoneGranted": AVAudioSession.sharedInstance().recordPermission == .granted])
          } else {
            result(["supported": false, "reason": "Live transcription requires iOS 26 or later.",
              "locales": [], "microphoneGranted": false])
          }
        case "getSnapshot": result(self.snapshot())
        case "listSessions": result(try self.requireStore().list().map(\.map))
        case "readSession": result(try self.requireStore().read(try self.argument("id", args))?.map)
        case "deleteSession":
          let id = try self.argument("id", args)
          if #available(iOS 26.0, *), let active = self.service as? LiveTranscriptionService,
            active.session?.id == id, active.isBusy {
            throw TranscriptionFailure("Stop recording before deleting this session.")
          }
          try self.requireStore().delete(id)
          result(nil)
        case "prepareLocale", "startSession", "pauseSession", "resumeSession", "stopSession":
          guard #available(iOS 26.0, *) else { throw TranscriptionFailure("Live transcription requires iOS 26 or later.") }
          let service = try self.liveService()
          if call.method == "prepareLocale" {
            try await service.prepare(localeID: self.argument("locale", args))
            result(nil)
          } else if call.method == "startSession" {
            try await service.start(localeID: self.argument("locale", args))
            result(service.snapshot)
          } else if call.method == "pauseSession" {
            try service.pause()
            result(service.snapshot)
          } else if call.method == "resumeSession" {
            try service.resume()
            result(service.snapshot)
          } else {
            try await service.stop()
            result(service.snapshot)
          }
        default: result(FlutterMethodNotImplemented)
        }
      } catch {
        result(FlutterError(code: "transcription_error", message: error.localizedDescription, details: nil))
      }
    }
  }

  private func argument(_ key: String, _ arguments: [String: Any]) throws -> String {
    guard let value = arguments[key] as? String, !value.isEmpty else {
      throw TranscriptionFailure("Missing \(key).")
    }
    return value
  }

  private func requireStore() throws -> TranscriptStore {
    if let store { return store }
    throw storeError ?? TranscriptionFailure("Transcript storage is unavailable.")
  }

  @MainActor private func snapshot() -> [String: Any] {
    if #available(iOS 26.0, *), let service = service as? LiveTranscriptionService { return service.snapshot }
    return ["sequence": 0, "state": "idle", "session": NSNull(), "error": storeError?.localizedDescription as Any? ?? NSNull()]
  }

  @available(iOS 26.0, *) @MainActor private func liveService() throws -> LiveTranscriptionService {
    if let service = service as? LiveTranscriptionService { return service }
    let created = LiveTranscriptionService(store: try requireStore()) { [weak self] event in self?.sink?(event) }
    service = created
    return created
  }
}

@available(iOS 26.0, *)
@MainActor final class LiveTranscriptionService {
  private let store: TranscriptStore
  private let emit: ([String: Any]) -> Void
  private var state = "idle"
  private var sequence = 0
  private var error: String?
  private(set) var session: TranscriptSession?
  private var analyzer: SpeechAnalyzer?
  private var engine: AVAudioEngine?
  private var input: AsyncStream<AnalyzerInput>.Continuation?
  private var audio: AsyncStream<AVAudioPCMBuffer>.Continuation?
  private var captureTask: Task<Void, Never>?
  private var resultsTask: Task<Void, Never>?
  private var pendingSave: Task<Void, Error>?
  private var observers: [NSObjectProtocol] = []
  private var tapInstalled = false
  private var cleanupInProgress = false

  var isBusy: Bool { cleanupInProgress || ["preparing", "recording", "paused", "interrupted", "stopping"].contains(state) }
  var snapshot: [String: Any] {
    ["sequence": sequence, "state": state, "session": session?.map as Any? ?? NSNull(), "error": error as Any? ?? NSNull()]
  }

  init(store: TranscriptStore, emit: @escaping ([String: Any]) -> Void) {
    self.store = store
    self.emit = emit
    for name in [AVAudioSession.interruptionNotification, AVAudioSession.routeChangeNotification,
                 AVAudioSession.mediaServicesWereResetNotification] {
      observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
        Task { @MainActor in await self?.audioChanged(notification) }
      })
    }
  }

  private func publish() {
    sequence += 1
    emit(["type": "snapshot"].merging(snapshot) { _, new in new })
  }

  private func transcriber(_ localeID: String) async throws -> SpeechTranscriber {
    guard SpeechTranscriber.isAvailable else { throw TranscriptionFailure("On-device transcription is unavailable on this device.") }
    let locales = await SpeechTranscriber.supportedLocales
    guard let locale = locales.first(where: { $0.identifier == localeID && $0.language.languageCode?.identifier == "zh" }) else {
      throw TranscriptionFailure("This Mandarin locale is not supported on this device.")
    }
    try await AssetInventory.reserve(locale: locale)
    let module = SpeechTranscriber(locale: locale, transcriptionOptions: [],
      reportingOptions: [.volatileResults], attributeOptions: [.audioTimeRange])
    if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
      emit(["type": "progress", "progress": 0.0])
      try await request.downloadAndInstall()
      emit(["type": "progress", "progress": 1.0])
    }
    return module
  }

  func prepare(localeID: String) async throws {
    guard !isBusy else { throw TranscriptionFailure("A transcription operation is already active.") }
    session = nil
    state = "preparing"
    error = nil
    publish()
    do {
      _ = try await transcriber(localeID)
      state = "idle"
      publish()
    } catch {
      state = "failed"
      self.error = error.localizedDescription
      publish()
      throw error
    }
  }

  func start(localeID: String) async throws {
    guard !isBusy else { throw TranscriptionFailure("A transcription operation is already active.") }
    state = "preparing"
    error = nil
    session = nil
    publish()
    do {
      let granted = await withCheckedContinuation { continuation in
        AVAudioSession.sharedInstance().requestRecordPermission { continuation.resume(returning: $0) }
      }
      guard granted else { throw TranscriptionFailure("Microphone access is required. Enable it in iOS Settings.") }
      let module = try await transcriber(localeID)
      guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]) else {
        throw TranscriptionFailure("No compatible transcription audio format is available.")
      }
      let audioSession = AVAudioSession.sharedInstance()
      try audioSession.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
      try audioSession.setActive(true)
      let engine = AVAudioEngine()
      self.engine = engine
      let sourceFormat = engine.inputNode.outputFormat(forBus: 0)
      guard sourceFormat.sampleRate > 0, sourceFormat.channelCount > 0,
        let converter = AVAudioConverter(from: sourceFormat, to: format) else {
        throw TranscriptionFailure("The microphone audio format cannot be converted.")
      }
      let analyzer = SpeechAnalyzer(modules: [module])
      self.analyzer = analyzer
      let (inputs, inputContinuation) = AsyncStream<AnalyzerInput>.makeStream(bufferingPolicy: .bufferingOldest(128))
      self.input = inputContinuation
      let (buffers, audioContinuation) = AsyncStream<AVAudioPCMBuffer>.makeStream(bufferingPolicy: .bufferingOldest(128))
      self.audio = audioContinuation
      let now = Date()
      session = TranscriptSession(id: UUID().uuidString, title: "Listening · \(DateFormatter.localizedString(from: now, dateStyle: .medium, timeStyle: .short))",
        locale: localeID, startedAt: ISO8601DateFormatter().string(from: now), endedAt: nil, segments: [], interrupted: false)
      try store.save(session!)
      resultsTask = Task { [weak self] in
        do {
          for try await result in module.results {
            try await self?.accept(result)
          }
        } catch {
          await self?.fail(error)
        }
      }
      try await analyzer.start(inputSequence: inputs)
      guard state == "preparing" else {
        throw TranscriptionFailure(error ?? "Transcription setup was interrupted.")
      }
      captureTask = Task.detached { [weak self] in
        do {
          for await buffer in buffers {
            let capacity = AVAudioFrameCount(ceil(Double(buffer.frameLength) * format.sampleRate / sourceFormat.sampleRate)) + 256
            guard let converted = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else {
              throw TranscriptionFailure("Unable to allocate an audio buffer.")
            }
            var supplied = false
            var conversionError: NSError?
            let status = converter.convert(to: converted, error: &conversionError) { _, status in
              if supplied { status.pointee = .noDataNow; return nil }
              supplied = true
              status.pointee = .haveData
              return buffer
            }
            if status == .error {
              if let conversionError { throw conversionError }
              throw TranscriptionFailure("Audio conversion failed.")
            }
            if converted.frameLength > 0 {
              if case .dropped = inputContinuation.yield(AnalyzerInput(buffer: converted, bufferStartTime: nil)) {
                throw TranscriptionFailure("Transcription could not keep up with audio. Recording stopped to avoid an unmarked gap.")
              }
            }
          }
          inputContinuation.finish()
        } catch {
          inputContinuation.finish()
          await self?.fail(error)
        }
      }
      engine.inputNode.installTap(onBus: 0, bufferSize: 1024, format: sourceFormat) { [weak self] buffer, _ in
        guard let copy = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: buffer.frameLength) else {
          Task { @MainActor in await self?.fail(TranscriptionFailure("Unable to retain microphone audio. Recording stopped; this session contains a gap.")) }
          return
        }
        copy.frameLength = buffer.frameLength
        let src = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
        let dst = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
        for index in src.indices {
          if let source = src[index].mData, let destination = dst[index].mData {
            memcpy(destination, source, Int(src[index].mDataByteSize))
          }
        }
        if case .dropped = audioContinuation.yield(copy) {
          Task { @MainActor in await self?.fail(TranscriptionFailure("Audio processing fell behind. Recording stopped; this session contains a gap.")) }
        }
      }
      tapInstalled = true
      engine.prepare()
      try engine.start()
      state = "recording"
      publish()
    } catch {
      await fail(error)
      throw error
    }
  }

  private func accept(_ result: SpeechTranscriber.Result) async throws {
    guard !cleanupInProgress, state != "failed", state != "completed", var current = session else { return }
    let startSeconds = result.range.start.seconds
    let endSeconds = CMTimeRangeGetEnd(result.range).seconds
    guard startSeconds.isFinite, endSeconds.isFinite, startSeconds >= 0,
      endSeconds >= startSeconds, endSeconds < Double(Int.max / 1000) else {
      throw TranscriptionFailure("The recognizer returned an invalid audio timestamp.")
    }
    let log = OSLog(subsystem: "com.dyox.acquiro", category: "Transcription")
    os_signpost(.event, log: log, name: "Recognition result", "final=%d characters=%d", result.isFinal ? 1 : 0, result.text.characters.count)
    let start = Int((startSeconds * 1000).rounded())
    let end = Int((endSeconds * 1000).rounded())
    let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
    let id = "\(current.id):\(start)"
    let segment = TranscriptSegment(id: id, text: text, startMs: start, endMs: end, isFinal: result.isFinal)
    if current.segments.contains(segment) { return }
    let removed = current.segments.filter { !$0.isFinal && ($0.startMs < end && $0.endMs > start || $0.startMs == start) }
    current.segments.removeAll { removed.contains($0) }
    if !text.isEmpty, !current.segments.contains(where: { $0.isFinal && $0.id == id }) {
      current.segments.append(segment)
    }
    current.segments.sort { $0.startMs < $1.startMs }
    session = current
    sequence += 1
    if result.isFinal {
      let saved = current
      let store = self.store
      let write = Task.detached { try store.save(saved) }
      pendingSave = write
      try await write.value
      pendingSave = nil
      guard !cleanupInProgress, state != "failed", state != "completed", session?.id == current.id else { return }
    }
    if result.isFinal || removed.count > 1 || removed.contains(where: { $0.id != id }) || text.isEmpty {
      publish()
    } else {
      emit(["type": "segment", "sequence": sequence, "sessionId": current.id, "segment": segment.map])
    }
  }

  func pause() throws {
    guard state == "recording", let engine else { return }
    engine.pause()
    do {
      try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    } catch {
      try? engine.start()
      throw error
    }
    state = "paused"
    publish()
  }

  func resume() throws {
    guard state == "paused", let engine else { return }
    try AVAudioSession.sharedInstance().setActive(true)
    try engine.start()
    state = "recording"
    publish()
  }

  func stop() async throws {
    guard state == "recording" || state == "paused" || state == "interrupted" else {
      if state == "preparing" || state == "stopping" { throw TranscriptionFailure("Please wait for the current operation to finish.") }
      return
    }
    state = "stopping"
    publish()
    let timeout = Task { [weak self] in
      do { try await Task.sleep(nanoseconds: 15_000_000_000) } catch { return }
      guard let self, self.state == "stopping" else { return }
      await self.fail(TranscriptionFailure("Transcription finalization timed out. Previously finalized text has been saved."))
    }
    defer { timeout.cancel() }
    haltMicrophone()
    audio?.finish()
    await captureTask?.value
    input?.finish()
    do {
      try await analyzer?.finalizeAndFinishThroughEndOfInput()
      await resultsTask?.value
      if state == "failed" { throw TranscriptionFailure(error ?? "Transcription failed.") }
      session?.segments.removeAll { !$0.isFinal }
      session?.endedAt = ISO8601DateFormatter().string(from: Date())
      if let session { try store.save(session) }
      releaseAudio()
      state = "completed"
      publish()
    } catch {
      await fail(error)
      throw error
    }
  }

  private func haltMicrophone() {
    engine?.stop()
    if tapInstalled { engine?.inputNode.removeTap(onBus: 0); tapInstalled = false }
  }

  private func releaseAudio() {
    engine = nil
    analyzer = nil
    input = nil
    audio = nil
    captureTask = nil
    resultsTask = nil
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  private func fail(_ failure: Error) async {
    guard !cleanupInProgress, state != "failed", state != "completed" else { return }
    cleanupInProgress = true
    defer { cleanupInProgress = false }
    state = "failed"
    error = failure.localizedDescription
    haltMicrophone()
    audio?.finish()
    input?.finish()
    captureTask?.cancel()
    resultsTask?.cancel()
    await analyzer?.cancelAndFinishNow()
    _ = try? await pendingSave?.value
    pendingSave = nil
    session?.interrupted = true
    session?.segments.removeAll { !$0.isFinal }
    session?.endedAt = ISO8601DateFormatter().string(from: Date())
    do { if let session { try store.save(session) } }
    catch { self.error = "\(failure.localizedDescription) Transcript saving also failed: \(error.localizedDescription)" }
    releaseAudio()
    publish()
  }

  private func audioChanged(_ notification: Notification) async {
    guard state == "recording" || state == "paused" else { return }
    if notification.name == AVAudioSession.interruptionNotification {
      guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
        AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
    } else if notification.name == AVAudioSession.routeChangeNotification {
      guard let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
        let reason = AVAudioSession.RouteChangeReason(rawValue: raw),
        [.oldDeviceUnavailable, .newDeviceAvailable, .noSuitableRouteForCategory, .routeConfigurationChange].contains(reason) else { return }
    }
    session?.interrupted = true
    state = "interrupted"
    error = "Audio was interrupted. Start a new session to resume listening."
    publish()
    do { try await stop() } catch { }
  }
}

@available(iOS 26.0, *)
@MainActor
private enum TranscriptTranslation {
  static var sessions: [String: TranslationSession] = [:]
  static func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult, presenter: UIViewController?) async {
    let arguments = call.arguments as? [String: Any] ?? [:]
    let locale = (arguments["locale"] as? String ?? "zh-CN").uppercased()
    let source = Locale.Language(identifier: locale.contains("TW") || locale.contains("HANT") ? "zh-Hant" : "zh-Hans")
    let target = Locale.Language(identifier: "en")
    if call.method == "resourceStatus" {
      let availability = await LanguageAvailability().status(from: source, to: target)
      result(availability == .installed ? "ready" : availability == .supported ? "downloadRequired" : "unavailable")
    } else if call.method == "prepare" {
      guard var presenter else {
        result(FlutterError(code: "unavailable", message: "Unable to open translation setup.", details: nil))
        return
      }
      while let presented = presenter.presentedViewController { presenter = presented }
      var completed = false
      var host: UIViewController?
      let finish: (FlutterError?) -> Void = { error in
        guard !completed else { return }
        completed = true
        host?.dismiss(animated: true) { result(error) }
        host = nil
      }
      host = UIHostingController(rootView: TranscriptTranslationSetup(source: source, target: target, finish: finish))
      host?.isModalInPresentation = true
      if let host { presenter.present(host, animated: true) }
    } else if call.method == "translate", let text = arguments["text"] as? String {
      let availability = await LanguageAvailability().status(from: source, to: target)
      guard availability == .installed else {
        result(FlutterError(code: "download_required", message: "Download Chinese–English in Transcript settings to enable offline translation.", details: nil))
        return
      }
      do {
        let fluent = arguments["mode"] as? String == "fluent"
        let key = source.maximalIdentifier + (fluent ? ":fluent" : ":fast")
        let session: TranslationSession
        if let cached = sessions[key] {
          session = cached
        } else {
          if #available(iOS 26.4, *) {
            session = TranslationSession(installedSource: source, target: target,
              preferredStrategy: fluent ? .highFidelity : .lowLatency)
          } else {
            session = TranslationSession(installedSource: source, target: target)
          }
          sessions[key] = session
        }
        let log = OSLog(subsystem: "com.dyox.acquiro", category: "Translation")
        let signpost = OSSignpostID(log: log)
        os_signpost(.begin, log: log, name: "Translate", signpostID: signpost, "characters=%d", text.count)
        defer { os_signpost(.end, log: log, name: "Translate", signpostID: signpost) }
        let response = try await session.translate(text)
        result(response.targetText)
      } catch {
        result(FlutterError(code: "translation_failed", message: error.localizedDescription, details: nil))
      }
    } else {
      result(FlutterMethodNotImplemented)
    }
  }
}

@available(iOS 26.0, *)
private struct TranscriptTranslationSetup: View {
  let source: Locale.Language
  let target: Locale.Language
  let finish: (FlutterError?) -> Void

  var body: some View {
    VStack(spacing: 20) {
      Text("Chinese–English translation").font(.title2)
      Text("Preparing Chinese–English. Follow Apple’s download prompt if needed.")
        .multilineTextAlignment(.center)
      ProgressView()
      Button("Cancel") {
        finish(FlutterError(code: "cancelled", message: "Translation setup was cancelled.", details: nil))
      }
    }
    .padding(32)
    .translationTask(source: source, target: target) { session in
      do {
        try await session.prepareTranslation()
        finish(nil)
      } catch {
        finish(FlutterError(code: "translation_failed", message: error.localizedDescription, details: nil))
      }
    }
  }
}
