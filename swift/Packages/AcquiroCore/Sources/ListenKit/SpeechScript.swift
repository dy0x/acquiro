import Foundation

/// A finite test transcript. Append and revise affect the current provisional line;
/// finalize commits it and advances the timestamp for the next line.
public struct SpeechScript: Decodable, Sendable {
    public struct Step: Decodable, Sendable {
        public enum Action: String, Decodable, Sendable { case append, revise, finalize }
        public let action: Action
        public let text: String
        public let delayMs: Int
    }
    public let steps: [Step]

    public func results() throws -> [(delayMs: Int, result: SpeechResult)] {
        var text = ""
        var start = 0
        return try steps.map { step in
            guard (0...60_000).contains(step.delayMs) else { throw ScriptError.invalidDelay }
            switch step.action {
            case .append: text += step.text
            case .revise: text = step.text
            case .finalize: if !step.text.isEmpty { text = step.text }
            }
            let final = step.action == .finalize
            let result = SpeechResult(text: text, startMs: start, endMs: start + 1800, isFinal: final)!
            if final { start += 2000; text = "" }
            return (step.delayMs, result)
        }
    }

    public enum ScriptError: Error { case invalidDelay }
}
