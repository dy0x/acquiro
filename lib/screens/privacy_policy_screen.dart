import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import '../widgets/platform_skin.dart';

class PrivacyPolicyScreen extends StatefulWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  State<PrivacyPolicyScreen> createState() => _PrivacyPolicyScreenState();
}

class _PrivacyPolicyScreenState extends State<PrivacyPolicyScreen> {
  late final Future<String> _policy = rootBundle.loadString(
    'assets/legal/privacy_policy.txt',
  );

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy Policy')),
      body: FutureBuilder<String>(
        future: _policy,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text(
                'Unable to load the privacy policy. Please reopen this screen.',
                style: TextStyle(color: colors.text),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: SkinSpinner());
          }
          final paragraphs = snapshot.data!.trim().split('\n\n');
          return SelectionArea(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
              itemCount: paragraphs.length,
              itemBuilder: (context, index) {
                final text = paragraphs[index];
                final heading =
                    index != 1 && !text.contains('\n') && !text.endsWith('.');
                return Padding(
                  padding: EdgeInsets.only(bottom: heading ? 8 : 20),
                  child: Text(
                    text,
                    style: TextStyle(
                      color: index == 1 ? colors.muted : colors.text,
                      fontSize: index == 0 ? 22 : (heading ? 17 : 15),
                      fontWeight: heading ? FontWeight.w600 : FontWeight.w400,
                      height: 1.5,
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
