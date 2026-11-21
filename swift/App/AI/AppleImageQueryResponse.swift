import Foundation
import FoundationModels

/// The image planner's one-field response, generated as data rather than free text.
/// A nil query is a deliberate decision that this meaning has no useful picture.
@Generable
struct AppleImageQueryResponse {
    @Guide(description: "One to three English words naming a visible subject; null when no useful picture is available.")
    var query: String?

    static func generate(session: LanguageModelSession, prompt: String, options: GenerationOptions) async throws -> String {
        let response = try await session.respond(to: prompt, generating: Self.self, options: options)
        return try json(query: response.content.query)
    }

    /// Emit null explicitly: an omitted optional field would fail the planner's strict schema.
    static func json(query: String?) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: ["query": query as Any? ?? NSNull()])
        return String(decoding: data, as: UTF8.self)
    }
}

/// The yes or no for a planned phrase that does not repeat the dictionary meaning's words.
@Generable
struct AppleImageQueryVerdict {
    @Guide(description: "true only if pictures found by the search would show the meaning itself")
    var showsMeaning: Bool

    static func generate(session: LanguageModelSession, prompt: String, options: GenerationOptions) async throws -> Bool {
        try await session.respond(to: prompt, generating: Self.self, options: options).content.showsMeaning
    }
}
