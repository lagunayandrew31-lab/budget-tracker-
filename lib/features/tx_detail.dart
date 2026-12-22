import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/db.dart';
import '../models/models.dart';
import '../providers.dart';
import 'categories.dart';
import 'split.dart';
import 'top_spend.dart';
import 'transactions.dart';

final _when = DateFormat('EEE, MMM d, y').add_jm();

String receiptText(Tx t) => [
      'Budget Tracker',
      '${t.type == 'income' ? 'Income' : 'Expense'}: ${money(t.amount)}',
      'Category: ${t.category}',
      'Date: ${_when.format(t.date)}',
      'Payment method: ${t.method}',
      if (t.note.isNotEmpty) 'Note: ${t.note}',
    ].join('\n');

class TxDetailScreen extends ConsumerWidget {
  final int id;
  const TxDetailScreen(this.id, {super.key});

  Future<void> _delete(BuildContext context, WidgetRef ref, Tx t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Delete transaction?'),
        content: Text('${t.category}, ${money(t.amount)}. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await AppDb.deleteTx(id);
    if (!context.mounted) return;
    Navigator.pop(context);
    refreshTx(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(txByIdProvider(id));
    final t = value.valueOrNull;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Details'),
        actions: [
          if (t != null) ...[
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () =>
                  Navigator.push(context, MaterialPageRoute(builder: (_) => AddTxScreen(edit: t))),
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(context, ref, t),
            ),
          ],
        ],
      ),
      body: t != null
          ? _Details(t)
          : value.isLoading
              ? const SizedBox()
              : const EmptyState(
                  icon: Icons.error_outline,
                  title: 'This transaction could not be opened',
                  message: 'It may have been deleted. Go back and try again.',
                ),
    );
  }
}

class _Details extends ConsumerWidget {
  final Tx t;
  const _Details(this.t);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final isIncome = t.type == 'income';
    Widget fact(String label, String value) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: MergeSemantics(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: muted),
              Text(value, style: theme.textTheme.bodyLarge),
            ]),
          ),
        );
    return PageList(children: [
      Row(children: [
        CategoryBadge(t.category, color: isIncome ? income : accentPurple),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.category, style: theme.textTheme.titleMedium),
            Text(_when.format(t.date), style: muted),
          ]),
        ),
      ]),
      const SizedBox(height: 16),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text('${isIncome ? '+' : '\u2212'}${money(t.amount)}',
            style: theme.textTheme.headlineLarge?.copyWith(fontFeatures: moneyFigures)),
      ),
      fact('Type', isIncome ? 'Income' : 'Expense'),
      fact(isIncome ? 'Received by' : 'Paid with', t.method),
      if (t.note.isNotEmpty) fact('Note', t.note),
      const SectionBand(),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(isIncome ? 'Remove from income' : 'Remove from expenses'),
        subtitle: const Text('Keeps this record but leaves it out of your totals'),
        value: t.excluded,
        onChanged: (v) async {
          await AppDb.setExcluded(t.id!, v);
          refreshTx(ref);
        },
      ),
      const SizedBox(height: 16),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Action(Icons.copy, 'Copy receipt', income, () async {
          final messenger = ScaffoldMessenger.of(context);
          await Clipboard.setData(ClipboardData(text: receiptText(t)));
          messenger.showSnackBar(const SnackBar(content: Text('Receipt copied. Paste it in any chat.')));
        }),
        if (!isIncome)
          _Action(Icons.call_split, 'Split money', accentPurple,
              () => Navigator.push(context, MaterialPageRoute(builder: (_) => SplitScreen(t)))),
        _Action(Icons.history, 'View history', accentAmber,
            () => openCategoryHistory(context, t.category, t.type)),
      ]),
      SplitSummary(t),
    ]);
  }
}

class _Action extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _Action(this.icon, this.label, this.color, this.onTap);

  @override
  Widget build(BuildContext context) => Expanded(
        child: MergeSemantics(
          child: Semantics(
            button: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(controlRadius),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(children: [
                  IconTile(color: color, size: 48, child: (on) => Icon(icon, color: on)),
                  const SizedBox(height: 8),
                  Text(label, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleSmall),
                ]),
              ),
            ),
          ),
        ),
      );
}
