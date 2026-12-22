import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/db.dart';
import '../models/models.dart';
import '../providers.dart';
import 'categories.dart';

/// Opens the budget form. Pass [budget] to change an existing one.
Future<void> showBudgetSheet(BuildContext context, {Budget? budget}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _BudgetSheet(budget),
    );

class _BudgetSheet extends ConsumerStatefulWidget {
  final Budget? budget;
  const _BudgetSheet(this.budget);
  @override
  ConsumerState<_BudgetSheet> createState() => _BudgetSheetState();
}

class _BudgetSheetState extends ConsumerState<_BudgetSheet> {
  final _form = GlobalKey<FormState>();
  late final _limit = TextEditingController(
      text: widget.budget == null ? '' : plainAmount(widget.budget!.limit));
  late String? _category = widget.budget?.category;
  bool _tried = false;
  bool _saving = false;

  @override
  void dispose() {
    _limit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _tried = true);
    final valid = _form.currentState!.validate();
    if (!valid || _category == null || _saving) return;
    setState(() => _saving = true);
    try {
      await AppDb.saveBudget(
          Budget(category: _category!, limit: parseCentavos(_limit.text)!), ref.read(monthProvider));
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Not saved. Please try again.')));
      return;
    }
    if (!mounted) return;
    ref.invalidate(budgetsProvider);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final editing = widget.budget != null;
    final existing = ref.watch(budgetsProvider).valueOrNull ?? const <Budget>[];
    final replaces = !editing && existing.any((b) => b.category == _category);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(editing ? '${widget.budget!.category} budget' : 'Add budget', style: theme.textTheme.titleLarge),
          Text('For ${DateFormat.yMMMM().format(ref.watch(monthProvider))}',
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          if (!editing) ...[
            const FieldLabel('Category'),
            CategoryPicker(
              type: 'expense',
              selected: _category,
              showError: _tried,
              onSelected: (c) => setState(() => _category = c),
            ),
          ],
          const SizedBox(height: 24),
          AmountField(controller: _limit, label: 'Monthly limit', autofocus: editing),
          if (replaces)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('$_category already has a budget this month. Saving replaces it.'),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: _saving ? null : _save, child: const Text('Save budget')),
          ),
        ]),
      ),
    );
  }
}

class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spent = ref.watch(spentProvider);
    return MonthPage<List<Budget>>(
      title: 'Budgets',
      value: ref.watch(budgetsProvider),
      onRetry: () => ref.invalidate(budgetsProvider),
      builder: (list) => list.isEmpty
          ? const EmptyState(
              icon: Icons.savings_outlined,
              title: 'No budgets this month',
              message: 'Tap Add budget to set a spending limit for a category and see how much is left.',
            )
          : PageList(bottom: 96, children: [
              for (final b in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _BudgetCard(b, spent: spent[b.category] ?? 0),
                ),
            ]),
    );
  }
}

class _BudgetCard extends ConsumerWidget {
  final Budget b;
  final int spent;
  const _BudgetCard(this.b, {required this.spent});

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final month = ref.read(monthProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    await AppDb.deleteBudget(b.id!);
    container.invalidate(budgetsProvider);
    messenger.showSnackBar(SnackBar(
      content: Text('${b.category} budget removed'),
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () async {
          await AppDb.saveBudget(b, month);
          container.invalidate(budgetsProvider);
        },
      ),
    ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final over = spent > b.limit;
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 16),
      child: Column(children: [
        Row(children: [
          CategoryBadge(b.category, color: over ? expense : income),
          const SizedBox(width: 12),
          Expanded(child: Text(b.category, style: theme.textTheme.titleMedium)),
          IconButton(
            tooltip: 'Edit ${b.category} budget',
            icon: Icon(Icons.edit_outlined, color: scheme.onSurfaceVariant),
            onPressed: () => showBudgetSheet(context, budget: b),
          ),
          IconButton(
            tooltip: 'Remove ${b.category} budget',
            icon: Icon(Icons.delete_outline, color: scheme.onSurfaceVariant),
            onPressed: () => _remove(context, ref),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 8, right: 12),
          child: Column(children: [
            BudgetBar(spent: spent, limit: b.limit),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: Wrap(alignment: WrapAlignment.spaceBetween, spacing: 12, children: [
                Text('${money(spent)} of ${money(b.limit)}',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: scheme.onSurfaceVariant, fontFeatures: moneyFigures)),
                Text(over ? 'Over by ${money(spent - b.limit)}' : '${money(b.limit - spent)} left',
                    style: theme.textTheme.titleSmall
                        ?.copyWith(color: over ? scheme.error : scheme.onSurface, fontFeatures: moneyFigures)),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}
