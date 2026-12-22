import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/widgets.dart';
import '../models/models.dart';
import '../providers.dart';
import 'categories.dart';

const _palette = [
  Color(0xFF1B8A50), Color(0xFFE0A526), Color(0xFF3D7EAA), Color(0xFFC4622D),
  Color(0xFF2E9E8F), Color(0xFFB5483A), Color(0xFF7C9A2B),
];
const _restColor = Color(0xFF8A8D91);

/// The biggest categories get their own color; the rest share gray so colors never repeat.
Color _color(int i) => i < _palette.length ? _palette[i] : _restColor;

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(spentProvider).entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return MonthPage<List<Tx>>(
      title: 'Reports',
      value: ref.watch(txProvider),
      onRetry: () => ref.invalidate(txProvider),
      builder: (list) => list.isEmpty
          ? const EmptyState(
              icon: Icons.bar_chart_outlined,
              title: 'Nothing to report yet',
              message: 'Once you add transactions for this month, you will see where your money went.',
            )
          : PageList(children: [
              _CashFlow(income: total(list, 'income'), expense: total(list, 'expense')),
              const SizedBox(height: 12),
              _ByCategory(entries, total(list, 'expense')),
            ]),
    );
  }
}

class _CashFlow extends StatelessWidget {
  final int income, expense;
  const _CashFlow({required this.income, required this.expense});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final net = income - expense;
    final top = income > expense ? income : expense;
    Widget row(String label, int v, Color c) => Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Column(children: [
            Row(children: [
              Expanded(child: Text(label)),
              Text(money(v), style: theme.textTheme.titleSmall?.copyWith(fontFeatures: moneyFigures)),
            ]),
            const SizedBox(height: 4),
            ExcludeSemantics(
              child: LinearProgressIndicator(
                  value: v / top, minHeight: 8, borderRadius: BorderRadius.circular(4), color: c),
            ),
          ]),
        );
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Income and expenses', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Text(
          net == 0
              ? 'You spent exactly what you earned'
              : net > 0
                  ? 'You kept ${money(net)}'
                  : 'You spent ${money(-net)} more than you earned',
          style: theme.textTheme.titleLarge,
        ),
        row('Income', income, _palette[0]),
        row('Expenses', expense, _palette[3]),
      ]),
    );
  }
}

class _ByCategory extends StatelessWidget {
  final List<MapEntry<String, int>> entries;
  final int expense;
  const _ByCategory(this.entries, this.expense);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final rest = entries.skip(_palette.length).fold<int>(0, (a, e) => a + e.value);
    PieChartSectionData slice(int value, Color c) =>
        PieChartSectionData(value: value / 100, color: c, showTitle: false, radius: 24);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Spending by category', style: theme.textTheme.titleSmall),
        const SizedBox(height: 16),
        if (entries.isEmpty)
          Text('No expenses this month.', style: TextStyle(color: muted))
        else ...[
          SizedBox(
            height: 200,
            child: Stack(alignment: Alignment.center, children: [
              ExcludeSemantics(
                child: PieChart(PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 72,
                  startDegreeOffset: -90,
                  sections: [
                    for (var i = 0; i < entries.length && i < _palette.length; i++)
                      slice(entries[i].value, _color(i)),
                    if (rest > 0) slice(rest, _restColor),
                  ],
                )),
              ),
              SizedBox(
                width: 120,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('Total spent', style: theme.textTheme.bodySmall?.copyWith(color: muted)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(money(expense),
                        style: theme.textTheme.titleMedium?.copyWith(fontFeatures: moneyFigures)),
                  ),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < entries.length; i++)
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(color: _color(i), borderRadius: BorderRadius.circular(3)),
                  ),
                  const SizedBox(width: 12),
                  CategoryGlyph(entries[i].key, color: muted),
                  const SizedBox(width: 8),
                  Expanded(child: Text(entries[i].key, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  Text(money(entries[i].value),
                      style: theme.textTheme.titleSmall?.copyWith(fontFeatures: moneyFigures)),
                  SizedBox(
                    width: 48,
                    child: Text('${(entries[i].value * 100 / expense).round()}%',
                        textAlign: TextAlign.end, style: TextStyle(color: muted, fontFeatures: moneyFigures)),
                  ),
                ]),
              ),
            ),
        ],
      ]),
    );
  }
}
