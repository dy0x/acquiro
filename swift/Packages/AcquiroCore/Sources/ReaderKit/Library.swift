import BibleKit
import Foundation
import SettingsKit

/// Where the Bible texts are read from: the app bundle, or a folder of the same files.
public protocol BibleTexts: Sendable {
    /// The `.txt` file with this name, or nil when there is none.
    func url(named name: String) -> URL?
}

public struct BundleBibleTexts: BibleTexts {
    private let bundle: Bundle
    public init(bundle: Bundle = .main) { self.bundle = bundle }
    public func url(named name: String) -> URL? { bundle.url(forResource: name, withExtension: "txt") }
}

public struct DirectoryBibleTexts: BibleTexts {
    private let directory: URL
    public init(directory: URL) { self.directory = directory }
    public func url(named name: String) -> URL? {
        let url = directory.appendingPathComponent("\(name).txt")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}

/// The Chinese Bible the reader shows and its reading order: the CUV, with the Deuterocanon
/// from the 1933 edition (`c1933s.txt`, in the same format).
public struct Library: Sendable {
    public let chinese: Bible
    public let sequence: ReadingSequence

    public enum LoadError: Error { case missingText(String) }

    public init(chinese: Bible) {
        self.chinese = chinese
        sequence = ReadingSequence(chinese)
    }

    public static func load(from texts: some BibleTexts) async throws -> Library {
        let chinese = try await Task.detached(priority: .userInitiated) {
            var data = try read("CUVS", from: texts)
            data.append(0x0A)
            data.append(try read("c1933s", from: texts))
            return try Bible(data: data, version: .cuv, parser: CUVParser())
        }.value
        return Library(chinese: chinese)
    }

    static func loadEnglish(_ version: EnglishVersion, from texts: some BibleTexts) async throws -> Bible {
        try await Task.detached(priority: .userInitiated) {
            switch version {
            case .kjv:
                // Project Gutenberg's KJV, with the Deuterocanon from the KJV Apocrypha.
                try Bible(verses: KJVParser().parse(read("kjv", from: texts))
                    + KJVApocryphaParser().parse(read("kjv-apocrypha", from: texts)), version: .kjv,
                    fillingLeadingChapters: true)
            case .bsb: try parse("bsb", version: .bsb, parser: BSBParser(), texts: texts)
            case .asv, .douayRheims: throw LoadError.missingText(version.rawValue)
            }
        }.value
    }

    private static func parse(_ name: String, version: BibleVersion, parser: some BibleParser, texts: some BibleTexts) throws -> Bible {
        try Bible(data: read(name, from: texts), version: version, parser: parser)
    }

    private static func read(_ name: String, from texts: some BibleTexts) throws -> Data {
        guard let url = texts.url(named: name) else { throw LoadError.missingText(name) }
        return try Data(contentsOf: url)
    }
}
