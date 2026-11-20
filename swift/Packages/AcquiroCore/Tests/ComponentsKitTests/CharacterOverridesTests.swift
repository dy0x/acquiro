import ComponentsKit
import CoreText
import CryptoKit
import Foundation
import Testing

private let repoRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
private let dictionaryURL = repoRoot.appendingPathComponent("assets/data/character_components/dictionary.txt")
private let bibleURL = repoRoot.appendingPathComponent("assets/data/CUVS.txt")

private func scalar(_ string: String) -> Unicode.Scalar {
    precondition(string.unicodeScalars.count == 1, string)
    return string.unicodeScalars.first!
}

private func han(_ string: String) -> HanCharacter { HanCharacter(scalar(string))! }

/// The unmodified file as the dictionary's own lines, for checks the public API hides.
private func rawDecompositions() throws -> [Unicode.Scalar: String] {
    var result: [Unicode.Scalar: String] = [:]
    for line in try Data(contentsOf: dictionaryURL).split(separator: 0x0A) {
        let object = try #require(try JSONSerialization.jsonObject(with: line) as? [String: Any])
        result[scalar(object["character"] as! String)] = (object["decomposition"] as! String)
    }
    return result
}

private func leaves(of ids: String) -> [Unicode.Scalar] {
    ids.unicodeScalars.filter { !(0x2FF0...0x2FFB).contains($0.value) }
}

// MARK: The dictionary is not touched

/// The overrides are the app's own data. If this fails, someone edited or replaced the
/// LGPL file; the licence position in docs/licenses/character-component-overrides.md assumes
/// it is the pinned upstream file (SOURCE.txt, character-components-prototype.md).
@Test func theDictionaryFileIsStillTheUnmodifiedPinnedUpstreamFile() throws {
    let digest = SHA256.hash(data: try Data(contentsOf: dictionaryURL)).map { String(format: "%02x", $0) }.joined()
    #expect(digest == "744bb05d5b0742e9ee35c37791f94d56a173349b3367569e7ca11e510364d203")
}

/// When Make Me a Hanzi is updated and a record gets its part, the override for it is
/// obsolete. This fails (naming the character) so the entry is deleted instead of lingering;
/// at run time the dictionary already wins (see the test below).
@Test func everyOverrideTargetStillHasAnUnknownMarkerInTheUnmodifiedDictionary() throws {
    let raw = try rawDecompositions()
    for entry in CharacterOverrides.all {
        let decomposition = try #require(raw[entry.character], "\(entry.character) has no dictionary record")
        #expect(decomposition.contains(Part.unknownText),
                "The dictionary now gives \(entry.character) as \(decomposition): delete its override.")
    }
}

// MARK: The table itself

@Test func everyOverrideIsAValidCompleteSequenceForACharacterTheBibleUses() throws {
    let bible = Set(try String(contentsOf: bibleURL, encoding: .utf8).unicodeScalars)
    var seen = Set<Unicode.Scalar>()
    #expect(CharacterOverrides.all.count > 50)
    for entry in CharacterOverrides.all {
        #expect(seen.insert(entry.character).inserted, "\(entry.character) is listed twice")
        let parts = try #require(CharacterParts(radical: entry.character, ids: entry.ids), "\(entry.character) \(entry.ids)")
        #expect(!parts.isPartial && !entry.ids.contains(Part.unknownText), "\(entry.character) still has a ？")
        #expect(parts.parts.count >= 2, "\(entry.character) \(entry.ids) is not a decomposition")
        #expect(bible.contains(entry.character), "\(entry.character) is not in the bundled Bible")
        // A character is not its own part.
        #expect(!leaves(of: entry.ids).contains(entry.character), "\(entry.character) contains itself")
    }
}

/// The parts the dictionary does give stay, in order; an override only fills what was `？`.
@Test func anOverrideKeepsEveryPartTheDictionaryAlreadyGave() throws {
    let raw = try rawDecompositions()
    for entry in CharacterOverrides.all {
        var remaining = leaves(of: entry.ids)[...]
        for known in leaves(of: raw[entry.character]!) where known != Part.unknownText.unicodeScalars.first! {
            guard let index = remaining.firstIndex(of: known) else {
                Issue.record("\(entry.character): the dictionary's \(known) is not in \(entry.ids)"); break
            }
            remaining = remaining[remaining.index(after: index)...]
        }
    }
}

// MARK: Laid over the dictionary

private let dictionary = try! CharacterComponents(contentsOf: dictionaryURL)

@Test func overridesChangeOnlyTheirOwnCharactersAndTheRawDictionaryIsLeftAlone() throws {
    let layered = dictionary.applying(CharacterOverrides.all)
    #expect(dictionary.overridden.isEmpty)
    #expect(layered.overridden == Set(CharacterOverrides.all.map(\.character)))
    #expect(layered.recordCount == dictionary.recordCount)
    for scalar in try rawDecompositions().keys {
        #expect(layered.radical(of: scalar) == dictionary.radical(of: scalar), "radical of \(scalar)")
        if layered.overridden.contains(scalar) {
            #expect(layered.parts(for: scalar) != dictionary.parts(for: scalar), "\(scalar) was not changed")
        } else {
            #expect(layered.parts(for: scalar) == dictionary.parts(for: scalar), "\(scalar) changed without an override")
        }
    }
}

/// The owner's screenshot: 要有 showed 有 as a bare ？ beside 月.
@Test func 有ShowsTheLeftHandPartAndTheMoonNotAGap() throws {
    #expect(dictionary.parts(for: scalar("有"))?.isPartial == true)
    let breakdown = dictionary.applying(CharacterOverrides.all).breakdown(of: han("有"))
    guard case .components(let chips) = breakdown.content else { Issue.record("no chips"); return }
    #expect(chips.map(\.part) == [.component(Unicode.Scalar(0x20087)!), .component(scalar("月"))])
    #expect(chips.allSatisfy { $0.isTappable })
    #expect(chips.map(\.label) == ["\u{20087}", "月 · radical"])
    #expect(breakdown.notes.isEmpty)
    for (character, ids) in [("友", "⿸𠂇又"), ("右", "⿸𠂇口"), ("布", "⿸𠂇巾")] {
        let parts = dictionary.applying(CharacterOverrides.all).parts(for: scalar(character))
        #expect(parts?.structure == ids, "\(character)")
        #expect(parts?.isPartial == false)
    }
}

@Test func aCharacterWithNoOverrideKeepsItsUnknownPartAndTheNewNote() {
    let layered = dictionary.applying(CharacterOverrides.all)
    // 水 is ⿻亅？ in the dictionary, and no override covers it.
    let breakdown = layered.breakdown(of: han("水"))
    guard case .components(let chips) = breakdown.content else { Issue.record("no chips"); return }
    #expect(chips.map(\.label) == ["亅", "？"])
    #expect(chips.map(\.isTappable) == [true, false])
    #expect(breakdown.notes.map(\.text) == ["Dictionary radical: 水", "Some parts are not in the dictionary's data."])
    #expect(ComponentsText.unknownPartAlert == "This part is not in the dictionary's data, so there is nothing more to show.")
}

@Test func charactersWithNoUsablePartsKeepTheirExistingMessages() {
    let layered = dictionary.applying(CharacterOverrides.all)
    // 面 is ⿱？？ and 人 is a bare ？: neither is overridden.
    #expect(layered.breakdown(of: han("面")).content.message == "Component breakdown unavailable.")
    #expect(layered.breakdown(of: han("人")).content.message == "Components unavailable in this dataset.")
}

@Test func theDictionaryWinsOnceItHasThePartAndABadOrMissingOverrideIsIgnored() throws {
    let source = """
        {"character":"有","radical":"月","decomposition":"⿸𠂇月"}
        {"character":"友","radical":"又","decomposition":"⿸？又"}
        """
    let index = try CharacterComponents(parsing: Data(source.utf8))
    let layered = index.applying([
        .init(character: scalar("有"), ids: "⿸厂月"),  // dictionary already complete: ignored
        .init(character: scalar("友"), ids: "⿸？又"),  // still unknown: not an override
        .init(character: scalar("布"), ids: "⿸𠂇巾"),  // no record: ignored
    ])
    #expect(layered.overridden.isEmpty)
    #expect(layered.parts(for: scalar("有"))?.structure == "⿸𠂇月")
    #expect(layered.parts(for: scalar("友"))?.isPartial == true)
    #expect(layered.parts(for: scalar("布")) == nil)
}

@Test func theStoreLaysTheOverridesOverTheFileItReads() async throws {
    let store = CharacterComponentsStore(url: dictionaryURL)
    let components = try await store.components()
    #expect(components.parts(for: scalar("有"))?.structure == "⿸𠂇月")
    let plain = try await CharacterComponentsStore(url: dictionaryURL, overrides: []).components()
    #expect(plain.parts(for: scalar("有"))?.isPartial == true)
}

// MARK: Drawing the parts

private var pingFang: CTFont { CTFontCreateWithName("PingFangSC-Regular" as CFString, 18, nil) }
private var hostHasPingFang: Bool { (CTFontCopyPostScriptName(pingFang) as String) == "PingFangSC-Regular" }

/// A chip must never be an empty box and should not be a code point for a part this table
/// chose: every part an override introduces is drawn by the system CJK font.
@Test(.enabled(if: hostHasPingFang, "needs PingFang SC, the system CJK font"))
func everyPartAnOverrideIntroducesCanBeDrawn() {
    var parts = Set<Unicode.Scalar>()
    for entry in CharacterOverrides.all { parts.formUnion(leaves(of: entry.ids)) }
    #expect(parts.contains(Unicode.Scalar(0x20087)!))
    for part in parts.sorted(by: { $0.value < $1.value }) {
        #expect(GlyphCoverage.canDraw(part, in: pingFang), "U+\(String(part.value, radix: 16, uppercase: true)) \(part)")
    }
}

/// 𠂇 is U+20087, above U+FFFF. A font without it (Helvetica here, like a bundled Noto subset)
/// falls back to the system CJK font; the chip shows the part, not its code point.
@Test(.enabled(if: hostHasPingFang, "needs PingFang SC, the system CJK font"))
func theLeftHandPartIsDrawnThroughFontFallback() {
    let leftHand = Unicode.Scalar(0x20087)!
    let helvetica = CTFontCreateWithName("Helvetica" as CFString, 18, nil)
    #expect(GlyphCoverage.canDraw(leftHand, in: pingFang))
    #expect(GlyphCoverage.canDraw(leftHand, in: helvetica))
    #expect(GlyphCoverage.display(leftHand, in: helvetica) == "\u{20087}")
}

/// Where no font has the part, the chip says its code point, never an empty box.
@Test func aPartNoFontHasShowsItsCodePoint() {
    let unassigned = Unicode.Scalar(0x2FFFD)!
    let helvetica = CTFontCreateWithName("Helvetica" as CFString, 18, nil)
    #expect(GlyphCoverage.display(unassigned, in: helvetica) == "U+2FFFD")
}
