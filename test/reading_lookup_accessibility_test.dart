import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/data/definition_panel_controller.dart';
import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/models/reader_selection.dart';
import 'package:acquiro/services/segmentation_service.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/definition_overlay.dart';
import 'package:acquiro/widgets/tappable_chinese_text.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const entry = DictionaryEntry(term: '神', reading: 'shén', glosses: ['God']);
  testWidgets(
    'accessible lookup opens selected word with named panel controls',
    (tester) async {
      final semantics = tester.ensureSemantics();

      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildTheme(AppThemeMode.light),
            home: Scaffold(
              body: TappableChineseText(
                segments: const [Segment(text: '神', entry: entry)],
                colors: AppColors.light,
                fontSize: 24,
                fontFamily: 'NotoSansSC',
                onTap: () {},
                language: TargetLanguage.chineseCUV,
              ),
            ),
          ),
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('神')),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('God'), findsOneWidget);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('God'), findsNothing);
      final finder = find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            (w.properties.customSemanticsActions?.isNotEmpty ?? false),
      );
      final node = tester.getSemantics(finder);
      final actionId = node.getSemanticsData().customSemanticsActionIds!.single;
      expect(CustomSemanticsAction.getAction(actionId)!.label, 'Look up 神');
      tester.binding.performSemanticsAction(
        SemanticsActionEvent(
          type: SemanticsAction.customAction,
          viewId: tester.view.viewId,
          nodeId: node.id,
          arguments: actionId,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        container
            .read(definitionPanelControllerProvider)
            .selection
            ?.selectedText,
        '神',
      );
      expect(find.byTooltip('Previous word'), findsOneWidget);
      expect(find.byTooltip('Next word'), findsOneWidget);
      expect(find.byTooltip('Close definition'), findsOneWidget);
      await tester.tap(find.byTooltip('Close definition'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    },
  );

  for (final anchor in [const Offset(0, 0), const Offset(260, 400)]) {
    testWidgets('preview fits narrow safe viewport at large text $anchor', (
      tester,
    ) async {
      tester.view.reset();
      tester.view.physicalSize = const Size(280, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(WordDefinitionOverlay.hide);
      late BuildContext host;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: const MediaQueryData(
                size: Size(280, 480),
                padding: EdgeInsets.fromLTRB(10, 40, 10, 30),
                textScaler: TextScaler.linear(3),
              ),
              child: child!,
            ),
            home: Builder(
              builder: (context) {
                host = context;
                return const Scaffold();
              },
            ),
          ),
        ),
      );
      WordDefinitionOverlay.show(
        context: host,
        selection: ReaderSelection(
          verseContext: null,
          entry: DictionaryEntry(
            term: '神',
            reading: 'shén',
            glosses: [List.filled(100, 'long definition').join(' ')],
          ),
          selectedText: '神',
          language: TargetLanguage.chineseCUV,
          anchorPosition: anchor,
        ),
        colors: AppColors.light,
        fontFamily: 'NotoSansSC',
        canMovePrevious: false,
        canMoveNext: false,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final rect = tester.getRect(find.byType(ClipRRect).last);
      expect(rect.height, lessThanOrEqualTo(220));
      expect(rect.left, greaterThanOrEqualTo(22));
      expect(rect.right, lessThanOrEqualTo(258));
      expect(rect.top, greaterThanOrEqualTo(48));
      expect(rect.bottom, lessThanOrEqualTo(442));
    });
  }
}
