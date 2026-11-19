import 'dart:ui' as ui;

import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/widgets/chinese_pinyin_text.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final family in ['NotoSansSC', 'NotoSerifSC']) {
    for (final scale in [1.0, 1.8]) {
      testWidgets('pinyin stays close to its row with $family at $scale', (
        tester,
      ) async {
        final font = FontLoader(family)
          ..addFont(rootBundle.load('assets/fonts/$family-Regular.ttf'));
        await font.load();
        const text = '神神神神神神神神神神神神';
        final annotations = <PinyinAnnotation>[
          for (var i = 0; i < text.length; i++)
            ...pinyinAnnotations(
              text: '神',
              entry: const DictionaryEntry(
                term: '神',
                reading: 'shén',
                glosses: [],
              ),
              offset: i,
              colors: AppColors.light.copyWith(muted: const Color(0xFF0000FF)),
              toneColoring: false,
            ),
        ];
        final style = TextStyle(
          fontFamily: family,
          fontSize: 24,
          height: 2.8,
          color: const Color(0xFFFF0000),
        );
        final key = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: MediaQuery(
                  data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                  child: RepaintBoundary(
                    key: key,
                    child: SizedBox(
                      width: 240,
                      child: ColoredBox(
                        color: Colors.white,
                        child: ChinesePinyinText(
                          text: const TextSpan(text: text),
                          style: style,
                          annotations: annotations,
                          child: Text.rich(
                            const TextSpan(text: text),
                            style: style,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await tester.runAsync(() => boundary.toImage());
        final data = await tester.runAsync(
          () => image!.toByteData(format: ui.ImageByteFormat.rawRgba),
        );
        final blueRows = <int>[];
        final redRows = <int>[];
        for (var y = 0; y < image!.height; y++) {
          var blue = false;
          var red = false;
          for (var x = 0; x < image.width; x++) {
            final offset = (y * image.width + x) * 4;
            final r = data!.getUint8(offset);
            final g = data.getUint8(offset + 1);
            final b = data.getUint8(offset + 2);
            blue |= b > 128 && r < 50 && g < 50;
            red |= r > 128 && g < 50 && b < 50;
          }
          if (blue) blueRows.add(y);
          if (red) redRows.add(y);
        }
        image.dispose();
        List<(int, int)> bands(List<int> rows) {
          final result = <(int, int)>[];
          for (final row in rows) {
            if (result.isNotEmpty && row <= result.last.$2 + 3) {
              result[result.length - 1] = (result.last.$1, row);
            } else {
              result.add((row, row));
            }
          }
          return result;
        }

        final labels = bands(blueRows);
        final characters = bands(redRows);
        expect(characters.length, greaterThan(1));
        expect(labels.length, characters.length);
        for (var row = 0; row < characters.length; row++) {
          final gap = characters[row].$1 - labels[row].$2;
          expect(gap, greaterThan(0));
          expect(
            gap,
            lessThan(24 * scale * 0.4),
            reason: 'Pinyin should sit just above its own row',
          );
          if (row > 0) {
            final previousGap = labels[row].$1 - characters[row - 1].$2;
            expect(gap, lessThan(previousGap));
          }
        }
      });
    }
  }
}
