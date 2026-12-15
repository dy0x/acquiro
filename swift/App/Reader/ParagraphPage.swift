import BibleKit
import SettingsKit
import SwiftUI

struct ParagraphPage: View {
    let chinese: Chapter
    let columnCap: CGFloat?
    @Environment(\.readerSettings) private var settings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let metrics = ReaderMetrics(dynamicTypeSize: dynamicTypeSize)
        let chineseSize = metrics.scaled(ChineseLine.basePointSize(settings.textSize))
        let lineHeight = ChineseLine.height(pointSize: chineseSize, showPinyin: settings.showPinyin)
        let blocks = ParagraphLayout.blocks(for: chinese, pointSize: chineseSize, lineHeight: lineHeight)
        ReaderScrollPage(chinese: chinese, items: blocks, verses: { $0.verses.map(\.reference) },
                         spacing: lineHeight * 0.35, horizontalPadding: 20, columnCap: columnCap,
                         dismissesLookupOnBackgroundTap: true) { block in
            LookupParagraphText(block: block, pointSize: chineseSize, lineHeight: lineHeight)
        }
    }
}
