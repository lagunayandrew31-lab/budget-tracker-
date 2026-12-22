import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/db.dart';
import '../models/models.dart';
import '../providers.dart';
import 'categories.dart';
import 'search.dart';
import 'tx_detail.dart';

/// One transaction. Opens its details.
class TxTile extends StatelessWidget {
  final Tx t;
  final bool showDate;
  const TxTile(this.t, {super.key, this.showDate = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isIncome = t.type == 'income';
    // With large system text, the amount moves under the name so neither is cut off.
    final stacked = MediaQuery.textScalerOf(context).scale(14) > 18;
    final amount = Text('${isIncome ? '+' : '\u2212'}${money(t.amount)}',
        style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: moneyFigures,
            color: t.excluded ? scheme.onSurfaceVariant : (isIncome ? scheme.primary : scheme.onSurface)));
    final details = [
      if (t.excluded) 'Not counted',
      if (showDate) dayLabel(t.date),
      t.method,
      if (t.note.isNotEmpty) t.note,
    ];
    return InkWell(
      borderRadius: BorderRadius.circular(controlRadius),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TxDetailScreen(t.id!))),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: MergeSemantics(
          child: Row(children: [
            CategoryBadge(t.category, color: isIncome ? income : expense),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.category, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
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
    );
  }
}

void openAddTx(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => const AddTxScreen()));

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});
  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsState();
}

class _TransactionsState extends ConsumerState<TransactionsScreen> {
  String? _type; // null shows both

  @override
  Widget build(BuildContext context) {
    return MonthPage<List<Tx>>(
      title: 'History',
      actions: const [SearchButton()],
      value: ref.watch(txProvider),
      onRetry: () => ref.invalidate(txProvider),
      builder: (all) {
        if (all.isEmpty) {
          return const EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'No transactions this month',
            message: 'Tap Add transaction to record what you spent or earned.',
          );
        }
        final list = all.where((t) => _type == null || t.type == _type).toList();
        // Already sorted newest first, so days come out in order.
        final days = <DateTime, List<Tx>>{};
        for (final t in list) {
          days.putIfAbsent(DateTime(t.date.year, t.date.month, t.date.day), () => []).add(t);
        }
        return PageList(bottom: 96, children: [
          Wrap(spacing: 8, children: [
            for (final (type, label) in const [(null, 'All'), ('expense', 'Expenses'), ('income', 'Income')])
              OptionChip(label: label, selected: _type == type, onTap: () => setState(() => _type = type)),
          ]),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Text(_type == 'income' ? 'No income this month.' : 'No expenses this month.'),
            ),
          for (final day in days.entries) ...[
            FieldLabel(dayLabel(day.key)),
            for (final t in day.value) TxTile(t),
          ],
        ]);
      },
    );
  }
}

/// Adds a transaction, or changes [edit] when given.
class AddTxScreen extends ConsumerStatefulWidget {
  final Tx? edit;
  const AddTxScreen({super.key, this.edit});
  @override
  ConsumerState<AddTxScreen> createState() => _AddTxState();
}

class _AddTxState extends ConsumerState<AddTxScreen> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: widget.edit == null ? '' : plainAmount(widget.edit!.amount));
  late final _note = TextEditingController(text: widget.edit?.note);
  late String _type = widget.edit?.type ?? 'expense';
  late String? _category = widget.edit?.category;
  late String _method = widget.edit?.method ?? paymentMethods.first;
  late DateTime _date = widget.edit?.date ?? DateTime.now();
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
      final tx = Tx(
          id: widget.edit?.id,
          type: _type,
          amount: cents,
          category: _category!,
          method: _method,
          note: _note.text.trim(),
          date: _date,
          excluded: widget.edit?.excluded ?? false);
      await (widget.edit == null ? AppDb.insertTx(tx) : AppDb.updateTx(tx));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Not saved. Please try again.')));
      if (mounted) setState(() => _saving = false);
      return;
    }
    if (!mounted) return;
    // Show the month the transaction belongs to, so it is visible after saving.
    ref.read(monthProvider.notifier).state = DateTime(_date.year, _date.month);
    refreshTx(ref);
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(content: Text(widget.edit == null ? 'Added ${money(cents)} to $_category' : 'Changes saved')));
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final label = dayLabel(_date);
    final otherDay = label != 'Today' && label != 'Yesterday';
    return Scaffold(
      appBar: AppBar(title: Text(widget.edit == null ? 'Add transaction' : 'Edit transaction')),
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
              AmountField(controller: _amount, label: 'Amount', autofocus: widget.edit == null),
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
                    child: Text(widget.edit != null
                        ? 'Save changes'
                        : _type == 'income'
                            ? 'Save income'
                            : 'Save expense'),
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
