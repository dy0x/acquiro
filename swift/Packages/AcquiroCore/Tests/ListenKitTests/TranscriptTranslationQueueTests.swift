import Foundation
import Testing
@testable import ListenKit
import SettingsKit

@Suite("Transcript translation queue")
struct TranscriptTranslationQueueTests {
    let simplified = TranscriptLocale(identifier: "zh-CN")!
    let traditional = TranscriptLocale(identifier: "zh-TW")!

    @Test func finalTextIsTranslatedOnceThenServedFromTheCache() async throws {
        let translator = FakeTranslator()
        let queue = TranscriptTranslationQueue(translator: translator, clock: TestClock())

        #expect(try await queue.translate("神爱世人。", locale: simplified, isFinal: true) == "EN 神爱世人。")
        #expect(try await queue.translate("神爱世人。", locale: simplified, isFinal: true) == "EN 神爱世人。")
        #expect(translator.requests == ["神爱世人。"])
    }

    @Test func theLeastRecentlyUsedPassageIsForgottenFirst() async throws {
        let translator = FakeTranslator()
        let queue = TranscriptTranslationQueue(translator: translator, capacity: 2, clock: TestClock())

        _ = try await queue.translate("第一句。", locale: simplified, isFinal: true)
        _ = try await queue.translate("第二句。", locale: simplified, isFinal: true)
        _ = try await queue.translate("第一句。", locale: simplified, isFinal: true) // hit: now most recent
        _ = try await queue.translate("第三句。", locale: simplified, isFinal: true) // evicts 第二句
        _ = try await queue.translate("第一句。", locale: simplified, isFinal: true)
        _ = try await queue.translate("第二句。", locale: simplified, isFinal: true)

        #expect(translator.requests == ["第一句。", "第二句。", "第三句。", "第二句。"])
    }

    @Test func theSameTextInAnotherScriptIsTranslatedSeparately() async throws {
        let translator = FakeTranslator()
        let queue = TranscriptTranslationQueue(translator: translator, clock: TestClock())

        _ = try await queue.translate("神", locale: simplified, isFinal: true)
        _ = try await queue.translate("神", locale: traditional, isFinal: true)

        #expect(translator.detailedRequests.map(\.source) == [.simplified, .traditional])
    }

    @Test func successfulSetupForgetsEarlierTranslations() async throws {
        let translator = FakeTranslator()
        let queue = TranscriptTranslationQueue(translator: translator, clock: TestClock())

        _ = try await queue.translate("神爱世人。", locale: simplified, isFinal: true)
        await queue.setupSucceeded()
        _ = try await queue.translate("神爱世人。", locale: simplified, isFinal: true)

        #expect(translator.requests == ["神爱世人。", "神爱世人。"])
    }

    @Test func aTranslationInFlightDuringSetupIsNotKept() async throws {
        let translator = FakeTranslator()
        let gate = Gate()
        translator.hold(with: gate)
        let queue = TranscriptTranslationQueue(translator: translator, clock: TestClock())

        let first = Task { try await queue.translate("神爱世人。", locale: simplified, isFinal: true) }
        await until { translator.requests.count == 1 }
        await queue.setupSucceeded()
        gate.open()
        #expect(try await first.value == "EN 神爱世人。")
        _ = try await queue.translate("神爱世人。", locale: simplified, isFinal: true)

        #expect(translator.requests == ["神爱世人。", "神爱世人。"])
    }

    @Test func provisionalTextEndingASentenceWaits250Milliseconds() async throws {
        let translator = FakeTranslator()
        let clock = TestClock()
        let queue = TranscriptTranslationQueue(translator: translator, clock: clock)

        let result = Task { try await queue.translate("神爱世人！", locale: simplified, isFinal: false) }
        await until { clock.sleeperCount == 1 }
        clock.advance(by: .milliseconds(249))
        await yield()
        #expect(translator.requests.isEmpty)
        clock.advance(by: .milliseconds(1))

        #expect(try await result.value == "EN 神爱世人！")
    }

    @Test func provisionalTextMidSentenceWaits800Milliseconds() async throws {
        let translator = FakeTranslator()
        let clock = TestClock()
        let queue = TranscriptTranslationQueue(translator: translator, clock: clock)

        let result = Task { try await queue.translate("神爱世人", locale: simplified, isFinal: false) }
        await until { clock.sleeperCount == 1 }
        clock.advance(by: .milliseconds(799))
        await yield()
        #expect(translator.requests.isEmpty)
        clock.advance(by: .milliseconds(1))

        #expect(try await result.value == "EN 神爱世人")
    }

    @Test func aPassageThatChangesDuringTheWaitIsNeverSent() async throws {
        let translator = FakeTranslator()
        let clock = TestClock()
        let queue = TranscriptTranslationQueue(translator: translator, clock: clock)

        let superseded = Task { try await queue.translate("神", locale: traditional, isFinal: false) }
        await until { clock.sleeperCount == 1 }
        clock.advance(by: .milliseconds(400))
        superseded.cancel() // the passage grew: the view's task for "神" ends
        let latest = Task { try await queue.translate("神爱", locale: traditional, isFinal: false) }
        await until { clock.sleeperCount == 1 }
        clock.advance(by: .milliseconds(800))

        #expect(try await latest.value == "EN 神爱")
        await #expect(throws: CancellationError.self) { try await superseded.value }
        #expect(translator.requests == ["神爱"])
    }

    @Test func passagesAreTranslatedOneAtATimeInTheOrderAsked() async throws {
        let translator = FakeTranslator()
        let gate = Gate()
        translator.hold(with: gate)
        let queue = TranscriptTranslationQueue(translator: translator, clock: TestClock())

        let first = Task { try await queue.translate("第一句。", locale: simplified, isFinal: true) }
        await until { translator.requests.count == 1 }
        let second = Task { try await queue.translate("第二句。", locale: simplified, isFinal: true) }
        await yield()
        let third = Task { try await queue.translate("第三句。", locale: simplified, isFinal: true) }
        await yield()
        #expect(translator.requests == ["第一句。"])
        gate.open()

        #expect(try await first.value == "EN 第一句。")
        #expect(try await second.value == "EN 第二句。")
        #expect(try await third.value == "EN 第三句。")
        #expect(translator.requests == ["第一句。", "第二句。", "第三句。"])
    }

    @Test func aPassageCancelledWhileWaitingItsTurnIsSkipped() async throws {
        let translator = FakeTranslator()
        let gate = Gate()
        translator.hold(with: gate)
        let queue = TranscriptTranslationQueue(translator: translator, clock: TestClock())

        let first = Task { try await queue.translate("第一句。", locale: simplified, isFinal: true) }
        await until { translator.requests.count == 1 }
        let stale = Task { try await queue.translate("旧文本", locale: simplified, isFinal: true) }
        await yield()
        let latest = Task { try await queue.translate("第二句。", locale: simplified, isFinal: true) }
        await yield()
        stale.cancel()
        gate.open()

        #expect(try await first.value == "EN 第一句。")
        await #expect(throws: CancellationError.self) { try await stale.value }
        #expect(try await latest.value == "EN 第二句。")
        #expect(translator.requests == ["第一句。", "第二句。"])
    }

    @Test func aFailedPassageReportsItsErrorAndLaterPassagesStillTranslate() async throws {
        let translator = FakeTranslator()
        translator.fail(on: "坏")
        let queue = TranscriptTranslationQueue(translator: translator, clock: TestClock())

        await #expect(throws: TranslatorError.failed("No translation for 坏")) {
            try await queue.translate("坏", locale: simplified, isFinal: true)
        }
        #expect(try await queue.translate("好", locale: simplified, isFinal: true) == "EN 好")
        // A failure is not cached: asking again asks the translator again.
        _ = try? await queue.translate("坏", locale: simplified, isFinal: true)
        #expect(translator.requests == ["坏", "好", "坏"])
    }

    @Test func theChosenModeIsPassedToTheTranslatorAndChangingItForgetsOldResults() async throws {
        let translator = FakeTranslator()
        let queue = TranscriptTranslationQueue(translator: translator, mode: .fluent, clock: TestClock())

        _ = try await queue.translate("神", locale: simplified, isFinal: true)
        await queue.setMode(.fluent)
        _ = try await queue.translate("神", locale: simplified, isFinal: true)
        await queue.setMode(.fast)
        _ = try await queue.translate("神", locale: simplified, isFinal: true)

        #expect(translator.detailedRequests.map(\.mode) == [.fluent, .fast])
    }
}

private func yield() async { for _ in 0..<50 { await Task.yield() } }

/// A `Translator` that answers "EN <text>" and records what it was asked, in order. A text in
/// `failing` throws instead; `gate`, when set, holds the first request until the test opens it.
final class FakeTranslator: Translator, @unchecked Sendable {
    private let lock = NSLock()
    private var log: [Request] = []
    private var failingTexts: Set<String> = []
    private var heldGate: Gate?
    private var status = TranslationResourceStatus.installed

    struct Request: Equatable {
        let text: String
        let source: TranslationSource
        let mode: TranscriptTranslationMode
    }

    var requests: [String] { lock.withLock { log.map(\.text) } }
    var detailedRequests: [Request] { lock.withLock { log } }
    func fail(on text: String) { lock.withLock { _ = failingTexts.insert(text) } }
    func hold(with gate: Gate) { lock.withLock { heldGate = gate } }

    func setResourceStatus(_ value: TranslationResourceStatus) { lock.withLock { status = value } }
    func resourceStatus(for source: TranslationSource) async throws -> TranslationResourceStatus { lock.withLock { status } }

    func translate(_ text: String, from source: TranslationSource, mode: TranscriptTranslationMode) async throws -> String {
        let gate: Gate? = lock.withLock {
            log.append(Request(text: text, source: source, mode: mode))
            defer { heldGate = nil }
            return heldGate
        }
        try await gate?.wait()
        if lock.withLock({ failingTexts.contains(text) }) { throw TranslatorError.failed("No translation for \(text)") }
        return "EN \(text)"
    }
}

/// Lets other tasks run until `condition` holds, or fails the test after a bounded number of turns.
func until(_ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async {
    for _ in 0..<2_000 {
        if condition() { return }
        await Task.yield()
    }
    Issue.record("Condition never became true", sourceLocation: sourceLocation)
}
