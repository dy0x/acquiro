import AboutKit
import Foundation
import Testing

private let swiftRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
private let repoRoot = swiftRoot.deletingLastPathComponent()

/// The file names project.yml copies into the app bundle.
private func bundledResources() throws -> [String: String] {
    let spec = try String(contentsOf: swiftRoot.appendingPathComponent("project.yml"), encoding: .utf8)
    var resources: [String: String] = [:]
    for line in spec.components(separatedBy: "\n") {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("- path: ") else { continue }
        let path = String(trimmed.dropFirst("- path: ".count))
        resources[(path as NSString).lastPathComponent] = path
    }
    return resources
}

/// Legal texts the About screens show; they are not data that needs acknowledging.
private let legalTexts: Set = ["privacy_policy.txt", "ofl-1.1.txt"]

@Test func everyBundledResourceIsAcknowledged() throws {
    let covered = Set(Acknowledgement.all.flatMap(\.files))
    let shipped = Set(try bundledResources().keys).subtracting(legalTexts)
    #expect(!shipped.isEmpty)
    #expect(shipped.subtracting(covered).isEmpty, "Bundled without an acknowledgement")
    #expect(covered.subtracting(shipped).isEmpty, "Acknowledged but not bundled")
}

@Test func bundledLicenceTextsShipAndAreComplete() throws {
    let resources = try bundledResources()
    for licence in Licence.allCases {
        guard let name = licence.bundledText else { continue }
        let path = try #require(resources["\(name).txt"], "\(name).txt is not bundled")
        let text = try String(contentsOf: swiftRoot.appendingPathComponent(path), encoding: .utf8)
        #expect(text.contains("SIL OPEN FONT LICENSE Version 1.1 - 26 February 2007"))
        #expect(text.contains("OTHER DEALINGS IN THE FONT SOFTWARE."))
    }
    #expect(resources["privacy_policy.txt"] == "../assets/legal/privacy_policy.txt")
}

@Test func privacyPolicySplitsLikeTheFlutterScreen() throws {
    let text = try String(contentsOf: repoRoot.appendingPathComponent("assets/legal/privacy_policy.txt"), encoding: .utf8)
    let blocks = LegalDocument(policy: text).blocks
    #expect(blocks.first == .title("Acquiro Privacy Policy"))
    #expect(blocks.dropFirst().first == .note("Effective date: 12 November 2026"))
    #expect(blocks.contains(.heading("About this policy")))
    #expect(blocks.contains { if case .paragraph(let body) = $0 { body.hasPrefix("You do not need an Acquiro account.") } else { false } })
    // Every heading is followed by body text, so no paragraph was taken for a heading.
    for (block, next) in zip(blocks, blocks.dropFirst()) where block.isHeading {
        #expect(!next.isHeading, "\(block) is followed by another heading")
    }
}

@Test func licenceReflowKeepsEveryWord() throws {
    let text = try String(contentsOf: repoRoot.appendingPathComponent("docs/licenses/ofl-1.1.txt"), encoding: .utf8)
    let blocks = LegalDocument(licence: text).blocks
    func words(_ string: String) -> [Substring] {
        string.split(whereSeparator: \.isWhitespace).filter { !$0.allSatisfy { $0 == "-" } }
    }
    #expect(blocks.flatMap { words($0.text) } == words(text))
    for heading in ["SIL OPEN FONT LICENSE Version 1.1 - 26 February 2007", "PREAMBLE", "DEFINITIONS",
                    "PERMISSION & CONDITIONS", "TERMINATION", "DISCLAIMER"] {
        #expect(blocks.contains(.heading(heading)), "missing heading \(heading)")
    }
    // The two copyright notices stay on their own lines.
    #expect(blocks.first == .paragraph("Noto Sans SC: (c) 2014-2021 Adobe, with Reserved Font Name 'Source'.\nNoto Serif SC: (c) 2017-2024 Adobe."))
}

private extension LegalDocument.Block {
    var isHeading: Bool { if case .heading = self { true } else { false } }
    var text: String {
        switch self {
        case .title(let text), .note(let text), .heading(let text), .paragraph(let text): text
        }
    }
}
