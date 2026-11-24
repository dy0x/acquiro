import Testing
@testable import ImageSearchKit

@Test func dictionaryMeaningsBecomeSearches() {
    #expect(ImageQueries.suggestions(glosses: ["righteousness"], selectedText: "义") == ["righteousness"])
    #expect(ImageQueries.suggestions(glosses: ["sheep; goat"], selectedText: "羊").contains("sheep"))
    #expect(ImageQueries.suggestions(glosses: ["blood"], selectedText: "血") == ["blood"])
    #expect(ImageQueries.suggestions(glosses: ["dog"], selectedText: "canis") == ["dog"])
    #expect(ImageQueries.suggestions(glosses: ["fig"], selectedText: "无花果") == ["fig"])
    #expect(ImageQueries.suggestions(glosses: ["to separate", "to part"], selectedText: "分开") == ["separate", "part"])
}

@Test func cleaningDropsQualifiersVerbMarkersAndLeadingStopwords() {
    #expect(ImageQueries.searchText(forGloss: "(figurative) the bread of life") == "bread of life")
    #expect(ImageQueries.searchText(forGloss: "to be anointed/to anoint") == "anointed")
    #expect(ImageQueries.searchText(forGloss: "archaic variant: lamp") == "")
    #expect(ImageQueries.searchText(forGloss: "a lamp: a light") == "lamp")
    #expect(ImageQueries.searchText(forGloss: "tower") == "tower")
    #expect(ImageQueries.searchText(forGloss: "beings") == "beings")
}

@Test func thePlanningFallbackSearchesOnlyAPlainFirstMeaning() {
    #expect(ImageQueries.fallback(glosses: ["sheep", "CL:隻|只[zhi1]"], selectedText: "羊") == ImageSearchQuery("sheep", kind: .dictionary))
    #expect(ImageQueries.fallback(glosses: ["lamb (CL:隻|只[zhi1])"], selectedText: "羔羊") != nil)
    #expect(ImageQueries.fallback(glosses: ["lamp; lantern"], selectedText: "灯") == ImageSearchQuery("lamp", kind: .dictionary))
    #expect(ImageQueries.fallback(glosses: ["Lot (nephew of Abraham)"], selectedText: "罗得") == nil)
    #expect(ImageQueries.fallback(glosses: ["Jerusalem"], selectedText: "耶路撒冷") == nil)
    #expect(ImageQueries.fallback(glosses: ["to strike (figurative)"], selectedText: "击") == nil)
    #expect(ImageQueries.fallback(glosses: [], selectedText: "神") == nil)
    #expect(ImageQueries.fallback(glosses: ["cross", "crucifix"], selectedText: "十字架") == ImageSearchQuery("cross", kind: .dictionary))
    #expect(ImageQueries.fallback(glosses: ["round flat cake", "cookie"], selectedText: "饼") == ImageSearchQuery("round flat cake", kind: .dictionary))
}

@Test func thePlanningFallbackNeverSearchesAVerbOrACrossReference() {
    for gloss in ["to die", "to lose", "to receive; to entertain", "to walk", "see 平安區|平安区[píngānqū]", "variant of 杯[bēi]"] {
        #expect(ImageQueries.fallback(glosses: [gloss], selectedText: "字") == nil, "\(gloss)")
    }
}
