import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/preferences.dart';
import '../data/saved_verses_provider.dart';
import '../models/book.dart';
import '../models/language.dart';
import '../models/saved_verse.dart';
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
    final apiKey = ref.watch(openAiApiKeyProvider);
    final esvApiKey = ref.watch(esvApiKeyProvider);
    final premiumEnabled = ref.watch(premiumEnabledProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('More'),
        actions: [
          IconButton(
            icon: Icon(Icons.tune_rounded, size: 20, color: colors.muted),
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
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: colors.text,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: Text(
                      'A',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        color: colors.background,
                        fontFamily: 'NotoSerifSC',
                      ),
                    ),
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
                      'Learn languages through the Bible',
                      style: TextStyle(fontSize: 13, color: colors.muted),
                    ),
                  ],
                ),
              ],
            ),
          ),

          _SectionLabel(label: 'LIBRARY', colors: colors),
          _ActionTile(
            icon: Icons.bookmark_rounded,
            label: 'Saved Verses',
            subtitle: savedVerses.isEmpty
                ? 'None saved yet'
                : '${savedVerses.length} saved',
            colors: colors,
            onTap: savedVerses.isEmpty
                ? null
                : () => _showSavedVerses(context, colors, savedVerses),
          ),

          _SectionLabel(label: 'AI FEATURES', colors: colors),
          _ActionTile(
            icon: Icons.auto_awesome_outlined,
            label: 'OpenAI API Key',
            subtitle: apiKey.isEmpty
                ? 'Not set — tap to add'
                : 'Set (tap to change)',
            colors: colors,
            onTap: () => _showApiKeyDialog(context, ref, colors, apiKey),
          ),
          _ActionTile(
            icon: Icons.menu_book_outlined,
            label: 'ESV API Key',
            subtitle: esvApiKey.isEmpty
                ? 'Not set — tap to add'
                : 'Set (tap to change)',
            colors: colors,
            onTap: () => _showEsvApiKeyDialog(context, ref, colors, esvApiKey),
          ),
          SwitchListTile.adaptive(
            value: premiumEnabled,
            onChanged: (value) {
              ref.read(premiumEnabledProvider.notifier).state = value;
            },
            activeThumbColor: colors.text,
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            title: Text(
              'Premium Features',
              style: TextStyle(
                fontSize: 15,
                color: colors.text,
                fontWeight: FontWeight.w500,
              ),
            ),
            subtitle: Text(
              'Temporary toggle for locked premium features, including ESV access',
              style: TextStyle(fontSize: 13, color: colors.muted),
            ),
          ),

          _SectionLabel(label: 'SUPPORT', colors: colors),
          _ActionTile(
            icon: Icons.favorite_outline_rounded,
            label: 'Donate',
            subtitle: 'Support the project',
            colors: colors,
            onTap: () => _stub(context, 'Donate'),
          ),
          _ActionTile(
            icon: Icons.share_outlined,
            label: 'Share App',
            colors: colors,
            onTap: () {
              HapticFeedback.lightImpact();
              // TODO: wire up share_plus
              _stub(context, 'Share');
            },
          ),
          _ActionTile(
            icon: Icons.star_outline_rounded,
            label: 'Rate on App Store',
            colors: colors,
            onTap: () => _stub(context, 'Rate'),
          ),

          _SectionLabel(label: 'ABOUT', colors: colors),
          _ActionTile(
            icon: Icons.workspace_premium_outlined,
            label: 'Acknowledgements',
            subtitle: 'Data sources & licences',
            colors: colors,
            onTap: () => _showAcknowledgements(context, colors),
          ),

          _SectionLabel(label: 'LEGAL', colors: colors),
          _ActionTile(
            icon: Icons.privacy_tip_outlined,
            label: 'Privacy Policy',
            colors: colors,
            onTap: () => _stub(context, 'Privacy Policy'),
          ),

          const SizedBox(height: 48),
          Center(
            child: Text(
              'Version 1.0.0',
              style: TextStyle(fontSize: 12, color: colors.verseNumber),
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  void _showApiKeyDialog(
    BuildContext context,
    WidgetRef ref,
    AppColors colors,
    String current,
  ) {
    final ctrl = TextEditingController(text: current);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text(
          'OpenAI API Key',
          style: TextStyle(
            color: colors.text,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Used for AI explanations, sentence breakdowns, and translations. Never sent anywhere except api.openai.com.',
              style: TextStyle(fontSize: 13, color: colors.muted, height: 1.4),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: ctrl,
              autofocus: true,
              obscureText: true,
              style: TextStyle(fontSize: 14, color: colors.text),
              decoration: InputDecoration(
                hintText: 'sk-ant-...',
                hintStyle: TextStyle(color: colors.muted),
                enabledBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: colors.border),
                  borderRadius: BorderRadius.circular(8),
                ),
                focusedBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: colors.muted),
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Cancel', style: TextStyle(color: colors.muted)),
          ),
          if (current.isNotEmpty)
            TextButton(
              onPressed: () {
                ref.read(openAiApiKeyProvider.notifier).state = '';
                Navigator.of(ctx).pop();
              },
              child: Text('Remove', style: TextStyle(color: colors.muted)),
            ),
          TextButton(
            onPressed: () {
              final key = ctrl.text.trim();
              if (key.isNotEmpty) {
                ref.read(openAiApiKeyProvider.notifier).state = key;
              }
              Navigator.of(ctx).pop();
            },
            child: Text(
              'Save',
              style: TextStyle(color: colors.text, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  void _stub(BuildContext context, String action) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$action — coming soon'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showSavedVerses(
    BuildContext context,
    AppColors colors,
    List<SavedVerse> verses,
  ) {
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
          verses: verses,
          targetLang: ref.read(targetLanguageProvider),
          onTap: (v) {
            Navigator.of(sheetContext, rootNavigator: true).pop();
            context.push('/bible/book/${v.bookAbbr}/${v.chapter}/${v.verse}');
          },
          onRemove: (v) => ref.read(savedVersesProvider.notifier).toggle(v),
        ),
      ),
    );
  }

  void _showEsvApiKeyDialog(
    BuildContext context,
    WidgetRef ref,
    AppColors colors,
    String current,
  ) {
    final ctrl = TextEditingController(text: current);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text(
          'ESV API Key',
          style: TextStyle(
            color: colors.text,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Used for live ESV passage and search requests against api.esv.org. Keep premium enabled if you want ESV available in the reader.',
              style: TextStyle(fontSize: 13, color: colors.muted, height: 1.4),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: ctrl,
              autofocus: true,
              obscureText: true,
              style: TextStyle(fontSize: 14, color: colors.text),
              decoration: InputDecoration(
                hintText: 'ESV API key',
                hintStyle: TextStyle(color: colors.muted),
                enabledBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: colors.border),
                  borderRadius: BorderRadius.circular(8),
                ),
                focusedBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: colors.muted),
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Cancel', style: TextStyle(color: colors.muted)),
          ),
          if (current.isNotEmpty)
            TextButton(
              onPressed: () {
                ref.read(esvApiKeyProvider.notifier).state = '';
                Navigator.of(ctx).pop();
              },
              child: Text('Remove', style: TextStyle(color: colors.muted)),
            ),
          TextButton(
            onPressed: () {
              final key = ctrl.text.trim();
              if (key.isNotEmpty) {
                ref.read(esvApiKeyProvider.notifier).state = key;
              }
              Navigator.of(ctx).pop();
            },
            child: Text('Save', style: TextStyle(color: colors.text)),
          ),
        ],
      ),
    );
  }

  void _showAcknowledgements(BuildContext context, AppColors colors) {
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

  String get _ref {
    final meta = bookMetaForAbbr(saved.bookAbbr);
    final name = meta.titleFor(targetLang);
    return '$name ${saved.chapter}:${saved.verse}';
  }

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: ValueKey('${saved.bookAbbr}-${saved.chapter}-${saved.verse}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: Colors.red.withAlpha(180),
        child: const Icon(Icons.delete_outline, color: Colors.white, size: 20),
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
              Icon(Icons.bookmark_rounded, size: 16, color: colors.muted),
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
              Icon(Icons.chevron_right, size: 18, color: colors.verseNumber),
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
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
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
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.divider, width: 0.5)),
        ),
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
              Icon(Icons.chevron_right, size: 18, color: colors.verseNumber),
          ],
        ),
      ),
    );
  }
}

// ── Acknowledgements sheet ────────────────────────────────────────────────────

class _AcknowledgementsSheet extends StatelessWidget {
  final ScrollController scrollController;
  final AppColors colors;

  const _AcknowledgementsSheet({
    required this.scrollController,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    const items = [
      (
        '和合本圣经 (CUV 1919)',
        'Chinese Union Version — 中文和合本\nPublic domain. First published 1919.',
        Icons.menu_book_outlined,
      ),
      (
        'King James Version (KJV)',
        'The Authorised Version, 1611.\nPublic domain.',
        Icons.menu_book_outlined,
      ),
      (
        'Berean Standard Bible (BSB)',
        'Public domain. Official text from BereanBible.com. Dedicated to the public domain on 30 April 2023.',
        Icons.menu_book_outlined,
      ),
      (
        'American Standard Version (ASV)',
        'Public domain 1901 text from eBible.org verse-per-line distribution.',
        Icons.menu_book_outlined,
      ),
      (
        'Douay-Rheims (DRA)',
        'Public domain Challoner 1899 edition from eBible.org verse-per-line distribution.',
        Icons.menu_book_outlined,
      ),
      (
        'English Standard Version (ESV)',
        'Delivered live from the official Crossway ESV API for non-commercial use. Copyright notice and attribution required. ESV Text Edition: 2025.',
        Icons.workspace_premium_outlined,
      ),
      (
        'Ancient Greek Bible Texts',
        'Brenton Septuagint and Robinson-Pierpont Byzantine NT via eBible.org public-domain distributions.',
        Icons.menu_book_outlined,
      ),
      (
        'Kaikki Ancient Greek Dictionary',
        'Ancient Greek lexicon export from Kaikki/Wiktionary, compacted into offline OT and NT lookup indices for this app.',
        Icons.translate_outlined,
      ),
      (
        'CC-CEDICT',
        'Chinese–English dictionary maintained by MDBG.\nLicensed under CC BY-SA 4.0.',
        Icons.translate_outlined,
      ),
      (
        'NotoSansSC & NotoSerifSC',
        'Google Noto Fonts — CJK Simplified Chinese.\nLicensed under the SIL Open Font Licence 1.1.',
        Icons.text_fields_outlined,
      ),
    ];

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
          ...items.map((item) {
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
        ],
      ),
    );
  }
}

// ── Saved verses sheet ────────────────────────────────────────────────────────

class _SavedVersesSheet extends StatelessWidget {
  final ScrollController scrollController;
  final AppColors colors;
  final List<SavedVerse> verses;
  final TargetLanguage targetLang;
  final void Function(SavedVerse) onTap;
  final void Function(SavedVerse) onRemove;

  const _SavedVersesSheet({
    required this.scrollController,
    required this.colors,
    required this.verses,
    required this.targetLang,
    required this.onTap,
    required this.onRemove,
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
              'Saved Verses',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.text,
              ),
            ),
          ),
          Divider(height: 0.5, thickness: 0.5, color: colors.border),
          ...verses.map(
            (v) => _SavedVerseTile(
              saved: v,
              colors: colors,
              targetLang: targetLang,
              onTap: () => onTap(v),
              onRemove: () => onRemove(v),
            ),
          ),
        ],
      ),
    );
  }
}
