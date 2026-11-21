import AIKit
import Testing

// Edge cases with the answer written out by hand. Each was also run through the Dart code
// (see DartParityTests); these read as the rule being pinned.

private func pairs(_ sections: [LabeledSection]) -> [[String]] { sections.map { [$0.label, $0.text] } }
private let explainLabels = ["Meaning", "Grammar", "Context"]

// MARK: Labeled sections

@Test func labeledSectionsOfNothingAreNothing() {
    #expect(LabeledSections.parse("", labels: explainLabels).isEmpty)
    #expect(LabeledSections.parse(" \n\t\n ", labels: explainLabels).isEmpty)
    #expect(LabeledSections.parse("Meaning", labels: explainLabels).isEmpty)
    #expect(LabeledSections.parse("Word: place", labels: []).isEmpty)
}

@Test func labelsWithNoTextProduceNoSections() {
    #expect(LabeledSections.parse("Meaning:   ", labels: explainLabels).isEmpty)
    #expect(LabeledSections.parse("Meaning:", labels: explainLabels).isEmpty)
    #expect(LabeledSections.parse("Meaning: []\nGrammar: [ ]", labels: explainLabels).isEmpty)
}

/// Flutter's label match ends with `\s*`, which includes the line break. An empty label
/// followed by a newline therefore swallows the next label as its own text. Kept as is.
@Test func anEmptyLabelSwallowsTheNextLabelBecauseTheLineBreakIsConsumed() {
    let result = LabeledSections.parse("Meaning:\nGrammar: a noun\nContext: a location", labels: explainLabels)
    #expect(pairs(result) == [["Meaning", "Grammar: a noun"], ["Context", "a location"]])
}

@Test func aDuplicateLabelKeepsTheFirstPositionAndTheLastValue() {
    let result = LabeledSections.parse(
        "Meaning: first\nGrammar: note\nMeaning: second\nContext: here",
        labels: explainLabels
    )
    #expect(pairs(result) == [["Meaning", "second"], ["Grammar", "note"], ["Context", "here"]])
}

@Test func labelsMatchAnyCaseAndReportTheCallersSpelling() {
    let result = LabeledSections.parse("meaning: a\nGRAMMAR: b\nCoNtExT: c", labels: explainLabels)
    #expect(pairs(result) == [["Meaning", "a"], ["Grammar", "b"], ["Context", "c"]])
}

@Test func markdownBoldAroundALabelMeansItIsNotALabel() {
    #expect(LabeledSections.parse("**Meaning:** a place", labels: explainLabels).isEmpty)
}

@Test func labelsMustStartTheirLine() {
    let result = LabeledSections.parse("Meaning: a Grammar: b Context: c", labels: explainLabels)
    #expect(pairs(result) == [["Meaning", "a Grammar: b Context: c"]])
}

@Test func labeledSectionsAcceptCRLF() {
    let result = LabeledSections.parse("Meaning: a place\r\nGrammar: a noun\r\n", labels: explainLabels)
    #expect(pairs(result) == [["Meaning", "a place"], ["Grammar", "a noun"]])
}

@Test func theDataEchoIsCutAtTheFirstDataLine() {
    let result = LabeledSections.parse(
        "Meaning: a place\nGrammar: a noun\n  DATA  : [the verse]\nSelected: x",
        labels: explainLabels
    )
    #expect(pairs(result) == [["Meaning", "a place"], ["Grammar", "a noun"]])
}

@Test func supplementaryCharactersSurviveLabeledParsing() {
    let result = LabeledSections.parse("Meaning: **𠀀** is rare 𪛟\nGrammar: [𠮷 is a noun]", labels: explainLabels)
    #expect(pairs(result) == [["Meaning", "**𠀀** is rare 𪛟"], ["Grammar", "𠮷 is a noun"]])
}

@Test func aVeryLongAnswerIsParsedInOnePass() throws {
    let body = String(repeating: "word and more words ", count: 5_000)
    let text = "Meaning: \(body)\nGrammar: a noun\nContext: " + String(repeating: "x", count: 100_000)
        + String(repeating: "\n", count: 100_000) + "Data: echoed"
    let result = LabeledSections.parse(text, labels: explainLabels)
    #expect(result.map(\.label) == ["Meaning", "Grammar", "Context"])
    #expect(result[0].text == body.trimmingCharacters(in: .whitespaces))
    #expect(result[2].text.utf16.count == 100_000)
}

@Test func aLabeledSectionExposesItsBoldSegments() {
    let section = LabeledSection(label: "Meaning", text: "**起初** means beginning")
    #expect(section.segments == [InlineSegment("起初", style: .bold), InlineSegment(" means beginning", style: .plain)])
}

// MARK: Sentence breakdown

@Test func breakdownOfNothingIsNothing() {
    #expect(SentenceBreakdown.parse("").isEmpty)
    #expect(SentenceBreakdown.parse("Sentence breakdown:").isEmpty)
    #expect(SentenceBreakdown.parse("Phrase:\nMeaning:\nGrammar:").isEmpty)
    #expect(SentenceBreakdown.parse("A verse about the beginning.").isEmpty)
}

@Test func breakdownDropsItemsWithoutAMeaning() {
    let items = SentenceBreakdown.parse("Phrase: 起初\nGrammar: Sets the time.\nPhrase: 神\nMeaning: God")
    #expect(items == [SentenceBreakdownItem(segment: "神", meaning: "God", explanation: "")])
}

@Test func breakdownAcceptsCRLFWithAndWithoutBlankSeparators() {
    let labeled = SentenceBreakdown.parse("Phrase: 起初\r\nMeaning: In the beginning\r\nGrammar: Sets the time.\r\n\r\nPhrase: 神\r\nMeaning: God\r\n")
    #expect(labeled.map(\.segment) == ["起初", "神"])
    #expect(labeled.map(\.explanation) == ["Sets the time.", ""])

    let bare = SentenceBreakdown.parse("起初\r\nMeaning:\r\nIn the beginning\r\nExplanation:\r\nSets the time.\r\n\r\n神\r\nMeaning:\r\nGod\r\nExplanation:\r\nThe subject.")
    #expect(bare.map(\.segment) == ["起初", "神"])
    #expect(bare.map(\.meaning) == ["In the beginning", "God"])
}

@Test func breakdownLabelsMatchAnyCaseAndSpellingAndFullWidthSemicolonsSplit() {
    let items = SentenceBreakdown.parse(
        "PHRASE: 起初； meaning: In the beginning； GRAMMAR: Sets the time； Source Phrase: 神； MEANING: God； explanation: The subject."
    )
    #expect(items == [
        SentenceBreakdownItem(segment: "起初", meaning: "In the beginning", explanation: "Sets the time"),
        SentenceBreakdownItem(segment: "神", meaning: "God", explanation: "The subject."),
    ])
}

@Test func aSemicolonNotFollowedByALabelStaysInTheText() {
    let items = SentenceBreakdown.parse("Phrase: 起初; 神\nMeaning: In the beginning; God\nGrammar: Time; subject")
    #expect(items == [SentenceBreakdownItem(segment: "起初; 神", meaning: "In the beginning; God", explanation: "Time; subject")])
}

@Test func onePairOfQuotesIsRemovedFromEachValue() {
    let items = SentenceBreakdown.parse("Phrase: “起初”\nMeaning: \"  In the beginning  \"\nGrammar: \"\"quoted\"\"")
    #expect(items == [SentenceBreakdownItem(segment: "起初", meaning: "In the beginning", explanation: "\"quoted\"")])
}

/// A quote that does not pair with its partner is left alone, and so is a lone quote mark.
@Test func mismatchedAndLoneQuotesAreKept() {
    let items = SentenceBreakdown.parse("Phrase: \"起初\"\nMeaning: “In the beginning\"\nGrammar: \"")
    #expect(items == [SentenceBreakdownItem(segment: "起初", meaning: "“In the beginning\"", explanation: "\"")])
}

/// Flutter treats a lone carriage return as part of a line, so the label that follows it is
/// not at the start of a line and nothing parses. Kept as is.
@Test func aLoneCarriageReturnDoesNotSplitLines() {
    #expect(SentenceBreakdown.parse("Phrase: 起初\rMeaning: beginning\nGrammar: time").isEmpty)
}

@Test func aNumberedListIsNotRecognised() {
    let items = SentenceBreakdown.parse("1. Phrase: 起初\n   Meaning: beginning\n2. Phrase: 神\n   Meaning: God")
    #expect(items == [SentenceBreakdownItem(segment: "1. Phrase: 起初", meaning: "God", explanation: "")])
}

@Test func supplementaryCharactersSurviveBreakdownParsing() {
    let items = SentenceBreakdown.parse("Phrase: “𠀀𪛟”\nMeaning: **𠮷** rare\nGrammar: 𝒜 note")
    #expect(items == [SentenceBreakdownItem(segment: "𠀀𪛟", meaning: "**𠮷** rare", explanation: "𝒜 note")])
    #expect(items[0].meaningSegments == [InlineSegment("𠮷", style: .bold), InlineSegment(" rare", style: .plain)])
    #expect(items[0].explanationSegments == [InlineSegment("𝒜 note", style: .plain)])
}

@Test func aVeryLongBreakdownIsParsedInOnePass() {
    let item = "Phrase: 短语\nMeaning: a meaning with more words\nGrammar: a note\n"
    let items = SentenceBreakdown.parse(String(repeating: item, count: 5_000))
    #expect(items.count == 5_000)

    let wrapped = "Phrase: 起初\nMeaning: start\n" + String(repeating: "wrapped line\n", count: 20_000)
        + String(repeating: "\n", count: 100_000) + "Grammar: a note"
    let single = SentenceBreakdown.parse(wrapped)
    #expect(single.count == 1)
    #expect(single[0].meaning.hasPrefix("start wrapped line wrapped line"))
    #expect(single[0].explanation == "a note")
}

// MARK: Example sentences

@Test func examplesOfNothingAreNothing() {
    #expect(ExampleSentences.parse("").isEmpty)
    #expect(ExampleSentences.parse("Source: 你好。").isEmpty)
    #expect(ExampleSentences.parse("English: Hello.").isEmpty)
}

@Test func theSelectedWordIsComparedWithoutWhitespaceOrPunctuation() {
    let examples = ExampleSentences.parse(
        "Source: 那里！\nEnglish: There!\nSource: 那里 。\nEnglish: Over there.\nSource: 我在那里。\nEnglish: I am there.",
        selectedWord: "那里"
    )
    #expect(examples == [ExampleSentence(source: "我在那里。", english: "I am there.")])
}

@Test func aSourceOnlyDuplicatesWhenItIsExactlyTheSame() {
    let examples = ExampleSentences.parse(
        "Source: 你好。\nEnglish: Hello.\nSource: 你好。\nEnglish: Hi.\nSource: 你好！\nEnglish: Hello!"
    )
    #expect(examples.map(\.english) == ["Hello.", "Hello!"])
}

@Test func aLaterSourceReplacesOneWithNoEnglish() {
    let examples = ExampleSentences.parse("Source: 一\nSource: 你好。\nEnglish: Hello.")
    #expect(examples == [ExampleSentence(source: "你好。", english: "Hello.")])
}

@Test func aSecondEnglishLineDoesNotPairWithAnEarlierSource() {
    let examples = ExampleSentences.parse("Source: 你好。\nEnglish: Hello.\nEnglish: Hi.\nSource: 再见。\nEnglish: Bye.")
    #expect(examples.map(\.english) == ["Hello.", "Bye."])
}

@Test func exampleLabelsAreCaseSensitiveAndLinesAreTrimmed() {
    let examples = ExampleSentences.parse("source: 你好。\nenglish: Hello.\n  Source: 再见。\n\tEnglish: Goodbye.\r\n")
    #expect(examples == [ExampleSentence(source: "再见。", english: "Goodbye.")])
}

@Test func examplesAcceptCRLFAndSupplementaryCharacters() {
    let examples = ExampleSentences.parse("Source: 𠀀是一个字。\r\nEnglish: 𠀀 is a character.\r\n", selectedWord: "𠀀")
    #expect(examples == [ExampleSentence(source: "𠀀是一个字。", english: "𠀀 is a character.")])
}

@Test func aVeryLongAnswerStopsAtThreeExamples() {
    let noise = String(repeating: "noise line\n", count: 100_000)
    let pairs = String(repeating: "Source: 句子。\nEnglish: A sentence.\n", count: 5_000)
    #expect(ExampleSentences.parse(noise + "Source: 你好。\nEnglish: Hello.").count == 1)
    #expect(ExampleSentences.parse(pairs).count == 1)
}

// MARK: Inline bold

@Test func plainTextIsOnePlainSegment() {
    #expect(InlineMarkup.segments(in: "no markup") == [InlineSegment("no markup", style: .plain)])
    #expect(InlineMarkup.segments(in: "").isEmpty)
}

@Test func boldRunsAreSeparatedFromThePlainTextAroundThem() {
    #expect(InlineMarkup.segments(in: "The **earth** brought **forth** grass.") == [
        InlineSegment("The ", style: .plain), InlineSegment("earth", style: .bold),
        InlineSegment(" brought ", style: .plain), InlineSegment("forth", style: .bold),
        InlineSegment(" grass.", style: .plain),
    ])
}

@Test func unmatchedMarkersStayAsPlainText() {
    #expect(InlineMarkup.segments(in: "This is **unfinished") == [InlineSegment("This is **unfinished", style: .plain)])
    #expect(InlineMarkup.segments(in: "unfinished** too") == [InlineSegment("unfinished** too", style: .plain)])
    #expect(InlineMarkup.segments(in: "**a** and **b and c") == [
        InlineSegment("a", style: .bold), InlineSegment(" and **b and c", style: .plain),
    ])
}

/// Bold needs at least one character between the markers, so four stars are not an empty run.
@Test func aRunOfStarsIsBoldOnlyOnceItHasContent() {
    #expect(InlineMarkup.segments(in: "**") == [InlineSegment("**", style: .plain)])
    #expect(InlineMarkup.segments(in: "****") == [InlineSegment("****", style: .plain)])
    #expect(InlineMarkup.segments(in: "*****") == [InlineSegment("*", style: .bold)])
    #expect(InlineMarkup.segments(in: "******") == [InlineSegment("*", style: .bold), InlineSegment("*", style: .plain)])
}

@Test func boldRunsCanSpanLinesAndHoldSupplementaryCharacters() {
    #expect(InlineMarkup.segments(in: "**first\r\nsecond** after") == [
        InlineSegment("first\r\nsecond", style: .bold), InlineSegment(" after", style: .plain),
    ])
    #expect(InlineMarkup.segments(in: "A **𠀀𪛟** and 𠮷**𝒜**𠮷") == [
        InlineSegment("A ", style: .plain), InlineSegment("𠀀𪛟", style: .bold),
        InlineSegment(" and 𠮷", style: .plain), InlineSegment("𝒜", style: .bold), InlineSegment("𠮷", style: .plain),
    ])
}

@Test func singleStarsAreNotBold() {
    #expect(InlineMarkup.segments(in: "*italic* and * lone *") == [InlineSegment("*italic* and * lone *", style: .plain)])
}

@Test func aVeryLongUnmatchedRunIsScannedOnce() {
    let text = "**" + String(repeating: "word ", count: 200_000)
    #expect(InlineMarkup.segments(in: text) == [InlineSegment(text, style: .plain)])
    let many = String(repeating: "**x** ", count: 50_000)
    #expect(InlineMarkup.segments(in: many).count == 100_000)
}

@Suite struct CommaSeparatedBreakdownTests {
    @Test func labelsOnOneLineSeparatedByCommasSplitIntoItems() {
        let text = "Phrase:我去超市买了点东西, Meaning: I went to the supermarket, Grammar: A compound sentence.\n\nPhrase:你买什么了?, Meaning: What did you buy?, Grammar: A question."
        let items = SentenceBreakdown.parse(text)
        #expect(items.map(\.segment) == ["我去超市买了点东西", "你买什么了?"])
        #expect(items.map(\.meaning) == ["I went to the supermarket", "What did you buy?"])
        #expect(items.map(\.explanation) == ["A compound sentence.", "A question."])
    }

    @Test func aCommaInsideAPhraseOrMeaningIsKept() {
        let items = SentenceBreakdown.parse("Phrase:你好，朋友\nMeaning: Hello, friend\nGrammar: A greeting, then a noun.")
        #expect(items.map(\.segment) == ["你好，朋友"])
        #expect(items.map(\.meaning) == ["Hello, friend"])
    }
}

@Suite struct BreakdownCommaFallbackTests {
    @Test func flutterReadableTextIsNotSplitOnCommas() {
        let text = "Phrase: 所以\nMeaning: Therefore\nGrammar: The gloss has two parts, Meaning: it draws a conclusion."
        let items = SentenceBreakdown.parse(text)
        #expect(items.map(\.meaning) == ["Therefore"])
        #expect(items.map(\.explanation) == ["The gloss has two parts, Meaning: it draws a conclusion."])
    }
}
