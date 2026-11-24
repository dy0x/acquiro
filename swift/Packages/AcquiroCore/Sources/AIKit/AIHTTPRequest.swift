import CredentialsKit
import Foundation
import SettingsKit

public struct AIHTTPRequest: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public let url: URL
    public let body: Data
    private let bearer: Secret

    init(url: URL, body: Data, bearer: Secret) {
        self.url = url
        self.body = body
        self.bearer = bearer
    }

    /// Package access only: a `URLRequest`'s mirror shows its headers, so it must not leave the package.
    package var urlRequest: URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue(bearer.withUTF8Bytes { "Bearer " + String(decoding: $0, as: UTF8.self) }, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = AIService.defaultTimeout.timeInterval
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return request
    }

    public var description: String { "POST \(url.host() ?? "?") (\(body.count) bytes, key redacted)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: ["url": url]) }
}

extension Duration {
    var timeInterval: TimeInterval {
        let parts = components
        return TimeInterval(parts.seconds) + TimeInterval(parts.attoseconds) / 1e18
    }
}

enum AICloud {
    static let openAIURL = URL(string: "https://api.openai.com/v1/responses")!
    static let deepSeekURL = URL(string: "https://api.deepseek.com/chat/completions")!

    static func request(provider: AIProvider, model: String, key: String, prompt: String, maxTokens: Int) throws(AIError) -> AIHTTPRequest {
        let model = String(units: Dart.trim(Units(model)))
        if model.isEmpty { throw .missingModel }
        let deepSeek = provider == .deepSeek
        let body: DartJSON
        if deepSeek {
            body = .object([
                ("model", .string(model)),
                ("messages", .array([.object([("role", .string("user")), ("content", .string(prompt))])])),
                ("thinking", .object([("type", .string("disabled"))])),
                ("max_tokens", .int(maxTokens)),
            ])
        } else {
            var members: [(key: String, value: DartJSON)] = [
                ("model", .string(model)),
                ("input", .string(prompt)),
                ("max_output_tokens", .int(maxTokens)),
                ("store", .bool(false)),
            ]
            if model.hasPrefix("gpt-5.4") {
                members.append(("reasoning", .object([("effort", .string("none"))])))
                members.append(("text", .object([("verbosity", .string("low"))])))
            }
            body = .object(members)
        }
        return AIHTTPRequest(url: deepSeek ? deepSeekURL : openAIURL, body: body.data, bearer: Secret(key))
    }

    static func text(provider: AIProvider, status: Int, data: Data) throws(AIError) -> String {
        guard status == 200 else { throw .forStatus(status) }
        guard let object = parse(data)?.object else { throw .invalidResponse }
        var text: String?
        if provider == .deepSeek {
            if let first = object["choices"]?.array?.first?.object {
                if first["finish_reason"]?.string == "length" { throw .responseLimit }
                text = first["message"]?.object?["content"]?.string
            }
        } else {
            if object["status"]?.string == "incomplete" { throw .responseLimit }
            text = object["output_text"]?.string
            if text.map({ Dart.trim(Units($0)).isEmpty }) ?? true {
                var parts: [String] = []
                for item in object["output"]?.array ?? [] {
                    for part in item.object?["content"]?.array ?? [] {
                        if let piece = part.object?["text"]?.string { parts.append(piece) }
                    }
                }
                text = parts.joined(separator: "\n")
            }
        }
        guard let text else { throw .emptyResponse }
        let trimmed = String(units: Dart.trim(Units(text)))
        if trimmed.isEmpty { throw .emptyResponse }
        return trimmed
    }

    private static func parse(_ data: Data) -> StrictJSON? {
        var bytes = data
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes = bytes.dropFirst(3) }
        guard String(data: bytes, encoding: .utf8) != nil else { return nil }
        return StrictJSON.parse(bytes)
    }
}
