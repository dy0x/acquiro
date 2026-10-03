import 'package:flutter/rendering.dart';

typedef TextTokenRange = ({int start, int end});

int? hitTestTextToken({
  required RenderParagraph paragraph,
  required Offset globalOffset,
  required List<TextTokenRange> ranges,
}) {
  final localOffset = paragraph.globalToLocal(globalOffset);
  final charOffset = paragraph.getPositionForOffset(localOffset).offset;
  final candidates = <int>[];

  for (int i = 0; i < ranges.length; i++) {
    final range = ranges[i];
    if (range.start >= range.end) continue;
    if (_isInsideTokenBoxes(paragraph, localOffset, range)) {
      candidates.add(i);
    }
  }

  if (candidates.isEmpty) return null;
  for (final index in candidates) {
    final range = ranges[index];
    if (charOffset >= range.start && charOffset <= range.end) return index;
  }

  return candidates.first;
}

bool _isInsideTokenBoxes(
  RenderParagraph paragraph,
  Offset localOffset,
  TextTokenRange range,
) {
  final boxes = paragraph.getBoxesForSelection(
    TextSelection(baseOffset: range.start, extentOffset: range.end),
  );

  for (final box in boxes) {
    final rect = Rect.fromLTRB(
      box.left - 3,
      box.top - 3,
      box.right + 3,
      box.bottom + 3,
    );
    if (rect.contains(localOffset)) return true;
  }

  return false;
}
