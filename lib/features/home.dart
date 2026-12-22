import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../models/models.dart';
import '../providers.dart';
import 'budgets.dart';
import 'transactions.dart';

class HomeScreen extends ConsumerWidget {
  final VoidCallback onSeeAll;
  const HomeScreen({super.key, required this.onSeeAll});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final budget =
        ref.watch(budgetsProvider).maybeWhen(data: (b) => b.fold<int>(0, (a, x) => a + x.limit), orElse: () => 0);
    final theme = Theme.of(context);
    return MonthPage<List<Tx>>(
      title: 'Budget Tracker',
      value: ref.watch(txProvider),
      onRetry: () => ref.invalidate(txProvider),
      builder: (list) {
        final expense = total(list, 'expense');
        return PageList(bottom: 96, children: [
          _Balance(income: total(list, 'income'), expense: expense),
          const SizedBox(height: 12),
          _MonthlyBudget(spent: expense, limit: budget),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: Semantics(
                  header: true, child: Text('Recent transactions', style: theme.textTheme.titleMedium)),
            ),
            if (list.isNotEmpty) TextButton(onPressed: onSeeAll, child: const Text('See all')),
          ]),
          const SizedBox(height: 8),
          if (list.isEmpty)
            const Panel(
              child: EmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'Nothing recorded this month',
                message: 'Tap Add transaction to record your first expense.',
              ),
            )
          else
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [for (final t in list.take(5)) TxTile(t, showDate: true)]),
            ),
        ]);
      },
    );
  }
}

class _Balance extends StatelessWidget {
  final int income, expense;
  const _Balance({required this.income, required this.expense});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final on = theme.colorScheme.onPrimaryContainer;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: theme.colorScheme.primaryContainer, borderRadius: BorderRadius.circular(panelRadius)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Balance this month', style: theme.textTheme.bodyMedium?.copyWith(color: on)),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(money(income - expense),
              style: theme.textTheme.headlineLarge?.copyWith(color: on, fontFeatures: moneyFigures)),
        ),
        const SizedBox(height: 20),
        Row(children: [
          Expanded(child: _Stat(Icons.south_west, 'Income', income, on)),
          const SizedBox(width: 16),
          Expanded(child: _Stat(Icons.north_east, 'Expenses', expense, on)),
        ]),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String label;
  final int amount;
  final Color color;
  const _Stat(this.icon, this.label, this.amount, this.color);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 4),
          Flexible(child: Text(label, style: text.bodySmall?.copyWith(color: color))),
        ]),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(money(amount), style: text.titleMedium?.copyWith(color: color, fontFeatures: moneyFigures)),
        ),
      ]),
    );
  }
}

class _MonthlyBudget extends StatelessWidget {
  final int spent, limit;
  const _MonthlyBudget({required this.spent, required this.limit});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant, fontFeatures: moneyFigures);
    final over = spent > limit;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Monthly budget', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        if (limit == 0) ...[
          Text('Set a limit for a category to see how much you have left to spend.', style: muted),
          const SizedBox(height: 12),
          FilledButton.tonal(onPressed: () => showBudgetSheet(context), child: const Text('Set a budget')),
        ] else ...[
          Text(over ? 'Over by ${money(spent - limit)}' : '${money(limit - spent)} left',
              style: theme.textTheme.titleLarge?.copyWith(
                  color: over ? theme.colorScheme.error : theme.colorScheme.onSurface, fontFeatures: moneyFigures)),
          const SizedBox(height: 12),
          BudgetBar(spent: spent, limit: limit),
          const SizedBox(height: 8),
          Text('${money(spent)} of ${money(limit)} (${(spent * 100 / limit).round()}% used)', style: muted),
        ],
      ]),
    );
  }
}
