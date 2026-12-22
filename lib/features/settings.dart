import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/widgets.dart';
import '../data/db.dart';
import '../providers.dart';
import 'assistant.dart';
import 'categories.dart';
import 'legal.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _clearAll(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final scheme = Theme.of(context).colorScheme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Clear all data?'),
        content: const Text('This permanently deletes every transaction, budget, split, person and category you added, '
            'in all months. It cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Delete everything'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    var message = 'All data cleared';
    try {
      await AppDb.clearAll();
      await ref.read(customCategoriesProvider.notifier).clear();
      ref.read(peopleProvider.notifier).clear();
      ref.read(chatProvider.notifier).clear();
    } catch (_) {
      message = 'Some data could not be cleared. Please try again.';
    }
    refreshTx(ref);
    ref.invalidate(budgetsProvider);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget link(IconData icon, String title, Widget page, [String? subtitle]) => ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: PageList(children: [
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Appearance', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                  ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                  ButtonSegment(value: ThemeMode.system, label: Text('System')),
                ],
                selected: {ref.watch(themeProvider)},
                onSelectionChanged: (s) => ref.read(themeProvider.notifier).set(s.first),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Currency', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<Currency>(
                showSelectedIcon: false,
                segments: [
                  for (final c in Currency.values)
                    ButtonSegment(value: c, label: Text('${c.symbol} ${c.name.toUpperCase()}')),
                ],
                selected: {ref.watch(currencyProvider)},
                onSelectionChanged: (s) => ref.read(currencyProvider.notifier).set(s.first),
              ),
            ),
            const SizedBox(height: 8),
            Text('Only the sign changes. Saved amounts are not converted.',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ),
        const SizedBox(height: 12),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: link(Icons.label_outline, 'Categories', const CategoriesScreen(), 'Add or remove your own'),
        ),
        const SizedBox(height: 12),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            link(Icons.lock_outline, 'Privacy policy',
                const LegalScreen(title: 'Privacy policy', sections: privacySections)),
            link(Icons.description_outlined, 'Terms and conditions',
                const LegalScreen(title: 'Terms and conditions', sections: termsSections)),
          ]),
        ),
        const SizedBox(height: 12),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: ListTile(
            leading: const Icon(Icons.delete_forever_outlined),
            title: const Text('Clear all data'),
            subtitle: const Text('Delete every record on this device'),
            iconColor: Theme.of(context).colorScheme.error,
            textColor: Theme.of(context).colorScheme.error,
            onTap: () => _clearAll(context, ref),
          ),
        ),
        const SizedBox(height: 16),
        Text('Version 1.0.0',
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ]),
    );
  }
}
