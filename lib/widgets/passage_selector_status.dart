import 'package:material_ui/material_ui.dart';

/// Keeps the current selector route and its back button available during reloads.
class PassageSelectorStatus extends StatelessWidget {
  final String title;
  final String? message;
  final VoidCallback? onRetry;

  const PassageSelectorStatus({
    super.key,
    required this.title,
    this.message,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (message == null)
                const CircularProgressIndicator(
                  strokeWidth: 1.5,
                  semanticsLabel: 'Loading passage',
                )
              else
                Text(message!, textAlign: TextAlign.center),
              if (onRetry != null) ...[
                const SizedBox(height: 16),
                FilledButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
