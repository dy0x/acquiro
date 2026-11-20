import Foundation
import Testing
@testable import SettingsKit

private var repository: URL {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<6 { root.deleteLastPathComponent() }
    return root
}

/// The PostScript name (name ID 6) of a TrueType or OpenType font file.
private func postScriptName(of url: URL) throws -> String? {
    let data = try Data(contentsOf: url)
    func u16(_ at: Int) -> Int { Int(data[at]) << 8 | Int(data[at + 1]) }
    func u32(_ at: Int) -> Int { u16(at) << 16 | u16(at + 2) }
    for table in 0..<u16(4) {
        let record = 12 + 16 * table
        guard data[record..<record + 4] == Data("name".utf8) else { continue }
        let name = u32(record + 8)
        let strings = name + u16(name + 4)
        for index in 0..<u16(name + 2) {
            let entry = name + 6 + 12 * index
            // Windows platform, Unicode BMP: UTF-16 big-endian.
            guard u16(entry) == 3, u16(entry + 6) == 6 else { continue }
            let start = strings + u16(entry + 10)
            return String(data: data[start..<start + u16(entry + 8)], encoding: .utf16BigEndian)
        }
    }
    return nil
}

/// A name that matches no registered face makes iOS fall back to the system font without
/// an error, so the reader font choice would silently do nothing.
@Test func everyReaderFontLoadsARegisteredFace() throws {
    let fonts = repository.appendingPathComponent("assets/fonts")
    let registered = try Set(ReaderFont.bundledFontFiles.compactMap {
        try postScriptName(of: fonts.appendingPathComponent($0))
    })
    #expect(registered.count == ReaderFont.bundledFontFiles.count)
    #expect(ReaderFont.system.postScriptName(bold: false) == nil)
    for font in ReaderFont.allCases where font != .system {
        for bold in [false, true] {
            let name = try #require(font.postScriptName(bold: bold))
            #expect(registered.contains(name), "\(font) bold: \(bold)")
        }
    }

    // project.yml must copy and register the same files.
    let spec = try String(contentsOf: repository.appendingPathComponent("swift/project.yml"), encoding: .utf8)
    for file in ReaderFont.bundledFontFiles {
        #expect(spec.contains("path: ../assets/fonts/\(file)"), "\(file) is not copied")
        #expect(spec.contains("- \(file)"), "\(file) is not in UIAppFonts")
    }
}
