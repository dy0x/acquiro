import Foundation
import BibleKit
import SettingsKit

public struct ReaderPlace: Codable, Equatable, Sendable {
    public var bookAbbr: String
    public var chapter: Int?
    public var verse: Int
    public var verseOffset: Double

    public init(bookAbbr: String, chapter: Int?, verse: Int = 1, verseOffset: Double = 0) {
        self.bookAbbr = bookAbbr
        self.chapter = chapter
        self.verse = verse
        self.verseOffset = verseOffset
    }
}

public struct StudyTab: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var place: ReaderPlace

    public init(id: UUID = UUID(), place: ReaderPlace) {
        self.id = id
        self.place = place
    }
}

public struct StudyTabs: Codable, Equatable, Sendable {
    public static let limit = 8
    public private(set) var tabs: [StudyTab] = []
    public private(set) var active: StudyTab.ID?
    public private(set) var reading: ReaderPlace?

    public init(reading: ReaderPlace? = nil) { self.reading = reading }

    fileprivate mutating func appendImported(_ place: ReaderPlace) {
        guard tabs.count < Self.limit else { return }
        tabs.append(StudyTab(place: place))
    }

    private enum CodingKeys: String, CodingKey { case tabs, active, reading }
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        tabs = try values.decode([StudyTab].self, forKey: .tabs)
        active = try values.decodeIfPresent(UUID.self, forKey: .active)
        reading = try values.decodeIfPresent(ReaderPlace.self, forKey: .reading)
        guard tabs.count <= Self.limit, Set(tabs.map(\.id)).count == tabs.count,
              active == nil || tabs.contains(where: { $0.id == active }) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid study tabs"))
        }
    }

    public enum PinResult: Equatable, Sendable {
        case pinned(StudyTab.ID), alreadyPinned(StudyTab.ID), full
    }

    /// An undo token captures the exact state before close, close all, or replace.
    /// Apply only to the current undo notice; a later edit should discard the token.
    public struct ClosedTabs: Equatable, Sendable {
        public struct Entry: Equatable, Sendable {
            public let tab: StudyTab
            public let index: Int
        }
        public let entries: [Entry]
        public let previousActive: StudyTab.ID?
        fileprivate let previous: StudyTabs
    }

    public var activePlace: ReaderPlace? {
        guard let active else { return reading }
        return tabs.first { $0.id == active }?.place
    }

    @discardableResult public mutating func pin(_ place: ReaderPlace) -> PinResult {
        if let tab = tabs.first(where: { $0.place.bookAbbr == place.bookAbbr && $0.place.chapter == place.chapter }) {
            return .alreadyPinned(tab.id)
        }
        guard tabs.count < Self.limit else { return .full }
        let tab = StudyTab(place: place)
        tabs.append(tab)
        return .pinned(tab.id)
    }

    /// Refuses the active tab: the reader stays where it is, so its next scroll would
    /// overwrite the replacement.
    @discardableResult public mutating func replace(_ id: StudyTab.ID, with place: ReaderPlace) -> ClosedTabs? {
        guard id != active, let index = tabs.firstIndex(where: { $0.id == id }) else { return nil }
        let undo = token(indices: [index])
        tabs[index].place = place
        return undo
    }

    /// Invalid IDs and selecting the active context do nothing.
    public mutating func select(_ id: StudyTab.ID?, saving currentPlace: ReaderPlace? = nil) {
        guard id != active, id == nil || tabs.contains(where: { $0.id == id }) else { return }
        if let currentPlace { updateActivePlace(currentPlace) }
        active = id
    }

    public mutating func updateActivePlace(_ place: ReaderPlace) {
        if let active, let index = tabs.firstIndex(where: { $0.id == active }) {
            tabs[index].place = place
        } else {
            reading = place
        }
    }

    @discardableResult public mutating func close(_ id: StudyTab.ID) -> ClosedTabs? {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return nil }
        let undo = token(indices: [index])
        tabs.remove(at: index)
        if active == id { active = nil }
        return undo
    }

    @discardableResult public mutating func closeAll() -> ClosedTabs {
        let undo = token(indices: Array(tabs.indices))
        tabs.removeAll()
        active = nil
        return undo
    }

    /// Puts back the closed or replaced tabs in their slots with their places. Places moved
    /// since (Reading, and tabs the undo did not touch) keep where they are now, and the
    /// active context goes back only if a closed tab was the active one.
    public mutating func restore(_ undo: ClosedTabs) {
        let touched = Set(undo.entries.map(\.tab.id))
        var restored = undo.previous
        restored.reading = reading ?? restored.reading
        for tab in tabs where !touched.contains(tab.id) {
            if let index = restored.tabs.firstIndex(where: { $0.id == tab.id }) { restored.tabs[index].place = tab.place }
        }
        if let previous = undo.previousActive, touched.contains(previous) {
            restored.active = previous
        } else {
            restored.active = active.flatMap { id in restored.tabs.contains { $0.id == id } ? id : nil }
        }
        self = restored
    }

    /// Reading's place at launch. The legacy `readingPosition` key stays the source of truth
    /// for Reading's chapter, since other code and the import write it; this store only adds
    /// the scroll anchor. A stored place on another chapter is stale and gives way to the
    /// chapter at verse 1. A title page is kept, because `readingPosition` cannot name one.
    public func readingPlace(remembered position: ReadingPosition?) -> ReaderPlace? {
        guard let position else { return reading }
        if let reading, reading.chapter == nil || (reading.bookAbbr == position.bookAbbr && reading.chapter == position.chapter) {
            return reading
        }
        return ReaderPlace(bookAbbr: position.bookAbbr, chapter: position.chapter)
    }

    /// The tabs between shift to make room; moving past either end does nothing.
    public mutating func move(_ id: StudyTab.ID, by distance: Int) {
        guard let index = tabs.firstIndex(where: { $0.id == id }),
              tabs.indices.contains(index + distance) else { return }
        tabs.insert(tabs.remove(at: index), at: index + distance)
    }

    private func token(indices: [Int]) -> ClosedTabs {
        ClosedTabs(entries: indices.map { .init(tab: tabs[$0], index: $0) },
                   previousActive: active, previous: self)
    }
}

public typealias UserDefaultsStudyTabsStore = UserDefaultsCodableStore<StudyTabs>
public typealias InMemoryStudyTabsStore = InMemoryCodableStore<StudyTabs>

/// Seeds v2 only when absent. Resolving v1 against the loaded corpus prevents
/// unavailable and unresolved import records from becoming live tabs.
@MainActor public final class SeededStudyTabsStore: CodableStore {
    private let destination: any CodableStore<StudyTabs>
    private let legacy: any CodableStore<ReferenceCollection>
    private let bible: Bible

    public init(destination: any CodableStore<StudyTabs>,
                legacy: any CodableStore<ReferenceCollection>, bible: Bible) {
        self.destination = destination
        self.legacy = legacy
        self.bible = bible
    }

    public func load() throws -> StudyTabs? {
        if let existing = try destination.load() { return existing }
        var result = StudyTabs()
        if let imported = try legacy.load(), imported.kind == .studyTabs {
            for record in imported.resolving(using: bible).records where record.reason == nil {
                guard let reference = record.reference else { continue }
                result.appendImported(ReaderPlace(bookAbbr: reference.bookAbbr, chapter: reference.chapter, verse: reference.verse))
            }
        }
        try destination.save(result)
        return result
    }

    public func save(_ value: StudyTabs) throws { try destination.save(value) }
}
