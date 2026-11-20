import AIKit
import Testing

// The eight Flutter tests for these parsers, one for one, with the same inputs and expectations.
// test/labeled_ai_sections_test.dart, sentence_breakdown_test.dart, example_sentences_test.dart.

private func pairs(_ sections: [LabeledSection]) -> [[String]] { sections.map { [$0.label, $0.text] } }

@Test func labeledSectionsHandleInlineLabelsBracketsAndEchoedInput() {
    let result = LabeledSections.parse(
        "Meaning: [place]\nGrammar: [relative pronoun]\nContext: [location]\n\nData: \"passage\"",
        labels: ["Meaning", "Grammar", "Context"]
    )
    #expect(pairs(result) == [["Meaning", "place"], ["Grammar", "relative pronoun"], ["Context", "location"]])
}

@Test func breakdownParsesTheInlineLabelsShownOnIPhone() throws {
    let items = SentenceBreakdown.parse(
        "Phrase: 长老和审判官就要出去; Meaning: The elders leave; Grammar: A clause."
    )
    let item = try #require(items.first)
    #expect(items.count == 1)
    #expect(item.segment == "长老和审判官就要出去")
    #expect(item.meaning == "The elders leave")
    #expect(item.explanation == "A clause.")
}

@Test func breakdownInlineAppleLabelsKeepMeaningsWithTheirOwnPhrases() throws {
    let items = SentenceBreakdown.parse("""
    Sentence breakdown:

    [source phrase] "于是地发生了青草"
    Meaning: "The earth brought forth grass."
    Explanation: "Describes what grew."

    [source phrase] "神看着是好的"
    Meaning: "God saw that it was good."
    Explanation: "Describes God's judgment."

    """)
    #expect(items.count == 2)
    #expect(items.first?.segment == "于是地发生了青草")
    #expect(items.first?.meaning == "The earth brought forth grass.")
    #expect(items.last?.meaning == "God saw that it was good.")
}

@Test func breakdownStandaloneLabelsAndWrappedNotesStayWithinEachItem() {
    let items = SentenceBreakdown.parse("""
    起初
    Meaning:
    In the beginning
    Explanation:
    Sets the time
    of the action.

    神
    Meaning:
    God
    Explanation:
    The subject.

    """)
    #expect(items.count == 2)
    #expect(items.first?.explanation == "Sets the time of the action.")
    #expect(items.first?.meaning == "In the beginning")
}

@Test func breakdownNewPhraseFormatNeedsNoBlankSeparators() {
    let items = SentenceBreakdown.parse("""
    Phrase: 起初
    Meaning: In the beginning
    Grammar: Sets the time.
    Phrase: 神
    Meaning: God
    Grammar: The subject.

    """)
    #expect(items.count == 2)
    #expect(items.last?.segment == "神")
    #expect(items.last?.explanation == "The subject.")
}

@Test func examplesDoNotPresentRepeatedSingleWordTranslations() {
    let examples = ExampleSentences.parse(
        "Source: 那里\nEnglish: There\nSource: 那里\nEnglish: There",
        selectedWord: "那里"
    )
    #expect(examples.isEmpty)
}

@Test func examplesKeepCompleteBilingualPairsAndCapTheListAtThree() {
    let examples = ExampleSentences.parse("""
    Source: 你好。
    English: Hello.

    Source: 他很好。
    English: He is well.
    Source: 好。
    English: Good.
    Source: 再见。
    English: Goodbye.

    """)
    #expect(examples.count == 3)
    #expect(examples.first?.source == "你好。")
    #expect(examples.first?.english == "Hello.")
}

@Test func examplesIgnoreIncompletePairsAndUnrelatedText() {
    #expect(ExampleSentences.parse("English: Orphan\nSource: 你好。").isEmpty)
    #expect(ExampleSentences.parse("Source: \nEnglish: Hello.").isEmpty)
    #expect(ExampleSentences.parse("No examples available.").isEmpty)
}
