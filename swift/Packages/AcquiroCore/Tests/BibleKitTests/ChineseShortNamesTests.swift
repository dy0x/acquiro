import Testing
import BibleKit

@Test func chineseShortNames() {
    let names = BookID.allCases.map { $0.metadata.chineseShortName }
    #expect(names.count == 80)
    #expect(Set(names).count == 80)
    #expect(BookID.book1John.metadata.chineseShortName == "约一")
    #expect(BookID.book2John.metadata.chineseShortName == "约二")
    #expect(BookID.book3John.metadata.chineseShortName == "约三")
}
