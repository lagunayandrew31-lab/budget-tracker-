import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/widgets.dart';
import '../data/db.dart';
import '../models/models.dart';
import '../providers.dart';
import 'categories.dart';

class TxTile extends StatelessWidget {
  final Tx t;
  final bool showDate;
  final VoidCallback? onDelete;
  const TxTile(this.t, {super.key, this.showDate = false, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final income = t.type == 'income';
    // With large system text, the amount moves under the name so neither is cut off.
    final stacked = MediaQuery.textScalerOf(context).scale(14) > 18;
    final amount = Text('${income ? '+' : '\u2212'}${money(t.amount)}',
        style: theme.textTheme.titleSmall
            ?.copyWith(fontFeatures: moneyFigures, color: income ? scheme.primary : scheme.onSurface));
    final details = [if (showDate) dayLabel(t.date), t.method, if (t.note.isNotEmpty) t.note];
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, onDelete == null ? 16 : 4, 8),
      child: Row(children: [
        Expanded(
          child: MergeSemantics(
            child: Row(children: [
              CategoryBadge(t.category),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.category,
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
                  if (stacked) amount,
                  Text(details.join(' \u00B7 '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                ]),
              ),
              if (!stacked) ...[const SizedBox(width: 12), amount],
            ]),
          ),
        ),
        if (onDelete != null)
          IconButton(
            tooltip: 'Delete ${t.category} transaction',
            icon: Icon(Icons.delete_outline, color: scheme.onSurfaceVariant),
            onPressed: onDelete,
          ),
      ]),
    );
  }
}

void openAddTx(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => const AddTxScreen()));

class TransactionsScreen extends ConsumerWidget {
  const TransactionsScreen({super.key});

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
    if (ok == true) {
      await AppDb.deleteTx(t.id!);
      ref.invalidate(txProvider);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MonthPage<List<Tx>>(
      title: 'History',
      value: ref.watch(txProvider),
      onRetry: () => ref.invalidate(txProvider),
      builder: (list) {
        if (list.isEmpty) {
          return const EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'No transactions this month',
            message: 'Tap Add transaction to record what you spent or earned.',
          );
        }
        // Already sorted newest first, so days come out in order.
        final days = <DateTime, List<Tx>>{};
        for (final t in list) {
          days.putIfAbsent(DateTime(t.date.year, t.date.month, t.date.day), () => []).add(t);
        }
        return PageList(bottom: 96, children: [
          for (final day in days.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
              child: Semantics(
                  header: true, child: Text(dayLabel(day.key), style: Theme.of(context).textTheme.titleSmall)),
            ),
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                  children: [for (final t in day.value) TxTile(t, onDelete: () => _delete(context, ref, t))]),
            ),
          ],
        ]);
      },
    );
  }
}

class AddTxScreen extends ConsumerStatefulWidget {
  const AddTxScreen({super.key});
  @override
  ConsumerState<AddTxScreen> createState() => _AddTxState();
}

class _AddTxState extends ConsumerState<AddTxScreen> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String _type = 'expense';
  String? _category;
  String _method = paymentMethods.first;
  DateTime _date = DateTime.now();
  bool _tried = false;
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final p = await showDatePicker(
        context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (p != null) _setDay(p);
  }

  void _setDay(DateTime d) =>
      setState(() => _date = DateTime(d.year, d.month, d.day, _date.hour, _date.minute));

  Future<void> _save() async {
    setState(() => _tried = true);
    final valid = _form.currentState!.validate();
    if (!valid || _category == null || _saving) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final cents = parseCentavos(_amount.text)!;
    try {
      await AppDb.insertTx(Tx(
          type: _type, amount: cents, category: _category!, method: _method, note: _note.text.trim(), date: _date));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Not saved. Please try again.')));
      if (mounted) setState(() => _saving = false);
      return;
    }
    if (!mounted) return;
    // Show the month the transaction belongs to, so it is visible after saving.
    ref.read(monthProvider.notifier).state = DateTime(_date.year, _date.month);
    ref.invalidate(txProvider);
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(content: Text('Added ${money(cents)} to $_category')));
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final label = dayLabel(_date);
    final otherDay = label != 'Today' && label != 'Yesterday';
    return Scaffold(
      appBar: AppBar(title: const Text('Add transaction')),
      body: Form(
        key: _form,
        child: Column(children: [
          Expanded(
            child: PageList(children: [
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'expense', label: Text('Expense')),
                    ButtonSegment(value: 'income', label: Text('Income')),
                  ],
                  selected: {_type},
                  onSelectionChanged: (s) => setState(() {
                    _type = s.first;
                    _category = null;
                    _tried = false;
                  }),
                ),
              ),
              const SizedBox(height: 24),
              AmountField(controller: _amount, label: 'Amount', autofocus: true),
              const FieldLabel('Category'),
              CategoryPicker(
                type: _type,
                selected: _category,
                showError: _tried,
                onSelected: (c) => setState(() => _category = c),
              ),
              const FieldLabel('Date'),
              Wrap(spacing: 8, runSpacing: 4, children: [
                OptionChip(label: 'Today', selected: label == 'Today', onTap: () => _setDay(now)),
                OptionChip(label: 'Yesterday', selected: label == 'Yesterday', onTap: () => _setDay(yesterday)),
                OptionChip(
                  label: otherDay ? label : 'Pick a date',
                  avatar: (c) => Icon(Icons.calendar_today, size: 16, color: c),
                  selected: otherDay,
                  onTap: _pickDate,
                ),
              ]),
              FieldLabel(_type == 'income' ? 'Received by' : 'Paid with'),
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final m in paymentMethods)
                  OptionChip(label: m, selected: m == _method, onTap: () => setState(() => _method = m)),
              ]),
              const SizedBox(height: 24),
              TextFormField(
                controller: _note,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
            ]),
          ),
          // Stays in reach above the keyboard.
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_type == 'income' ? 'Save income' : 'Save expense'),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
