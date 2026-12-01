import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../data/providers.dart';

/// Shown before export. Tells the user what this export costs and offers VIP
/// when the free exports are used up.
class ExportSheet extends ConsumerWidget {
  final VoidCallback onExport;
  final VoidCallback onUpgrade;
  const ExportSheet({super.key, required this.onExport, required this.onUpgrade});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quota = ref.watch(quotaProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      child: quota.when(
        loading: () => const SizedBox(height: 120, child: Center(child: CircularProgressIndicator())),
        error: (e, _) => const Text('Could not load your exports. Check your connection and try again.'),
        data: (q) {
          final String title = q.isVip
              ? 'Export without watermark'
              : q.canExport
                  ? 'Export with watermark'
                  : 'You are out of free exports';
          final String body = q.isVip
              ? 'VIP: unlimited exports, no watermark.'
              : q.canExport
                  ? '${q.totalRemaining} free export${q.totalRemaining == 1 ? '' : 's'} left. '
                      'Free exports include a small "Raqeeb Edited Editors" mark.'
                  : 'Go VIP for unlimited exports without the watermark.';
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(body, style: const TextStyle(color: Palette.muted, height: 1.4)),
              const SizedBox(height: 20),
              if (q.canExport)
                FilledButton(
                    onPressed: onExport,
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                    child: const Text('Export')),
              if (!q.isVip) ...[
                const SizedBox(height: 10),
                q.canExport
                    ? OutlinedButton(
                        onPressed: onUpgrade,
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                            foregroundColor: Palette.amber,
                            side: const BorderSide(color: Palette.amber)),
                        child: const Text('Go VIP: no watermark'))
                    : FilledButton(
                        onPressed: onUpgrade,
                        style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                            backgroundColor: Palette.amber,
                            foregroundColor: Colors.black),
                        child: const Text('Go VIP')),
              ],
            ],
          );
        },
      ),
    );
  }
}
