import 'package:acquiro/widgets/text_hit_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('hitTestTextToken ignores punctuation between tokens', (
    tester,
  ) async {
    final textKey = GlobalKey();

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RichText(
            key: textKey,
            text: const TextSpan(
              text: '神，创造',
              style: TextStyle(fontSize: 30, color: Colors.black),
            ),
          ),
        ),
      ),
    );

    final paragraph =
        textKey.currentContext!.findRenderObject()! as RenderParagraph;
    final wordBox = paragraph
        .getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 1),
        )
        .single;
    final punctuationBox = paragraph
        .getBoxesForSelection(
          const TextSelection(baseOffset: 1, extentOffset: 2),
        )
        .single;

    final ranges = const [(start: 0, end: 1), (start: 2, end: 4)];

    expect(
      hitTestTextToken(
        paragraph: paragraph,
        globalOffset: paragraph.localToGlobal(wordBox.toRect().center),
        ranges: ranges,
      ),
      0,
    );
    expect(
      hitTestTextToken(
        paragraph: paragraph,
        globalOffset: paragraph.localToGlobal(punctuationBox.toRect().center),
        ranges: ranges,
      ),
      isNull,
    );
  });
}
