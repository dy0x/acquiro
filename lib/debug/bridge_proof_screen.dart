import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../services/glass_presenter.dart';
import '../theme/app_theme.dart';
import '../widgets/menu_anchor_button.dart';
import '../widgets/popup_route_observer.dart';

// Slice 4 proof of concept (disposable). Delete this file, the presenter
// files, GlassPresenterPlugin.swift, the route and the More row together.

/// The proof screen and its nested screen, added under `/more`.
final bridgeProofRoute = GoRoute(
  path: 'bridge-proof',
  caseSensitive: false,
  builder: (c, s) => const BridgeProofScreen(),
  routes: [
    GoRoute(
      path: 'nested',
      caseSensitive: false,
      builder: (c, s) => const _NestedProofScreen(),
    ),
  ],
);

// Lives outside the screen so lines written after the route pops survive.
final _lines = ValueNotifier<List<String>>([]);

void _log(String message) {
  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final stamp =
      '${two(now.hour)}:${two(now.minute)}:${two(now.second)}.'
      '${now.millisecond.toString().padLeft(3, '0')}';
  _lines.value = [..._lines.value, '$stamp  $message'];
}

const _presenter = GlassPresenter();

AlertRequest _deleteAlert(BuildContext context) => AlertRequest(
  title: 'Delete this recording?',
  message: 'This removes the transcript and cannot be undone.',
  actions: const [
    PresenterAction(
      id: 'delete',
      title: 'Delete',
      style: PresenterActionStyle.destructive,
    ),
    PresenterAction(
      id: 'cancel',
      title: 'Cancel',
      style: PresenterActionStyle.cancel,
    ),
  ],
  dark: Theme.of(context).brightness == Brightness.dark,
  tint: AppColors.of(context).accent.toARGB32(),
);

Future<void> _showDeleteAlert(BuildContext context, String tag) async {
  _log('$tag: alert request sent');
  final result = await _presenter.showAlert(context, _deleteAlert(context));
  _log('$tag: alert result: $result');
}

class BridgeProofScreen extends StatefulWidget {
  const BridgeProofScreen({super.key});

  @override
  State<BridgeProofScreen> createState() => _BridgeProofScreenState();
}

class _BridgeProofScreenState extends State<BridgeProofScreen> {
  Future<void> _alertThenLeave() async {
    final router = GoRouter.of(context);
    _log('b: alert request sent; leaving this screen in 3 s');
    _presenter
        .showAlert(context, _deleteAlert(context))
        .then((result) => _log('b: alert result: $result'));
    await Future<void>.delayed(const Duration(seconds: 3));
    if (mounted) {
      _log('b: popping route with go_router');
      router.pop();
      _log('b: route popped (alert still on screen should be visible now)');
    } else {
      _log('b: screen was already gone after 3 s; not popping');
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
    _log('b: calling dismissCurrent');
    _log('b: dismissCurrent -> ${await _presenter.dismissCurrent()}');
  }

  Future<void> _alertFiveTimes() async {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tint = AppColors.of(context).accent.toARGB32();
    AlertRequest request(int n) => AlertRequest(
      title: 'Alert $n of 5',
      message: n < 5
          ? 'Choose Show next alert to continue the check.'
          : 'This is the last alert.',
      actions: [
        PresenterAction(id: 'next', title: n < 5 ? 'Show next alert' : 'Done'),
        const PresenterAction(
          id: 'stop',
          title: 'Stop the check',
          style: PresenterActionStyle.cancel,
        ),
      ],
      dark: dark,
      tint: tint,
    );

    _log('c: request 1 of 5 sent');
    final first = _presenter.showAlert(context, request(1));
    _log('c: request 6 sent at once (expect busy)');
    final sixth = await _presenter.showAlert(context, request(6));
    final busyOk = sixth is PresenterError && sixth.code == 'busy';
    _log(
      'c: request 6 result: $sixth ${busyOk ? '- busy path OK' : '- NOT BUSY'}',
    );
    var result = await first;
    _log('c: request 1 result: $result');
    for (var n = 2; n <= 5; n++) {
      if (result is! PresenterChosen || result.id != 'next') {
        _log('c: stopped after alert ${n - 1}');
        return;
      }
      if (!mounted) {
        _log('c: screen gone; stopped before alert $n');
        return;
      }
      _log('c: request $n of 5 sent');
      result = await _presenter.showAlert(context, request(n));
      _log('c: request $n result: $result');
    }
    _log('c: finished');
  }

  void _openSheet() {
    _log('e: opening sheet');
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (context) => const _ProofSheet(),
    ).then((_) => _log('e: sheet closed'));
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final body = Theme.of(context).textTheme.bodyMedium;
    return Scaffold(
      appBar: AppBar(title: const Text('Bridge proof')),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: MediaQuery.paddingOf(context).bottom + 32,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Text(
              'Each button runs one check. Results appear in the log below.',
              style: body?.copyWith(color: colors.text),
            ),
          ),
          _Group(
            label: 'BRANCH ROUTE',
            colors: colors,
            children: [
              _ProofAction(
                icon: CupertinoIcons.trash,
                label: 'Show destructive alert',
                colors: colors,
                onTap: () => _showDeleteAlert(context, 'a'),
              ),
              _ProofAction(
                icon: CupertinoIcons.timer,
                label: 'Show alert, then leave this screen after 3 seconds',
                colors: colors,
                onTap: _alertThenLeave,
              ),
              _ProofAction(
                icon: CupertinoIcons.repeat,
                label: 'Present the alert 5 times in a row',
                colors: colors,
                onTap: _alertFiveTimes,
              ),
              _ProofAction(
                icon: CupertinoIcons.arrow_right_square,
                label: 'Push a second screen',
                colors: colors,
                onTap: () {
                  _log('d: pushing /more/bridge-proof/nested');
                  context.push('/more/bridge-proof/nested');
                },
              ),
            ],
          ),
          _Group(
            label: 'FLUTTER SHEET',
            colors: colors,
            children: [
              _ProofAction(
                icon: CupertinoIcons.rectangle_stack,
                label: 'Open sheet',
                colors: colors,
                onTap: _openSheet,
              ),
            ],
          ),
          _Group(
            label: 'LOG',
            colors: colors,
            children: [
              _ProofAction(
                icon: CupertinoIcons.doc_on_clipboard,
                label: 'Copy log',
                colors: colors,
                onTap: () async {
                  await Clipboard.setData(
                    ClipboardData(text: _lines.value.join('\n')),
                  );
                  _log('log copied to the clipboard');
                },
              ),
              _ProofAction(
                icon: CupertinoIcons.clear,
                label: 'Clear log',
                colors: colors,
                onTap: () => _lines.value = [],
              ),
              SizedBox(height: 360, child: _LogList(colors: colors)),
            ],
          ),
        ],
      ),
    );
  }
}

class _NestedProofScreen extends StatelessWidget {
  const _NestedProofScreen();

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Second screen')),
      body: ListView(
        children: [
          _Group(
            label: 'NESTED BRANCH ROUTE',
            colors: colors,
            children: [
              _ProofAction(
                icon: CupertinoIcons.trash,
                label: 'Show alert from here',
                colors: colors,
                onTap: () => _showDeleteAlert(context, 'd'),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: _LogTail(colors: colors),
          ),
        ],
      ),
    );
  }
}

class _ProofSheet extends StatefulWidget {
  const _ProofSheet();

  @override
  State<_ProofSheet> createState() => _ProofSheetState();
}

class _ProofSheetState extends State<_ProofSheet> {
  final _menuButtonKey = GlobalKey();
  var _voice = 'zh-CN';

  static const _voices = [
    ('zh-CN', 'Mandarin (zh-CN)'),
    ('zh-HK', 'Cantonese (zh-HK)'),
    ('zh-TW', 'Taiwanese Mandarin (zh-TW)'),
  ];

  List<PresenterMenuItem> get _items => [
    for (final (id, title) in _voices)
      PresenterMenuItem(id: id, title: title, selected: id == _voice),
  ];

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _log(
        'e: sheet open, popupRouteDepth=${popupRouteDepth.value}; '
        'approach A button deliberately kept visible (hideUnderPopups: false)',
      );
    });
  }

  void _choose(String id, String tag) {
    _log('e: $tag selected "$id"');
    setState(() => _voice = id);
  }

  Future<void> _showMenuB() async {
    final box = _menuButtonKey.currentContext!.findRenderObject() as RenderBox;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    _log(
      'e: approach B request sent, anchor '
      '${rect.left.toStringAsFixed(0)},${rect.top.toStringAsFixed(0)} '
      '${rect.width.toStringAsFixed(0)}x${rect.height.toStringAsFixed(0)}',
    );
    final result = await _presenter.showMenuAtAnchor(
      context,
      MenuRequest(
        anchor: rect,
        items: _items,
        dark: Theme.of(context).brightness == Brightness.dark,
        tint: AppColors.of(context).accent.toARGB32(),
      ),
    );
    _log('e: approach B result: $result');
    if (result is PresenterChosen && mounted) _choose(result.id, 'approach B');
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    return Container(
      color: colors.surface,
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Sheet checks',
                style: text.titleMedium?.copyWith(color: colors.text),
              ),
              const SizedBox(height: 8),
              Text(
                'Repeat each check with the keyboard open: tap the text '
                'field first, then the control.',
                style: text.bodyMedium?.copyWith(color: colors.muted),
              ),
              const SizedBox(height: 16),
              CupertinoTextField(
                placeholder: 'Tap here to open the keyboard',
                padding: const EdgeInsets.all(12),
                style: text.bodyLarge?.copyWith(color: colors.text),
              ),
              const SizedBox(height: 20),
              Text(
                'Voice (approach A, native button)',
                style: text.labelLarge?.copyWith(color: colors.muted),
              ),
              const SizedBox(height: 6),
              MenuAnchorButton(
                label: 'Voice',
                items: _items,
                colors: colors,
                hideUnderPopups: false,
                onSelected: (id) => _choose(id, 'approach A'),
                onEvent: (event) => _log('e: approach A $event'),
              ),
              const SizedBox(height: 12),
              CupertinoButton(
                key: _menuButtonKey,
                minimumSize: const Size(44, 44),
                onPressed: _showMenuB,
                child: Text(
                  'Show menu (approach B)',
                  style: TextStyle(color: colors.accent),
                ),
              ),
              CupertinoButton(
                minimumSize: const Size(44, 44),
                onPressed: () => _showDeleteAlert(context, 'e'),
                child: Text(
                  'Show destructive alert',
                  style: TextStyle(color: colors.accent),
                ),
              ),
              const SizedBox(height: 12),
              _LogTail(colors: colors),
            ],
          ),
        ),
      ),
    );
  }
}

/// The last few log lines, for screens that cover the full log.
class _LogTail extends StatelessWidget {
  final AppColors colors;

  const _LogTail({required this.colors});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: _lines,
      builder: (context, lines, _) {
        final tail = lines.length <= 4
            ? lines
            : lines.sublist(lines.length - 4);
        return Text(
          tail.isEmpty ? 'No events yet.' : tail.join('\n'),
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: colors.muted),
        );
      },
    );
  }
}

class _LogList extends StatelessWidget {
  final AppColors colors;

  const _LogList({required this.colors});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: _lines,
      builder: (context, lines, _) {
        if (lines.isEmpty) {
          return Center(
            child: Text(
              'No events yet.',
              style: TextStyle(color: colors.muted),
            ),
          );
        }
        // Newest first, so a new line is visible without scrolling.
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: lines.length,
          itemBuilder: (context, index) => Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              lines[lines.length - 1 - index],
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Group extends StatelessWidget {
  final String label;
  final AppColors colors;
  final List<Widget> children;

  const _Group({
    required this.label,
    required this.colors,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 24, 32, 7),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.2,
              color: colors.muted,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Material(
            color: colors.groupedFill,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                for (final (index, child) in children.indexed) ...[
                  if (index > 0)
                    Divider(
                      height: 0.5,
                      thickness: 0.5,
                      indent: 50,
                      color: colors.border,
                    ),
                  child,
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ProofAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final AppColors colors;
  final VoidCallback onTap;

  const _ProofAction({
    required this.icon,
    required this.label,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            child: Row(
              children: [
                Icon(icon, size: 20, color: colors.muted),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyLarge?.copyWith(color: colors.accent),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
