import AIKit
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

    func testRealAppleImagePlannerUsesPlannedQueries() async throws {
        guard AppleOnDeviceGenerator.availability.isAvailable else {
            throw XCTSkip("Enable Apple Intelligence and wait for the model to download on this phone.")
        }
        try await Self.waitForActiveTestHost()
        for word in ["神", "神", "神", "羊"] {
            let selection = AISelection(
                selectedText: word, glosses: word == "神" ? ["God", "spirit"] : ["sheep"],
                verseContext: word == "神" ? "起初，神创造天地。" : "耶和华是我的牧者，我必不至缺乏。", language: .chineseCUV)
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
        }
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
