import AIKit
import Foundation
import Testing
@testable import AIKit

// Fixtures/dart-ai-parsers-truth.json is ground truth from the Dart implementation, not from
// Swift: 160 hand-written AI answers (Explain, Examples, Sentence breakdown, Translate) run
// through the real functions in lib/services, plus the inline bold rule from the panel. The
// strings are compared code unit for code unit, because Swift's String equality would treat
// canonically equivalent text as equal and Dart's would not.

struct Fixture: Decodable {
    var tables: Tables
    var labeled: [LabeledCase]
    var breakdown: [BreakdownCase]
    var examples: [ExampleCase]
    var inline: [InlineCase]

    struct Tables: Decodable {
        var trimWhitespace: [UInt16]
        var regexWhitespace: [UInt16]
        var dotExcluded: [UInt16]
        var caseInsensitive: [CaseClass]
    }

    /// A UTF-16 unit and the other units Dart's case-insensitive RegExp equates with it.
    struct CaseClass: Decodable {
        var unit: UInt16
        var others: [UInt16]
        init(from decoder: any Decoder) throws {
            var container = try decoder.unkeyedContainer()
            unit = try container.decode(UInt16.self)
            others = try container.decode([UInt16].self)
        }
    }
}

/// Plain text, or `[[string, count], ...]` parts repeated and joined, to keep the file small.
struct CaseText: Decodable, Sendable {
    let value: String
    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let string = try? container.decode(String.self) {
            value = string
        } else {
            var parts = try decoder.unkeyedContainer()
            var result = ""
            while !parts.isAtEnd {
                var pair = try parts.nestedUnkeyedContainer()
                let text = try pair.decode(String.self)
                result += String(repeating: text, count: try pair.decode(Int.self))
            }
            value = result
        }
    }
}

struct LabeledCase: Decodable, Sendable, CustomTestStringConvertible {
    var id: String
    var labels: [String]
    var text: CaseText
    var expected: [Entry]
    struct Entry: Decodable, Sendable { var label: String; var text: String }
    var testDescription: String { id }
}

struct BreakdownCase: Decodable, Sendable, CustomTestStringConvertible {
    var id: String
    var text: CaseText
    var expected: [Entry]
    struct Entry: Decodable, Sendable { var segment: String; var meaning: String; var explanation: String }
    var testDescription: String { id }
}

struct ExampleCase: Decodable, Sendable, CustomTestStringConvertible {
    var id: String
    var text: CaseText
    var selectedWord: String?
    var expected: [Entry]
    struct Entry: Decodable, Sendable { var source: String; var english: String }
    var testDescription: String { id }
}

struct InlineCase: Decodable, Sendable, CustomTestStringConvertible {
    var id: String
    var text: CaseText
    var expected: [Entry]
    struct Entry: Decodable, Sendable { var text: String; var bold: Bool }
    var testDescription: String { id }
}

let fixture: Fixture = {
    let url = Bundle.module.url(forResource: "dart-ai-parsers-truth", withExtension: "json", subdirectory: "Fixtures")!
    return try! JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
}()

private func units(_ rows: [[String]]) -> [[[UInt16]]] { rows.map { $0.map { Array($0.utf16) } } }

private func expectSame(_ actual: [[String]], _ expected: [[String]], _ id: String) {
    #expect(units(actual) == units(expected), "\(id): got \(actual), Dart gave \(expected)")
}

@Test func theFixtureHoldsAtLeastSixtyRealisticAnswers() {
    let total = fixture.labeled.count + fixture.breakdown.count + fixture.examples.count + fixture.inline.count
    #expect(total >= 60)
}

@Test(arguments: fixture.labeled)
func labeledSectionsMatchDart(_ test: LabeledCase) {
    let actual = LabeledSections.parse(test.text.value, labels: test.labels)
    expectSame(actual.map { [$0.label, $0.text] }, test.expected.map { [$0.label, $0.text] }, test.id)
}

@Test(arguments: fixture.breakdown)
func sentenceBreakdownMatchesDart(_ test: BreakdownCase) {
    let actual = SentenceBreakdown.parse(test.text.value)
    expectSame(
        actual.map { [$0.segment, $0.meaning, $0.explanation] },
        test.expected.map { [$0.segment, $0.meaning, $0.explanation] },
        test.id
    )
}

@Test(arguments: fixture.examples)
func exampleSentencesMatchDart(_ test: ExampleCase) {
    let actual = ExampleSentences.parse(test.text.value, selectedWord: test.selectedWord)
    expectSame(actual.map { [$0.source, $0.english] }, test.expected.map { [$0.source, $0.english] }, test.id)
}

@Test(arguments: fixture.inline)
func inlineBoldSegmentsMatchDart(_ test: InlineCase) {
    let actual = InlineMarkup.segments(in: test.text.value)
    expectSame(
        actual.map { [$0.text, $0.style == .bold ? "bold" : "plain"] },
        test.expected.map { [$0.text, $0.bold ? "bold" : "plain"] },
        test.id
    )
}

// MARK: The character classes the scanners rely on

private func swiftSet(_ predicate: (UInt16) -> Bool) -> [UInt16] {
    (0...UInt16.max).filter(predicate)
}

@Test func whitespaceAndLineTerminatorTablesMatchDart() {
    #expect(swiftSet(Dart.isTrimWhitespace) == fixture.tables.trimWhitespace)
    #expect(swiftSet(Dart.isRegexWhitespace) == fixture.tables.regexWhitespace)
    #expect(swiftSet(Dart.isLineTerminator) == fixture.tables.dotExcluded)
}

/// Dart's case-insensitive RegExp equates two units exactly when they canonicalise alike. Every
/// BMP unit that has a partner in Dart's table has the same partners here, and no other unit does.
@Test func caseInsensitiveMatchingMatchesDart() {
    var groups: [UInt16: [UInt16]] = [:]
    for unit in UInt16.min...UInt16.max where !(0xD800...0xDFFF).contains(unit) {
        groups[Dart.canonicalized(unit), default: []].append(unit)
    }
    var swiftPartners: [UInt16: [UInt16]] = [:]
    for group in groups.values where group.count > 1 {
        for unit in group { swiftPartners[unit] = group.filter { $0 != unit } }
    }
    let dartPartners = Dictionary(uniqueKeysWithValues: fixture.tables.caseInsensitive.map { ($0.unit, $0.others) })
    #expect(Set(swiftPartners.keys) == Set(dartPartners.keys))
    for (unit, others) in dartPartners {
        #expect(swiftPartners[unit] == others, "unit \(unit)")
    }
}
