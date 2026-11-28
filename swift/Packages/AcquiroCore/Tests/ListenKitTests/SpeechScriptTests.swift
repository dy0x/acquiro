import Foundation
import Testing
@testable import ListenKit

@Test func finiteSpeechScriptRevisesAndAdvancesOnlyAfterFinalizing() throws {
    let data = Data(#"{"steps":[{"action":"append","text":"神","delayMs":0},{"action":"append","text":"爱","delayMs":10},{"action":"revise","text":"神爱世人","delayMs":0},{"action":"finalize","text":"","delayMs":0},{"action":"append","text":"起初","delayMs":0}]}"#.utf8)
    let results = try JSONDecoder().decode(SpeechScript.self, from: data).results()
    #expect(results.map(\.result.text) == ["神", "神爱", "神爱世人", "神爱世人", "起初"])
    #expect(results.map(\.result.startMs) == [0, 0, 0, 0, 2000])
    #expect(results.map(\.result.isFinal) == [false, false, false, true, false])
    #expect(results[1].delayMs == 10)
}

@Test func speechScriptRejectsInvalidActionsAndDelays() throws {
    #expect(throws: (any Error).self) {
        try JSONDecoder().decode(SpeechScript.self, from: Data(#"{"steps":[{"action":"unknown","text":"","delayMs":0}]}"#.utf8))
    }
    let script = try JSONDecoder().decode(SpeechScript.self, from: Data(#"{"steps":[{"action":"append","text":"","delayMs":-1}]}"#.utf8))
    #expect(throws: SpeechScript.ScriptError.self) { try script.results() }
}
