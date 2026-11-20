import Foundation
import Testing
@testable import AIKit

// The shapes an on-device model gives for Examples when it does not follow the format. The
// answers below are written for the tests: plausible shapes, not recorded model output.
// `ExampleSentences.parse` stays an exact port of Flutter's parser (the Dart fixtures in
// `DartParityTests`); only `parseTolerant`, which the app uses, reads these.

private func pairs(_ text: String, word: String? = nil) -> [[String]] {
    ExampleSentences.parseTolerant(text, selectedWord: word).map { [$0.source, $0.english] }
}

private let godPairs = [["神爱世人。", "God loves the world."], ["我相信神。", "I believe in God."], ["神在天上。", "God is in heaven."]]

@Test func tolerantParsingKeepsTheStrictResultWhenTheFormatIsFollowed() {
    let text = "Source: 神爱世人。\nEnglish: God loves the world.\n\nSource: 我相信神。\nEnglish: I believe in God.\n\nSource: 神在天上。\nEnglish: God is in heaven."
    #expect(pairs(text, word: "神") == godPairs)
    #expect(ExampleSentences.parse(text, selectedWord: "神").map { [$0.source, $0.english] } == godPairs)
}

@Test func numberedLabeledLinesAreRead() {
    let text = "1. Source: 神爱世人。\n   English: God loves the world.\n2. Source: 我相信神。\n   English: I believe in God.\n3) Source: 神在天上。\n   English: God is in heaven."
    #expect(pairs(text, word: "神") == godPairs)
    // The port of Flutter's parser still reads none of it.
    #expect(ExampleSentences.parse(text, selectedWord: "神").isEmpty)
}

@Test func markdownBoldLabelsAndBulletsAreRead() {
    let text = "- **Source:** 神爱世人。\n- **English:** God loves the world.\n\n* **Source**: 我相信神。\n* **English**: I believe in God.\n"
    #expect(pairs(text) == Array(godPairs.prefix(2)))
}

@Test func labelsInAnyCaseWithAFullwidthColonOrAParentheticalAreRead() {
    let text = "SOURCE：神爱世人。\nenglish：God loves the world.\nSource (Chinese): 我相信神。\nEnglish (translation): I believe in God."
    #expect(pairs(text) == Array(godPairs.prefix(2)))
}

@Test func otherNamesForTheTwoLinesAreRead() {
    let text = "Chinese: 神爱世人。\nTranslation: God loves the world.\n中文：我相信神。\n英文：I believe in God."
    #expect(pairs(text) == Array(godPairs.prefix(2)))
}

@Test func bothLabelsOnOneLineAreRead() {
    let text = "Source: 神爱世人。 English: God loves the world.\nSource: 我相信神。 - English: I believe in God."
    #expect(pairs(text) == Array(godPairs.prefix(2)))
}

@Test func aSentenceAndItsTranslationOnOneLineAreRead() {
    let text = "神爱世人。(God loves the world.)\n我相信神。 - I believe in God.\n神在天上。 God is in heaven."
    #expect(pairs(text, word: "神") == godPairs)
    let numbered = "1. 神爱世人。（God loves the world.）\n2. 我相信神。 — I believe in God."
    #expect(pairs(numbered) == Array(godPairs.prefix(2)))
}

@Test func lineBreaksBetweenUnlabeledPairsAndAPreambleAreRead() {
    let text = """
    Here are three example sentences using 神:

    1. 神爱世人。
       God loves the world.

    2. 我相信神。
       I believe in God.

    3. 神在天上。
       (God is in heaven.)

    Let me know if you would like more examples!
    """
    #expect(pairs(text, word: "神") == godPairs)
}

@Test func headingsAndPinyinLinesBetweenThePairAreSkipped() {
    let text = "Example 1:\n神爱世人。\nShén ài shìrén.\nGod loves the world.\nExample 2: 我相信神。\nI believe in God."
    #expect(pairs(text) == Array(godPairs.prefix(2)))
    // A pinyin line is not mistaken for the translation, with or without a label.
    #expect(pairs("神爱世人。\nshén ài shìrén。\nGod loves the world.") == [godPairs[0]])
}

@Test func quotesAroundASentenceAreDropped() {
    #expect(pairs("Source: “神爱世人。”\nEnglish: \"God loves the world.\"") == [godPairs[0]])
}

@Test func aTranslationThatStartsLikeAHeadingIsStillATranslation() {
    #expect(pairs("1. 这是房子。\n   Here is the house.\n2. 例子很好。\n   Example sentences are good.") == [
        ["这是房子。", "Here is the house."], ["例子很好。", "Example sentences are good."],
    ])
}

/// What does not count as an example under Flutter's rules does not count here.
@Test func theSameRulesStillApply() {
    // Capped at three, no repeated source, nothing for the bare word.
    let many = (1...5).map { "\($0). 神爱人\($0)。\n   God loves \($0)." }.joined(separator: "\n")
    #expect(pairs(many).count == 3)
    #expect(pairs("1. 你好。\n   Hello.\n2. 你好。\n   Hi.").count == 1)
    #expect(pairs("1. 神\n   God\n2. 神。\n   God.", word: "神").isEmpty)
    #expect(pairs("Chinese: 神。\nTranslation: God.", word: "神").isEmpty)
}

@Test func answersWithNoExampleStayEmpty() {
    let none = [
        "", "   \n\n", "No examples available.", "Sorry, I can't help with that.",
        "I'm unable to write example sentences for this word.",
        "English: Orphan\nSource: 你好。", "Source: \nEnglish: Hello.", "Source: 你好。", "English: Hello.",
        "你好。", "Hello.\n你好。",
        "Here are three examples:\n", "1. Hello.\n2. Goodbye.",
    ]
    for text in none {
        #expect(ExampleSentences.parseTolerant(text, selectedWord: "神").isEmpty, "\(text.debugDescription)")
    }
}

/// Everything the Dart fixtures expect, tolerant parsing gives too, except for the answers
/// that are about the label format itself: it reads those on purpose.
@Test func theDartFixturesGiveTheSameResultsExceptForTheLabelFormat() {
    // The first four are read on purpose; the last drops the asterisks Flutter would show.
    let deliberate: Set<String> = ["numbered-lines", "lowercase-labels-ignored", "english-label-full-width-colon", "whole-line-no-newlines", "bold-in-values"]
    var different: Set<String> = []
    for test in fixture.examples {
        let strict = ExampleSentences.parse(test.text.value, selectedWord: test.selectedWord).map { [$0.source, $0.english] }
        let tolerant = ExampleSentences.parseTolerant(test.text.value, selectedWord: test.selectedWord).map { [$0.source, $0.english] }
        if strict != tolerant { different.insert(test.id) }
        // Never fewer pairs than the port of Flutter's parser finds.
        #expect(tolerant.count >= strict.count, "\(test.id)")
    }
    #expect(different.isSubset(of: deliberate), "\(different.subtracting(deliberate))")
}
