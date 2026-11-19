import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:go_router/go_router.dart';

import '../data/preferences.dart';
import '../data/saved_verses_provider.dart';
import '../models/book.dart';
import '../models/language.dart';
import '../models/saved_verse.dart';
import '../services/native_list_sheet.dart';
import '../theme/app_theme.dart';
import '../widgets/settings_sheet.dart';

class MoreScreen extends ConsumerStatefulWidget {
  const MoreScreen({super.key});

  @override
  ConsumerState<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends ConsumerState<MoreScreen> {
  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final savedVerses = ref.watch(savedVersesProvider);
    final aiProvider = ref.watch(aiProviderProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('More'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: Icon(
              CupertinoIcons.slider_horizontal_3,
              size: 20,
              color: colors.muted,
            ),
            onPressed: () => showSettingsSheet(context),
          ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(0.5),
          child: Divider(height: 0.5, thickness: 0.5, color: colors.border),
        ),
      ),
      body: ListView(
        children: [
          // App header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.asset(
                    'assets/images/app_icon.png',
                    width: 60,
                    height: 60,
                    semanticLabel: 'Acquiro app icon',
                  ),
                ),
                const SizedBox(width: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Acquiro',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: colors.text,
                      ),
                    ),
                    Text(
                      'Learn languages with the Bible',
                      style: TextStyle(fontSize: 13, color: colors.muted),
                    ),
                  ],
                ),
              ],
            ),
          ),

          _Group(
            label: 'LIBRARY',
            colors: colors,
            children: [
              _ActionTile(
                icon: CupertinoIcons.bookmark_fill,
                label: 'Saved Verses',
                subtitle: savedVerses.isEmpty
                    ? 'None saved yet'
                    : '${savedVerses.length} saved',
                colors: colors,
                onTap: () => _showSavedVerses(context, colors),
              ),
            ],
          ),
          _Group(
            label: 'LEARNING TOOLS',
            colors: colors,
            children: [
              _ActionTile(
                icon: CupertinoIcons.sparkles,
                label: 'AI API',
                subtitle: aiProvider.label,
                colors: colors,
                onTap: () => context.push('/more/ai-api'),
              ),
              _ActionTile(
                icon: CupertinoIcons.speaker_2,
                label: 'Audio',
                subtitle: 'Word pronunciation and voice',
                colors: colors,
                onTap: () => context.push('/more/audio'),
              ),
            ],
          ),
          _Group(
            label: 'ABOUT',
            colors: colors,
            children: [
              _ActionTile(
                icon: CupertinoIcons.rosette,
                label: 'Acknowledgements',
                subtitle: 'Data sources & licences',
                colors: colors,
                onTap: () => _showAcknowledgements(context, colors),
              ),
            ],
          ),
          _Group(
            label: 'LEGAL',
            colors: colors,
            children: [
              _ActionTile(
                icon: CupertinoIcons.hand_raised,
                label: 'Privacy Policy',
                colors: colors,
                onTap: () => context.push('/more/privacy'),
              ),
            ],
          ),
          const SizedBox(height: 48),
          Center(
            child: FutureBuilder<PackageInfo>(
              future: PackageInfo.fromPlatform(),
              builder: (context, snapshot) {
                final info = snapshot.data;
                return Text(
                  info == null
                      ? ''
                      : 'Version ${info.version} (${info.buildNumber})',
                  style: TextStyle(fontSize: 13, color: colors.muted),
                );
              },
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  void _showSavedVerses(BuildContext context, AppColors colors) {
    if (useNativeSheets) {
      _showNativeSavedVerses();
      return;
    }
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        initialChildSize: 0.55,
        minChildSize: 0.3,
        maxChildSize: 0.85,
        expand: false,
        snap: true,
        snapSizes: const [0.55, 0.85],
        builder: (sheetContext, controller) => _SavedVersesSheet(
          scrollController: controller,
          colors: colors,
          onTap: (v) {
            Navigator.of(sheetContext, rootNavigator: true).pop();
            context.push('/bible/book/${v.bookAbbr}/${v.chapter}/${v.verse}');
          },
        ),
      ),
    );
  }

  Future<void> _showNativeSavedVerses() async {
    final notifier = ref.read(savedVersesProvider.notifier);
    final removed = <String, (SavedVerse, int)>{};
    String idOf(SavedVerse v) => '${v.bookAbbr} ${v.chapter}:${v.verse}';
    SavedVerse? find(String id) =>
        ref.read(savedVersesProvider).where((v) => idOf(v) == id).firstOrNull;
    List<NativeListRow> rows(List<SavedVerse> verses) => [
      for (final v in verses)
        NativeListRow(
          id: idOf(v),
          title: _savedVerseRef(v, ref.read(targetLanguageProvider)),
          subtitle: v.text,
          tappable: true,
          deletable: true,
        ),
    ];
    final sync = ref.listenManual(
      savedVersesProvider,
      (_, verses) => NativeListSheet.update(rows(verses)),
    );
    final result = await NativeListSheet.show(
      context,
      title: 'Saved verses',
      rows: rows(ref.read(savedVersesProvider)),
      emptyText: 'No saved verses yet. Hold a verse, then choose Save verse.',
      subtitleLines: 3,
      onDelete: (id) {
        final v = find(id);
        if (v != null) removed[id] = (v, notifier.remove(v));
      },
      onUndo: (id) {
        if (removed.remove(id) case (final v, final index)) {
          notifier.restore(v, index);
        }
      },
    );
    sync.close();
    if (result case NativeListSelected(:final id) when mounted) {
      final v = find(id);
      if (v != null) {
        context.push('/bible/book/${v.bookAbbr}/${v.chapter}/${v.verse}');
      }
    }
  }

  Future<void> _showAcknowledgements(
    BuildContext context,
    AppColors colors,
  ) async {
    if (useNativeSheets) {
      final result = await NativeListSheet.show(
        context,
        title: 'Acknowledgements',
        rows: [
          for (final (title, body, _) in _acknowledgements)
            NativeListRow(id: title, title: title, subtitle: body),
          const NativeListRow(
            id: 'license',
            title: 'Make Me a Hanzi license',
            tappable: true,
          ),
        ],
      );
      if (result is NativeListSelected && context.mounted) {
        _showHanziLicense(context);
      }
      return;
    }
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.55,
        minChildSize: 0.3,
        maxChildSize: 0.85,
        expand: false,
        snap: true,
        snapSizes: const [0.55, 0.85],
        builder: (context, controller) => _AcknowledgementsSheet(
          scrollController: controller,
          colors: colors,
        ),
      ),
    );
  }
}

// ── Saved verse tile ──────────────────────────────────────────────────────────

String _savedVerseRef(SavedVerse saved, TargetLanguage lang) =>
    '${bookMetaForAbbr(saved.bookAbbr).titleFor(lang)} '
    '${saved.chapter}:${saved.verse}';

class _SavedVerseTile extends StatelessWidget {
  final SavedVerse saved;
  final AppColors colors;
  final TargetLanguage targetLang;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  const _SavedVerseTile({
    required this.saved,
    required this.colors,
    required this.targetLang,
    required this.onTap,
    required this.onRemove,
  });

  String get _ref => _savedVerseRef(saved, targetLang);

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: ValueKey('${saved.bookAbbr}-${saved.chapter}-${saved.verse}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: Colors.red.withAlpha(180),
        child: const Icon(CupertinoIcons.trash, color: Colors.white, size: 20),
      ),
      onDismissed: (_) => onRemove(),
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: colors.divider, width: 0.5),
            ),
          ),
          child: Row(
            children: [
              Icon(CupertinoIcons.bookmark_fill, size: 16, color: colors.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _ref,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                        color: colors.muted,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      saved.text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        color: colors.text,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Remove $_ref from saved verses',
                onPressed: onRemove,
                icon: Icon(CupertinoIcons.minus_circle, color: colors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Section label ─────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String label;
  final AppColors colors;

  const _SectionLabel({required this.label, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Padding(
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
        _SectionLabel(label: label, colors: colors),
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

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final AppColors colors;
  final VoidCallback? onTap;

  const _ActionTile({
    required this.icon,
    required this.label,
    this.subtitle,
    required this.colors,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(fontSize: 16, color: colors.text),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: TextStyle(fontSize: 12, color: colors.muted),
                      ),
                  ],
                ),
              ),
              if (onTap != null)
                Icon(
                  CupertinoIcons.chevron_right,
                  size: 18,
                  color: colors.verseNumber,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Acknowledgements sheet ────────────────────────────────────────────────────

const _acknowledgements = [
  (
    '和合本圣经 (CUV 1919)',
    'Chinese Union Version — 中文和合本\nPublic domain. First published 1919.',
    CupertinoIcons.book,
  ),
  (
    'King James Version (KJV)',
    'The Authorised Version, 1611.\nPublic domain.',
    CupertinoIcons.book,
  ),
  (
    'Berean Standard Bible (BSB)',
    'Public domain. Official text from BereanBible.com. Dedicated to the public domain on 30 April 2023.',
    CupertinoIcons.book,
  ),
  (
    'American Standard Version (ASV)',
    'Public domain 1901 text from eBible.org verse-per-line distribution.',
    CupertinoIcons.book,
  ),
  (
    'Douay-Rheims (DRA)',
    'Public domain Challoner 1899 edition from eBible.org verse-per-line distribution.',
    CupertinoIcons.book,
  ),
  (
    'Ancient Greek Bible Texts',
    'Brenton Septuagint and Robinson-Pierpont Byzantine NT via eBible.org public-domain distributions.',
    CupertinoIcons.book,
  ),
  (
    'STEP Bible Greek Dictionary',
    'Primary Greek definitions: STEP Bible TBESG, based on work at Tyndale House, Cambridge. CC BY 4.0. www.stepbible.org. Converted to plain text and indexed by unambiguous headwords; Kaikki word forms connect inflections to headwords.',
    CupertinoIcons.globe,
  ),
  (
    'Kaikki Ancient Greek Dictionary',
    'Fallback definitions and word forms from Kaikki/Wiktionary. CC BY-SA 4.0. Compacted into offline OT and NT indices. Sources: kaikki.org and en.wiktionary.org. Adapted dictionary data retains CC BY-SA 4.0 licensing.',
    CupertinoIcons.globe,
  ),
  (
    'CC-CEDICT',
    'Chinese–English dictionary maintained by MDBG.\nLicensed under CC BY-SA 4.0.',
    CupertinoIcons.globe,
  ),
  (
    'Make Me a Hanzi',
    'Chinese character component data. Licensed under LGPL 3.0 or later.\nhttps://github.com/skishore/makemeahanzi',
    CupertinoIcons.globe,
  ),
  (
    'NotoSansSC & NotoSerifSC',
    'Google Noto Fonts — CJK Simplified Chinese.\nLicensed under the SIL Open Font Licence 1.1.',
    CupertinoIcons.textformat,
  ),
];

Future<void> _showHanziLicense(BuildContext context) async {
  final notices = await Future.wait(
    ['SOURCE.txt', 'COPYING', 'LGPL', 'GPL'].map(
      (file) => rootBundle.loadString('assets/data/character_components/$file'),
    ),
  );
  if (!context.mounted) return;
  showLicensePage(
    context: context,
    applicationName: 'Make Me a Hanzi',
    applicationLegalese: notices.join('\n\n'),
  );
}

class _AcknowledgementsSheet extends StatelessWidget {
  final ScrollController scrollController;
  final AppColors colors;

  const _AcknowledgementsSheet({
    required this.scrollController,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: colors.surface,
      child: ListView(
        controller: scrollController,
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).padding.bottom + 24,
        ),
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Text(
              'Acknowledgements',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.text,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Text(
              'Acquiro is built on the shoulders of these open resources.',
              style: TextStyle(fontSize: 14, color: colors.muted, height: 1.5),
            ),
          ),
          Divider(height: 0.5, thickness: 0.5, color: colors.border),
          ..._acknowledgements.map((item) {
            final (title, body, icon) = item;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: colors.divider, width: 0.5),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(icon, size: 20, color: colors.muted),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: colors.text,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          body,
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.muted,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
          TextButton(
            onPressed: () => _showHanziLicense(context),
            child: const Text('Make Me a Hanzi license'),
          ),
        ],
      ),
    );
  }
}

// ── Saved verses sheet ────────────────────────────────────────────────────────

class _SavedVersesSheet extends ConsumerWidget {
  final ScrollController scrollController;
  final AppColors colors;
  final void Function(SavedVerse) onTap;

  const _SavedVersesSheet({
    required this.scrollController,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final verses = ref.watch(savedVersesProvider);
    final targetLang = ref.watch(targetLanguageProvider);
    return ScaffoldMessenger(
      child: Scaffold(
        backgroundColor: colors.surface,
        body: Builder(
          builder: (context) => Container(
            color: colors.surface,
            child: ListView(
              controller: scrollController,
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).padding.bottom + 24,
              ),
              children: [
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 4),
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Text(
                    'Saved Verses',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: colors.text,
                    ),
                  ),
                ),
                Divider(height: 0.5, thickness: 0.5, color: colors.border),
                if (verses.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No saved verses yet. Hold a verse, then choose Save verse.',
                      style: TextStyle(color: colors.text, fontSize: 16),
                    ),
                  ),
                ...verses.map(
                  (v) => _SavedVerseTile(
                    saved: v,
                    colors: colors,
                    targetLang: targetLang,
                    onTap: () => onTap(v),
                    onRemove: () {
                      final notifier = ref.read(savedVersesProvider.notifier);
                      final index = notifier.remove(v);
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(
                            content: const Text('Verse removed'),
                            action: SnackBarAction(
                              label: 'Undo',
                              onPressed: () => notifier.restore(v, index),
                            ),
                          ),
                        );
                    },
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
