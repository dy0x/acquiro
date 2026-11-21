import Foundation
import Testing
import ListenKit
import SettingsKit

@Suite("Translation readiness")
struct TranslationReadinessTests {
    @Test func checkingReportsWhatThePhoneHas() async {
        #expect(await TranslationReadiness.check(StatusTranslator(.installed), source: .simplified) == .ready)
        #expect(await TranslationReadiness.check(StatusTranslator(.supported), source: .simplified) == .downloadRequired)
        #expect(await TranslationReadiness.check(StatusTranslator(.unsupported), source: .simplified) == .unavailable)
        #expect(await TranslationReadiness.check(StatusTranslator(nil), source: .simplified)
            == .failed("Unable to check language resources. Try setup again."))
    }

    @Test func eachStateSaysWhatIsHappeningAndOffersTheRightAction() {
        let rows: [(TranslationReadiness, String, TranslationSetupAction?)] = [
            (.checking, "Checking language resources…", nil),
            (.preparing, "Preparing Chinese–English. Follow Apple’s download prompt if needed.", nil),
            (.ready, "Chinese–English ready offline.", nil),
            (.downloadRequired, "Chinese–English download required.", .download),
            (.unavailable, "Chinese–English translation is unavailable on this device.", .retry),
            (.failed("Language setup failed. Check your connection and retry."),
             "Language setup failed. Check your connection and retry.", .retry),
        ]
        for (readiness, text, action) in rows {
            #expect(readiness.statusText == text)
            #expect(readiness.setupAction == action)
        }
        #expect(TranslationSetupAction.download.title == "Download Chinese–English")
        #expect(TranslationSetupAction.retry.title == "Retry setup")
    }

    @Test func setupEndsReadyOrWithAReasonToRetry() {
        #expect(TranslationReadiness(setup: .succeeded) == .ready)
        #expect(TranslationReadiness(setup: .cancelled) == .failed("Setup cancelled. Try again when you are ready."))
        #expect(TranslationReadiness(setup: .failed) == .failed("Language setup failed. Check your connection and retry."))
    }
}

private struct StatusTranslator: Translator {
    struct Unreadable: Error {}
    let status: TranslationResourceStatus?
    init(_ status: TranslationResourceStatus?) { self.status = status }

    func resourceStatus(for source: TranslationSource) async throws -> TranslationResourceStatus {
        guard let status else { throw Unreadable() }
        return status
    }

    func translate(_ text: String, from source: TranslationSource, mode: TranscriptTranslationMode) async throws -> String { text }
}
