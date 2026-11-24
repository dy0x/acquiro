import Foundation
import SettingsKit

public actor TranscriptTranslationQueue {
    private let translator: any Translator
    private let clock: any Clock<Duration>
    private var mode: TranscriptTranslationMode
    private var cache: RecentTranslations
    private var generation = 0
    // An actor alone does not serialize: it lets another call in while one awaits the translator.
    private var busy = false
    private var waiting: [(id: UUID, turn: CheckedContinuation<Void, any Error>)] = []

    public init(
        translator: any Translator,
        mode: TranscriptTranslationMode = .fast,
        capacity: Int = 128,
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.translator = translator
        self.mode = mode
        self.clock = clock
        self.cache = RecentTranslations(capacity: capacity)
    }

    /// The English for one passage. Call it from the passage's own task (SwiftUI's
    /// `.task(id:)` keyed by the passage text) so a passage that changes cancels its old request.
    /// - Cancellation before the translator is called throws `CancellationError` and sends nothing.
    /// - A translator error is thrown to this caller only (usually a `TranslatorError`, whose
    ///   `message` is what the English line shows) and is not cached; later passages are unaffected.
    public func translate(_ text: String, locale: TranscriptLocale, isFinal: Bool) async throws -> String {
        if !isFinal { try await clock.sleep(for: Self.provisionalWait(for: text)) }
        try Task.checkCancellation()
        let source = TranslationSource(locale)
        let key = RecentTranslations.Key(source: source, text: text)
        if let cached = cache.take(key) { return cached }
        try await takeTurn()
        defer { passTurn() }
        try Task.checkCancellation()
        if let cached = cache.take(key) { return cached }
        let started = generation
        let translated = try await translator.translate(text, from: source, mode: mode)
        if started == generation { cache.insert(translated, for: key) }
        return translated
    }

    private func takeTurn() async throws {
        guard busy else { busy = true; return }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (turn: CheckedContinuation<Void, any Error>) in
                if Task.isCancelled { turn.resume(throwing: CancellationError()) } else { waiting.append((id, turn)) }
            }
        } onCancel: {
            Task { await self.leaveLine(id) }
        }
    }

    private func leaveLine(_ id: UUID) {
        guard let index = waiting.firstIndex(where: { $0.id == id }) else { return }
        waiting.remove(at: index).turn.resume(throwing: CancellationError())
    }

    private func passTurn() {
        if waiting.isEmpty { busy = false } else { waiting.removeFirst().turn.resume() }
    }

    static func provisionalWait(for text: String) -> Duration {
        guard let last = text.last(where: { !$0.isWhitespace }) else { return .milliseconds(800) }
        return "。！？!?；;".contains(last) ? .milliseconds(250) : .milliseconds(800)
    }

    public func setMode(_ newMode: TranscriptTranslationMode) {
        guard newMode != mode else { return }
        mode = newMode
        clearCache()
    }

    public func setupSucceeded() { clearCache() }

    private func clearCache() {
        generation += 1
        cache.removeAll()
    }
}

struct RecentTranslations {
    struct Key: Hashable {
        let source: TranslationSource
        let text: String
    }

    let capacity: Int
    private var values: [Key: String] = [:]
    private var order: [Key] = []

    init(capacity: Int) { self.capacity = max(1, capacity) }

    mutating func take(_ key: Key) -> String? {
        guard let value = values[key] else { return nil }
        order.removeAll { $0 == key }
        order.append(key)
        return value
    }

    mutating func insert(_ value: String, for key: Key) {
        if values.updateValue(value, forKey: key) != nil { order.removeAll { $0 == key } }
        order.append(key)
        if order.count > capacity { values[order.removeFirst()] = nil }
    }

    mutating func removeAll() {
        values = [:]
        order = []
    }
}
