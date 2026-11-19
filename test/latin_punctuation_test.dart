import 'package:acquiro/widgets/verse_widget.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final family in ['NotoSansSC', 'NotoSerifSC']) {
    test('English apostrophes are proportional in $family', () async {
      final loader = FontLoader(family)
        ..addFont(rootBundle.load('assets/fonts/$family-Regular.ttf'));
      await loader.load();

      double width(String text, {List<FontFeature>? features}) {
        final painter = TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(
              fontFamily: family,
              fontSize: 100,
              fontFeatures: features,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final result = painter.width;
        painter.dispose();
        return result;
      }

      // Without the feature the bundled CJK fonts set ’ a full em wide.
      expect(width('’'), closeTo(100, 1));
      expect(width('’', features: latinTextFeatures), lessThan(35));
    });
  }
}
