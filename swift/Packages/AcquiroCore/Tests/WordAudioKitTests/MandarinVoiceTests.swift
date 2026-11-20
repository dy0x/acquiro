import Testing
@testable import WordAudioKit

private func system(_ id: String, _ language: String = "zh-CN", quality: MandarinVoice.Quality = .standard,
                    name: String? = nil, gender: MandarinVoice.Gender? = nil) -> SystemVoice {
    SystemVoice(identifier: id, name: name ?? id, language: language, quality: quality, gender: gender)
}

@Suite struct MandarinVoiceTests {
    // Ported from Flutter's 'voice labels remove only repeated quality'.
    @Test(arguments: [
        ("Han (Premium) · zh-CN · Male · Premium", "Han (Premium) · zh-CN · Male"),
        ("Ting (Enhanced) · zh-CN · Enhanced", "Ting (Enhanced) · zh-CN"),
        ("Han · zh-CN · Premium", "Han · zh-CN · Premium"),
        ("Han (Premium) · zh-CN · Enhanced", "Han (Premium) · zh-CN · Enhanced"),
    ])
    func labelsDropOnlyARepeatedQuality(label: String, shown: String) {
        #expect(MandarinVoice.displayLabel(forLabel: label) == shown)
    }

    @Test func labelJoinsKnownPartsLikeFlutter() {
        let voice = MandarinVoice(id: "x", name: "Han (Premium)", language: "zh-CN", quality: .premium, gender: .male)
        #expect(voice.label == "Han (Premium) · zh-CN · Male · Premium")
        #expect(voice.displayLabel == "Han (Premium) · zh-CN · Male")
        // Flutter's test voice 'Male voice' has a gender and no quality.
        let plain = MandarinVoice(id: "m", name: "Male voice", language: "zh-TW", quality: .standard, gender: .male)
        #expect(plain.displayLabel == "Male voice · zh-TW · Male")
        #expect(MandarinVoice(id: "n", name: "Name", language: "zh-CN", quality: .standard).label == "Name · zh-CN")
    }

    @Test func onlyMandarinLanguageTagsAreKept() {
        let voices = MandarinVoices.available(from: [
            system("a", "zh-CN"), system("b", "zh-TW"), system("c", "zh-SG"), system("d", "cmn-CN"),
            system("e", "cmn-TW"), system("f", "zh-HK"), system("g", "en-US"), system("h", "yue-CN"),
        ])
        #expect(voices.map(\.id) == ["a", "b", "c", "d", "e"])
    }

    @Test func eloquenceVoicesAreSkippedInAnyCase() {
        let voices = MandarinVoices.available(from: [
            system("com.apple.eloquence.zh-CN.Reed"), system("com.apple.speech.synthesis.voice.Eloquence"), system("ok"),
        ])
        #expect(voices.map(\.id) == ["ok"])
    }

    @Test func bestQualityComesFirstThenIdentifier() {
        let voices = MandarinVoices.available(from: [
            system("b-standard"), system("z-premium", quality: .premium), system("a-standard"),
            system("m-enhanced", quality: .enhanced), system("a-enhanced", quality: .enhanced),
        ])
        #expect(voices.map(\.id) == ["z-premium", "a-enhanced", "m-enhanced", "a-standard", "b-standard"])
    }

    @Test func standardVoicesAreListedToo() {
        // Owner decision: every Mandarin voice, not only Enhanced and Premium.
        #expect(MandarinVoices.available(from: [system("only")]).count == 1)
    }

    @Test func noVoicesGivesAnEmptyList() {
        #expect(MandarinVoices.available(from: []).isEmpty)
        #expect(MandarinVoices.available(from: [system("x", "en-US")]).isEmpty)
    }
}

@Suite struct SavedVoiceResolutionTests {
    private let voices = [
        MandarinVoice(id: "best", name: "Best", language: "zh-CN", quality: .premium),
        MandarinVoice(id: "male", name: "Male voice", language: "zh-TW", quality: .standard, gender: .male),
    ]

    @Test func aSavedInstalledVoiceWins() {
        #expect(MandarinVoices.resolve(saved: "male", in: voices)?.id == "male")
    }

    @Test func aMissingOrUnsetSavedVoiceFallsBackToTheBest() {
        #expect(MandarinVoices.resolve(saved: "deleted-in-settings", in: voices)?.id == "best")
        #expect(MandarinVoices.resolve(saved: nil, in: voices)?.id == "best")
        #expect(MandarinVoices.resolve(saved: "", in: voices)?.id == "best")
    }

    @Test func noVoicesResolvesToNothing() {
        #expect(MandarinVoices.resolve(saved: "male", in: []) == nil)
    }
}
