import Foundation
import CoreFoundation

/// Lossless JSON-compatible source values, including wrong types at import boundaries.
public enum StoredValue: Codable, Equatable, Sendable {
    case null, bool(Bool), number(Double), string(String), array([StoredValue]), object([String: StoredValue])
    public init(_ value: Any) throws {
        switch value {
        case is NSNull: self = .null
        case let n as NSNumber:
            self = CFGetTypeID(n) == CFBooleanGetTypeID() ? .bool(n.boolValue) : .number(n.doubleValue)
        case let s as String: self = .string(s)
        case let a as [Any]: self = .array(try a.map(Self.init))
        case let d as [String: Any]: self = .object(try d.mapValues(Self.init))
        default: throw CocoaError(.coderInvalidValue)
        }
    }
    public var string: String? { if case .string(let s) = self { s } else { nil } }
    public var integer: Int? { if case .number(let n) = self { Int(exactly: n) } else { nil } }
}

public enum UnresolvedReason: String, Codable, Sendable {
    case malformedJSON, wrongType, unknownBook, invalidCoordinate, unavailableCoordinate, unvalidatedCoordinate
    case unknownEnum, clamped, duplicate, limitExceeded
}
public struct StoredDiagnostic: Codable, Equatable, Sendable {
    public let field: String
    public let reason: UnresolvedReason
    public let raw: StoredValue
    public init(field: String, reason: UnresolvedReason, raw: StoredValue) {
        self.field = field; self.reason = reason; self.raw = raw
    }
}

/// Throwing loads keep corrupt storage distinct from an empty library. Callers can retry
/// or retain the original bytes; these stores never clear data on a decode failure.
@MainActor public protocol CodableStore<Value> {
    associatedtype Value: Codable & Sendable
    func load() throws -> Value?
    func save(_ value: Value) throws
}
@MainActor public final class UserDefaultsCodableStore<Value: Codable & Sendable>: CodableStore {
    private let defaults: UserDefaults
    private let key: String
    public init(key: String, defaults: UserDefaults = .standard) { self.key = key; self.defaults = defaults }
    public func load() throws -> Value? {
        guard let raw = defaults.object(forKey: key) else { return nil }
        guard let data = raw as? Data else { throw CocoaError(.coderReadCorrupt) }
        return try JSONDecoder().decode(Value.self, from: data)
    }
    public func save(_ value: Value) throws { defaults.set(try JSONEncoder().encode(value), forKey: key) }
}
@MainActor public final class InMemoryCodableStore<Value: Codable & Sendable>: CodableStore {
    private var value: Value?
    public init(_ value: Value? = nil) { self.value = value }
    public func load() throws -> Value? { value }
    public func save(_ value: Value) throws { self.value = value }
}
