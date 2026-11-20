/// What identifies an answer: the provider, model, task and language, and the prompt (which
/// holds the selection, the passage and the dictionary meanings). The API key is not part of
/// it, so it never sits in memory twice and a key cannot be recovered from a key.
struct AIRequestKey: Hashable, Sendable {
    let value: String

    init(provider: String, model: String, task: String, language: String, prompt: String) {
        value = DartJSON.array([provider, model, task, language, prompt].map { .string($0) }).encoded
    }
}

/// Flutter's answer cache: a map in insertion order, 128 entries. A hit moves its entry to the
/// end; an insert that takes the count past the limit drops the entry at the front. Memory only.
struct AIResultCache: Sendable {
    static let capacity = 128

    private var answers: [AIRequestKey: String] = [:]
    /// Oldest first.
    private var order: [AIRequestKey] = []

    var count: Int { answers.count }
    var keys: [AIRequestKey] { order }

    mutating func answer(for key: AIRequestKey) -> String? {
        guard let value = answers[key] else { return nil }
        order.removeAll { $0 == key }
        order.append(key)
        return value
    }

    mutating func store(_ value: String, for key: AIRequestKey) {
        if answers.updateValue(value, forKey: key) == nil {
            order.append(key)
        }
        if answers.count > Self.capacity, let oldest = order.first {
            order.removeFirst()
            answers.removeValue(forKey: oldest)
        }
    }
}
