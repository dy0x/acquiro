import 'dart:io';
import 'dart:ui' as ui;
import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/models/verse.dart';
import 'package:acquiro/services/segmentation_service.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/verse_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const chinese = '起初神创造天地。';
const bsb = 'In the beginning God created the heavens and the earth.';
const kjv = 'In the beginning God created the heaven and the earth.';
Verse verse(String text) =>
    Verse(bookAbbr: 'Gen', chapter: 1, verse: 1, rawText: text, text: text);

void main() {
  for (final parallel in [true, false]) {
    testWidgets(
      'Chinese, BSB and KJV retain reading order with parallel=$parallel',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        if (const bool.fromEnvironment('CAPTURE_READER')) {
          await tester.runAsync(() async {
            final loader = FontLoader('NotoSansSC')
              ..addFont(rootBundle.load('assets/fonts/NotoSansSC-Regular.ttf'));
            await loader.load();
          });
        }
        final capture = GlobalKey();
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: buildTheme(AppThemeMode.light),
              home: RepaintBoundary(
                key: capture,
                child: Scaffold(
                  appBar: AppBar(title: const Text('Genesis 1')),
                  body: VerseWidget(
                    targetVerse: verse(chinese),
                    nativeTranslations: {
                      EnglishBibleVersion.bsb: verse(bsb),
                      EnglishBibleVersion.kjv: verse(kjv),
                    },
                    segments: const [Segment(text: chinese)],
                    tappable: true,
                    colors: AppColors.light,
                    fontSize: 20,
                    fontFamily: 'NotoSansSC',
                    parallelMode: parallel,
                  ),
                ),
              ),
            ),
          ),
        );
        if (!parallel) {
          expect(find.textContaining(bsb), findsNothing);
          await tester.tap(find.text(chinese));
          await tester.pumpAndSettle();
        }
        final first = find.textContaining(bsb);
        final second = find.textContaining(kjv);
        expect(first, findsOneWidget);
        expect(second, findsOneWidget);
        expect(
          tester.getTopLeft(find.text(chinese)).dy,
          lessThan(tester.getTopLeft(first).dy),
        );
        expect(
          tester.getTopLeft(first).dy,
          lessThan(tester.getTopLeft(second).dy),
        );
        expect(tester.takeException(), isNull);
        if (parallel && const bool.fromEnvironment('CAPTURE_READER')) {
          await tester.runAsync(() async {
            final boundary =
                capture.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 2);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            File(
              '/tmp/acquiro-multiple-translations.png',
            ).writeAsBytesSync(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
      },
    );
  }
}
