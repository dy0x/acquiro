@testable import ComponentsKit
import Foundation
import Synchronization
import Testing

private let swiftRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
private let assets = swiftRoot.deletingLastPathComponent().appendingPathComponent("assets/data")
private let dictionaryURL = assets.appendingPathComponent("character_components/dictionary.txt")

/// The pinned file, parsed once for the tests that read real data.
private let data = try! CharacterComponents(contentsOf: dictionaryURL)

private func scalar(_ string: String) -> Unicode.Scalar {
    precondition(string.unicodeScalars.count == 1, string)
    return string.unicodeScalars.first!
}

private func han(_ string: String) -> HanCharacter { HanCharacter(scalar(string))! }

// MARK: Ported from test/character_components_test.dart

@Test func selectionUsesScalarsPreservesOrderAndRepeatedCharacters() {
    #expect(HanCharacter.selected(in: "神，𠀀神A").map(\.text) == ["神", "𠀀", "神"])
}

@Test func validatesNestedTernaryAndPartialTreesWithoutInventingParts() throws {
    func parts(_ ids: String) -> CharacterParts? { CharacterParts(radical: scalar("木"), ids: ids) }
    #expect(try #require(parts("⿰木⿱日月")).parts.map(\.text) == ["木", "日", "月"])
    #expect(try #require(parts("⿲木木木")).parts.count == 3)
    #expect(try #require(parts("⿰木？")).isPartial)
    #expect(try #require(parts("⿰木𠀀")).parts.last == .component(scalar("𠀀")))
    for ids in ["", "？", "⿰木", "⿰木木木", "&CDP;", "⿼木木"] {
        #expect(parts(ids) == nil, "\(ids)")
    }
}

@Test func pinnedRealDataDistinguishesVariantsAndMissingRecords() throws {
    func parts(_ character: String) -> [String]? { data.parts(for: scalar(character))?.parts.map(\.text) }
    #expect(parts("神") == ["礻", "申"])
    #expect(parts("语") == ["讠", "吾"])
    #expect(parts("語") == ["言", "吾"])
    #expect(parts("𠀀") == nil)
    #expect(parts("人") == nil)
    #expect(data.radical(of: scalar("人")) == scalar("人"))
}

@Test func unknownOnlyDecompositionIsUnavailableButKeepsTheRadical() {
    let breakdown = data.breakdown(of: han("面"))
    #expect(breakdown.content == .breakdownUnavailable)
    #expect(breakdown.content.message == "Component breakdown unavailable.")
    #expect(breakdown.notes.map(\.text) == ["Dictionary radical: 面"])
}

@Test func selectedWordShowsRadicalMarkAndUnavailableCharacter() throws {
    let breakdowns = data.breakdowns(forSelection: "神𠀀")
    #expect(breakdowns.map(\.character.text) == ["神", "𠀀"])

    guard case .components(let chips) = breakdowns[0].content else { Issue.record("神 has no chips"); return }
    #expect(chips.map(\.label) == ["礻 · radical", "申"])
    #expect(chips.allSatisfy { $0.isTappable })
    #expect(breakdowns[0].notes.isEmpty)
    #expect(ComponentsText.componentAlertMessage(meaning: "x").hasPrefix("Standalone dictionary entry."))

    #expect(breakdowns[1].content == .unavailable)
    #expect(breakdowns[1].content.message == "Components unavailable in this dataset.")
    #expect(breakdowns[1].notes.isEmpty)
}

// MARK: Beyond the Flutter tests

@Test func partialAndRadicalOutsideThePartsGetTheirNotesInFlutterOrder() throws {
    // ⿰木？ with radical 水: a known part, an unknown part, and a radical that is not a part.
    let parts = try #require(CharacterParts(radical: scalar("水"), ids: "⿰木？"))
    let source = Data(#"{"character":"测","radical":"水","decomposition":"⿰木？"}"#.utf8)
    let index = try CharacterComponents(parsing: source)
    #expect(index.parts(for: scalar("测")) == parts)
    let breakdown = index.breakdown(of: han("测"))
    #expect(breakdown.notes == [.dictionaryRadical(scalar("水")), .someComponentsUnknown])
    guard case .components(let chips) = breakdown.content else { Issue.record("no chips"); return }
    #expect(chips.map(\.label) == ["木", "？"])
    #expect(chips.map(\.isTappable) == [true, false])
}

@Test func aStructureThatIsTheCharacterItselfSaysNoSmallerPartsExist() throws {
    let index = try CharacterComponents(parsing: Data(#"{"character":"一","radical":"一","decomposition":"一"}"#.utf8))
    let breakdown = index.breakdown(of: han("一"))
    #expect(breakdown.notes == [.noSmallerParts])
    guard case .components(let chips) = breakdown.content else { Issue.record("no chips"); return }
    #expect(chips.map(\.label) == ["一 · radical"])
}

@Test func nestingBeyondThirtyTwoLevelsIsRejected() {
    func nested(_ levels: Int) -> String { String(repeating: "⿰木", count: levels) + "木" }
    #expect(CharacterParts(radical: scalar("木"), ids: nested(32)) != nil)
    #expect(CharacterParts(radical: scalar("木"), ids: nested(33)) == nil)
}

@Test func compatibilityIdeographsStayDistinctFromTheirUnifiedTwins() throws {
    // U+F900 is canonically equivalent to U+8C48, so Swift's String == would merge them.
    let source = """
        {"character":"\u{F900}","radical":"豆","decomposition":"⿰豆？"}
        {"character":"\u{8C48}","radical":"豆","decomposition":"⿱豆豆"}
        """
    let index = try CharacterComponents(parsing: Data(source.utf8))
    #expect(index.recordCount == 2)
    #expect(index.parts(for: Unicode.Scalar(0xF900)!)?.isPartial == true)
    #expect(index.parts(for: Unicode.Scalar(0x8C48)!)?.isPartial == false)
}

@Test func aStructureNamingTheCompatibilityTwinIsNotTheCharacterItself() throws {
    // 豈 U+F900 described as its canonical twin U+8C48: Dart sees two different strings,
    // so the source did supply a part, and no "No smaller parts" note may appear.
    let twin = #"{"character":"\#u{F900}","radical":"豆","decomposition":"\#u{8C48}"}"#
    let itself = #"{"character":"\#u{F900}","radical":"豆","decomposition":"\#u{F900}"}"#
    let character = HanCharacter(Unicode.Scalar(0xF900)!)!
    let different = try CharacterComponents(parsing: Data(twin.utf8)).breakdown(of: character)
    #expect(different.notes == [.dictionaryRadical(scalar("豆"))])
    let same = try CharacterComponents(parsing: Data(itself.utf8)).breakdown(of: character)
    #expect(same.notes == [.dictionaryRadical(scalar("豆")), .noSmallerParts])
}

@Test func parsingToleratesBlankLinesAndAnyLineEndingButRejectsABadLine() throws {
    let a = #"{"character":"木","radical":"木","decomposition":"？"}"#
    let b = #"{"character":"林","radical":"木","decomposition":"⿰木木"}"#
    let mixed = try CharacterComponents(parsing: Data("\(a)\r\n\r\n  \n\(b)\r".utf8))
    #expect(mixed.recordCount == 2)
    #expect(mixed.parts(for: scalar("林"))?.parts.count == 2)
    // The later record for a character wins, as in Flutter's map.
    let again = try CharacterComponents(parsing: Data("\(b)\n\(a)\n\(a.replacingOccurrences(of: "？", with: "⿰木木"))".utf8))
    #expect(again.parts(for: scalar("木"))?.parts.count == 2)

    #expect(throws: CharacterComponents.LoadError(line: 2)) {
        try CharacterComponents(parsing: Data("\(a)\n{not json}\n\(b)".utf8))
    }
    // The reported line is the real one: blank lines and CRLF breaks count once each.
    #expect(throws: CharacterComponents.LoadError(line: 5)) {
        try CharacterComponents(parsing: Data("\(a)\r\n\r\n  \n\(b)\r\n{bad}\r\n".utf8))
    }
    // A character that is not one scalar cannot be a key.
    #expect(throws: CharacterComponents.LoadError(line: 1)) {
        try CharacterComponents(parsing: Data(#"{"character":"木木","radical":"木","decomposition":"？"}"#.utf8))
    }
}

@Test func storeReadsItsFileAndRetriesAfterAMissingOne() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("dictionary.txt")
    let store = CharacterComponentsStore(url: url)

    await #expect(throws: CharacterComponents.LoadError(line: nil)) { try await store.components() }
    try Data(#"{"character":"木","radical":"木","decomposition":"？"}"#.utf8).write(to: url)
    #expect(try await store.components().recordCount == 1)
}

@Test func storeRunsTheLoadOnceForConcurrentAndLaterCallersAndAgainOnlyAfterAFailure() async throws {
    let loads = Mutex(0)
    let failFirst = Mutex(true)
    let store = CharacterComponentsStore {
        loads.withLock { $0 += 1 }
        if failFirst.withLock({ let was = $0; $0 = false; return was }) { throw CharacterComponents.LoadError(line: nil) }
        return try CharacterComponents(parsing: Data(#"{"character":"木","radical":"木","decomposition":"？"}"#.utf8))
    }

    await #expect(throws: CharacterComponents.LoadError(line: nil)) { try await store.components() }
    #expect(loads.withLock { $0 } == 1)

    try await withThrowingTaskGroup(of: Void.self) { group in
        for _ in 0..<8 { group.addTask { _ = try await store.components() } }
        try await group.waitForAll()
    }
    _ = try await store.components()
    // One failed load, then one successful load shared by nine callers.
    #expect(loads.withLock { $0 } == 2)
}

// MARK: Against the Dart implementation

/// Fixtures/dart-components-truth.json is ground truth from the Dart implementation, not
/// from Swift. It was produced on 2026-11-21 by a throwaway `flutter test` file (not
/// committed) that imported lib/services/character_components.dart as of commit
/// eac78f5c18bf0264b577023a9e1454810d0e2a51 (the last commit to touch it and to
/// dictionary.txt and CUVS.txt) and read the same two data files. It wrote:
///
/// - `recordCount`, `recordsWithParts`: the number of records, and how many Dart's
///   `CharacterParts.parse` accepted.
/// - `digest`: FNV-1a 64 (offset 0xcbf29ce484222325, prime 0x100000001b3, wrapping) over the
///   UTF-8 of one line per record in scalar order,
///   `hex(character)|hex(radical)|-` when `lookup` is null, otherwise
///   `hex(character)|hex(radical)|hex(structure)|hex(part);hex(part);...|partial`, each line
///   ending in `\n`. `hex` is the lowercase code points joined by `,`. Dart printed the 64-bit
///   value signed; the fixture stores it as unsigned.
/// - `cuv`: the distinct `isHan` runes of CUVS.txt and how many `radical()` has no record for.
/// - `sample`: `lookup` and `radical` for every 12th distinct CUVS character (sorted by
///   code point), plus the first 6 absent, first 6 unknown-only, first 12 partial and first 6
///   no-parts characters, plus ⺀ ⼀ 人 𠀀 豈 (U+F900) 豈 (U+8C48) A ？.
/// - `selections`: `selectedHan` for ten strings (supplementary planes, block edges,
///   compatibility ideographs, Latin, empty).
private struct DartTruth: Decodable {
    struct Parts: Decodable { let radical: String; let structure: String; let parts: [String]; let partial: Bool }
    struct Row: Decodable { let c: String; let radical: String?; let parts: Parts? }
    struct Selection: Decodable { let text: String; let han: [String] }
    struct CUV: Decodable { let distinct: Int; let absent: Int }
    let recordCount: Int
    let recordsWithParts: Int
    let digest: String
    let cuv: CUV
    let selections: [Selection]
    let sample: [Row]
}

private func dartTruth() throws -> DartTruth {
    let url = try #require(Bundle.module.url(forResource: "dart-components-truth", withExtension: "json", subdirectory: "Fixtures"))
    return try JSONDecoder().decode(DartTruth.self, from: Data(contentsOf: url))
}

/// The raw `character`, `radical` and `decomposition` of every line, for checks that
/// need what the public API hides.
private func rawRecords() throws -> [(character: Unicode.Scalar, radical: Unicode.Scalar, decomposition: String)] {
    try Data(contentsOf: dictionaryURL).split(separator: 0x0A).map { line in
        let object = try #require(try JSONSerialization.jsonObject(with: line) as? [String: Any])
        return (scalar(object["character"] as! String), scalar(object["radical"] as! String), object["decomposition"] as! String)
    }
}

@Test func matchesDartForASampleOfCharactersAndSelections() throws {
    let truth = try dartTruth()
    #expect(truth.sample.count >= 200)
    for row in truth.sample {
        let character = scalar(row.c)
        #expect(data.radical(of: character).map(String.init) == row.radical, "radical of \(row.c)")
        let parts = data.parts(for: character)
        #expect(parts != nil || row.parts == nil, "\(row.c) has parts in Swift only")
        guard let expected = row.parts else { #expect(parts == nil, "\(row.c)"); continue }
        #expect(parts.map { String($0.radical) } == expected.radical, "\(row.c)")
        #expect(parts?.structure == expected.structure, "\(row.c)")
        #expect(parts?.parts.map(\.text) == expected.parts, "\(row.c)")
        #expect(parts?.isPartial == expected.partial, "\(row.c)")
    }
    for selection in truth.selections {
        #expect(HanCharacter.selected(in: selection.text).map(\.text) == selection.han, "\(selection.text)")
    }
}

@Test func everyRecordMatchesDartThroughOneDigest() throws {
    let truth = try dartTruth()
    #expect(data.recordCount == truth.recordCount)
    func hex(_ string: String) -> String { string.unicodeScalars.map { String($0.value, radix: 16) }.joined(separator: ",") }
    var hash: UInt64 = 0xcbf29ce484222325
    var withParts = 0
    for record in try rawRecords().sorted(by: { $0.character.value < $1.character.value }) {
        let parts = data.parts(for: record.character)
        if parts != nil { withParts += 1 }
        let tail = parts.map { "\(hex($0.structure))|\($0.parts.map { hex($0.text) }.joined(separator: ";"))|\($0.isPartial)" } ?? "-"
        let line = "\(hex(String(record.character)))|\(hex(String(data.radical(of: record.character)!)))|\(tail)\n"
        for byte in line.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100000001b3 }
    }
    #expect(withParts == truth.recordsWithParts)
    #expect(String(hash, radix: 16) == truth.digest)
}

// MARK: Coverage of the bundled Bible

/// Measured on 2026-11-21 over every Han scalar in CUVS.txt. docs/character-components-prototype.md
/// reports 3,058 distinct, 17 absent and 203 with an unknown marker for U+3400 to U+9FFF; the
/// 3,059th character and 18th absence sit outside that range (see the second expectation).
@Test func chineseBibleCoverageIsMeasuredNotRemembered() throws {
    let text = try String(contentsOf: assets.appendingPathComponent("CUVS.txt"), encoding: .utf8)
    let distinct = Set(HanCharacter.selected(in: text))
    let raw = Dictionary(uniqueKeysWithValues: try rawRecords().map { ($0.character, $0.decomposition) })

    let absent = distinct.filter { data.radical(of: $0.scalar) == nil }
    let withUnknownMarker = distinct.filter { raw[$0.scalar]?.contains(Part.unknownText) == true }
    let withoutParts = distinct.filter { data.radical(of: $0.scalar) != nil && data.parts(for: $0.scalar) == nil }

    let truth = try dartTruth()
    #expect(distinct.count == truth.cuv.distinct)
    #expect(absent.count == truth.cuv.absent)
    #expect(distinct.count == 3_059)
    #expect(absent.count == 18)
    #expect(withUnknownMarker.count == 203)
    // Every record Swift rejects is a bare ？: the parser drops nothing else the Bible uses.
    #expect(withoutParts.count == 25)
    #expect(withoutParts.allSatisfy { raw[$0.scalar] == Part.unknownText })

    let inPrototypeRange = distinct.filter { (0x3400...0x9FFF).contains($0.scalar.value) }
    #expect(inPrototypeRange.count == 3_058)
    #expect(absent.filter { (0x3400...0x9FFF).contains($0.scalar.value) }.count == 17)
}
