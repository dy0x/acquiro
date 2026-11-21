import AboutKit
import Foundation
import Testing

private let swiftRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
private let repoRoot = swiftRoot.deletingLastPathComponent()

/// The paths project.yml copies into the app bundle, keyed by their path inside it: a bare
/// file name for a loose file, `folder/file` for each file of a folder reference.
private func bundledResources() throws -> [String: String] {
    let spec = try String(contentsOf: swiftRoot.appendingPathComponent("project.yml"), encoding: .utf8)
    var resources: [String: String] = [:]
    for line in spec.components(separatedBy: "\n") {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("- path: ") else { continue }
        let path = String(trimmed.dropFirst("- path: ".count))
        let url = swiftRoot.appendingPathComponent(path)
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder), isFolder.boolValue else {
            resources[(path as NSString).lastPathComponent] = path
            continue
        }
        for name in try FileManager.default.contentsOfDirectory(atPath: url.path) where !name.hasPrefix(".") {
            resources["\(url.lastPathComponent)/\(name)"] = "\(path)/\(name)"
        }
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
        guard let bundled = licence.bundledText else { continue }
        let path = try #require(resources[bundled.path], "\(bundled.path) is not bundled")
        let text = try String(contentsOf: swiftRoot.appendingPathComponent(path), encoding: .utf8)
        switch licence {
        case .ofl11:
            #expect(text.contains("SIL OPEN FONT LICENSE Version 1.1 - 26 February 2007"))
            #expect(text.contains("OTHER DEALINGS IN THE FONT SOFTWARE."))
        case .lgpl3Plus:
            #expect(text.contains("GNU LESSER GENERAL PUBLIC LICENSE"))
            #expect(text.contains("Version 3, 29 June 2007"))
            #expect(text.contains("permanent authorization for you to choose that version for the"))
        case .publicDomain, .publicDomainUS, .ccBySA4:
            Issue.record("\(licence) does not ship its text")
        }
    }
    // The data folder ships whole, so a file added to it (graphics.txt has its own licence)
    // is caught by the acknowledgement test above.
    #expect(resources["privacy_policy.txt"] == "../assets/legal/privacy_policy.txt")
}

@Test func privacyPolicySplitsLikeTheFlutterScreen() throws {
    let text = try String(contentsOf: repoRoot.appendingPathComponent("assets/legal/privacy_policy.txt"), encoding: .utf8)
    let blocks = LegalDocument(policy: text).blocks
    #expect(blocks.first == .title("Acquiro Privacy Policy"))
    #expect(blocks.dropFirst().first == .note("Effective date: 22 November 2026"))
    #expect(blocks.contains(.heading("About this policy")))
    #expect(blocks.contains { if case .paragraph(let body) = $0 { body.hasPrefix("You do not need an Acquiro account.") } else { false } })
    // Every heading is followed by body text, so no paragraph was taken for a heading.
    for (block, next) in zip(blocks, blocks.dropFirst()) where block.isHeading {
        #expect(!next.isHeading, "\(block) is followed by another heading")
    }
}

@Test func licenceReflowKeepsEveryWordOfEveryBundledLicence() throws {
    let resources = try bundledResources()
    func words(_ string: String) -> [Substring] {
        string.split(whereSeparator: \.isWhitespace).filter { !$0.allSatisfy { $0 == "-" } }
    }
    for licence in Licence.allCases {
        guard let bundled = licence.bundledText else { continue }
        let path = try #require(resources[bundled.path], "\(bundled.path) is not bundled")
        let text = try String(contentsOf: swiftRoot.appendingPathComponent(path), encoding: .utf8)
        let blocks = LegalDocument(licence: text).blocks
        #expect(blocks.flatMap { words($0.text) } == words(text), "\(licence.name) lost or changed words")
        if licence == .ofl11 {
            for heading in ["SIL OPEN FONT LICENSE Version 1.1 - 26 February 2007", "PREAMBLE", "DEFINITIONS",
                            "PERMISSION & CONDITIONS", "TERMINATION", "DISCLAIMER"] {
                #expect(blocks.contains(.heading(heading)), "missing heading \(heading)")
            }
            // The two copyright notices stay on their own lines.
            #expect(blocks.first == .paragraph("Noto Sans SC: (c) 2014-2021 Adobe, with Reserved Font Name 'Source'.\nNoto Serif SC: (c) 2017-2024 Adobe."))
        }
    }
}

private extension LegalDocument.Block {
    var isHeading: Bool { if case .heading = self { true } else { false } }
    var text: String {
        switch self {
        case .title(let text), .note(let text), .heading(let text), .paragraph(let text): text
        }
    }
}
