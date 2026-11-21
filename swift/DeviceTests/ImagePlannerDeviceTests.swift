import AIKit
import DictionaryKit
import Foundation
import ImageSearchKit
import XCTest
import UIKit
@testable import Acquiro

/// Opt-in integration checks for the real Apple model on a physical iPhone. No network,
/// credentials, dictionary changes or app-data resets. Run with -only-testing:AcquiroDeviceTests.
final class ImagePlannerDeviceTests: XCTestCase {
    func testStructuredImageResponsePreservesQueryAndExplicitNull() throws {
        for query in ["God hand", "shepherd's flock", nil] {
            XCTAssertEqual(try ImageQueryPlanner.validate(AppleImageQueryResponse.json(query: query)), query)
        }
    }

    func testRealAppleImagePlannerKeepsAConcreteSelectedSubject() async throws {
        guard AppleOnDeviceGenerator.availability.isAvailable else {
            throw XCTSkip("Enable Apple Intelligence and wait for the model to download on this phone.")
        }
        try await Self.waitForActiveTestHost()
        for word in ["羊", "羊", "羊"] {
            let selection = AISelection(
                selectedText: word, glosses: ["sheep"],
                verseContext: "我是好牧人；好牧人为羊舍命。", language: .chineseCUV)
            let generator = RecordingImageGenerator()
            let lifecycle = Task {
                for await _ in NotificationCenter.default.notifications(named: UIApplication.didEnterBackgroundNotification) {
                    await generator.noteBackground()
                }
            }
            defer { lifecycle.cancel() }
            let lookup = ImageLookup(planner: ImageQueryPlanner(onDevice: generator), search: { _ in [] })
            let start = ContinuousClock.now
            let outcome = try await lookup.run(selection)
            let report = "\(word): \(outcome), \(start.duration(to: .now)), adapter: \(await generator.responses)"
            let attachment = XCTAttachment(string: report)
            attachment.lifetime = .keepAlways
            add(attachment)
            guard case .nothingFound(let query) = outcome, query.kind == .planned else {
                XCTFail("Real Apple model did not produce a planned query: \(report)")
                continue
            }
            XCTAssertTrue(query.text.lowercased().contains("sheep"), "The query must retain the selected sheep: \(report)")
        }
    }

    /// Read the actual bundled dictionary, then assert the exact query passed to image search.
    func testBundledGodSenseSearchesForTheChristianGod() async throws {
        let index = try XCTUnwrap(Bundle.main.url(forResource: "dictionary", withExtension: "sqlite"))
        let dictionary = try ChineseDictionary(indexURL: index)
        for term in ["神", "上帝"] {
            let word = try XCTUnwrap(ChineseWord(term))
            let found = try await dictionary.lookup(word)
            let entry = try XCTUnwrap(found)
            let definition = WordDefinition(entry: entry, selectedText: term, inBible: true)
            XCTAssertEqual(definition.glosses, ["God"])
            let selection = AISelection(selectedText: term, reading: definition.reading, glosses: definition.glosses,
                                        verseContext: "起初，\(term)创造天地。")
            let lookup = ImageLookup(planner: ImageQueryPlanner(onDevice: AppleOnDeviceGenerator()), search: { _ in [] })
            let result = try await lookup.run(selection)
            XCTAssertEqual(result, .nothingFound(query: ImageSearchQuery("Christian God", kind: .planned)))
            let attachment = XCTAttachment(string: "\(term): primary gloss \(definition.glosses), result \(result)")
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    /// The owner's Matthew 10:38–40 screenshots, with the bundled dictionary's real glosses and
    /// the real model: never the prompt's old sheep example, the word "null", bare "die" or
    /// "life lost" (mortality charts);
    /// the correct cross control still searches for a cross.
    func testRealPlannerKeepsMatthewTenSelectionsOnTheirMeaning() async throws {
        guard AppleOnDeviceGenerator.availability.isAvailable else {
            throw XCTSkip("Enable Apple Intelligence and wait for the model to download on this phone.")
        }
        try await Self.waitForActiveTestHost()
        let index = try XCTUnwrap(Bundle.main.url(forResource: "dictionary", withExtension: "sqlite"))
        let dictionary = try ChineseDictionary(indexURL: index)
        let cases = [
            ("失", "得着生命的，将要失丧生命；为我失丧生命的，将要得着生命。"),
            ("丧生", "得着生命的，将要失丧生命；为我失丧生命的，将要得着生命。"),
            ("接待", "人接待你们就是接待我；接待我就是接待那差我来的。"),
            ("十字架", "不背着他的十字架跟从我的，也不配作我的门徒。"),
        ]
        var report: [String] = []
        for (term, verse) in cases {
            let word = try XCTUnwrap(ChineseWord(term))
            let found = try await dictionary.lookup(word)
            let entry = try XCTUnwrap(found)
            let definition = WordDefinition(entry: entry, selectedText: term, inBible: true)
            let range = try XCTUnwrap(verse.range(of: term))
            let start = verse.utf16.distance(from: verse.utf16.startIndex, to: range.lowerBound)
            let selection = AISelection(selectedText: term, reading: definition.reading, glosses: definition.glosses,
                                        verseContext: verse, verseContextSelectionStart: start)
            let generator = RecordingImageGenerator()
            let lookup = ImageLookup(planner: ImageQueryPlanner(onDevice: generator), search: { _ in [] })
            let outcome = try await lookup.run(selection)
            report.append("\(term) \(definition.glosses): \(outcome), adapter: \(await generator.responses)")
            if case .nothingFound(let query) = outcome {
                XCTAssertFalse(["sheep", "null", "die", "life lost"].contains(query.text.lowercased()), "\(term) searched \(query.text)")
                if term == "十字架" { XCTAssertTrue(query.text.lowercased().contains("cross"), query.text) }
            } else {
                XCTAssertNotEqual(term, "十字架", "The cross control must still search: \(outcome)")
                XCTAssertEqual(outcome, .noPicture, "\(term): \(outcome)")
            }
        }
        let attachment = XCTAttachment(string: report.joined(separator: "\n"))
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Keep the phone idle with the test host visible: switching apps correctly interrupts
    /// generation. Wait for launch to become active before exercising the real model.
    @MainActor private static func waitForActiveTestHost() async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while UIApplication.shared.applicationState != .active {
            guard ContinuousClock.now < deadline else {
                throw XCTSkip("The test host is not foreground-active; unlock the phone and leave it idle, then rerun.")
            }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

}

private actor RecordingImageGenerator: AIOnDeviceGenerating {
    private let apple = AppleOnDeviceGenerator()
    private(set) var responses: [String] = []

    func generate(prompt: String, locale: String, maxTokens: Int) async throws -> String {
        try await apple.generate(prompt: prompt, locale: locale, maxTokens: maxTokens)
    }

    func noteBackground() { responses.append("App entered background") }

    func confirmImageQuery(prompt: String, locale: String) async throws -> Bool {
        do {
            let confirmed = try await apple.confirmImageQuery(prompt: prompt, locale: locale)
            responses.append("Confirmed: \(confirmed)")
            return confirmed
        } catch {
            responses.append("Confirmation error: \(error)")
            throw error
        }
    }

    func generateImageQuery(prompt: String, locale: String, maxTokens: Int) async throws -> String {
        responses.append("App state before generation: \(await MainActor.run { UIApplication.shared.applicationState.rawValue })")
        do {
            let response = try await apple.generateImageQuery(prompt: prompt, locale: locale, maxTokens: maxTokens)
            responses.append(response)
            return response
        } catch {
            responses.append("Error: \(error)")
            throw error
        }
    }
}
