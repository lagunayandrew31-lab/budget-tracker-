import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../models/models.dart';
import '../providers.dart';
import 'categories.dart';
import 'search.dart';
import 'transactions.dart';

const _palette = [income, expense, accentAmber, accentPurple, Color(0xFF2F7DE1), Color(0xFFD6397B)];
const _restColor = Color(0xFF858B96);

/// The biggest areas get their own color; the rest share gray so colors never repeat.
Color _color(int i) => i < _palette.length ? _palette[i] : _restColor;

class TopSpendScreen extends ConsumerWidget {
  const TopSpendScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final areas = ref.watch(spentProvider).entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return MonthPage<List<Tx>>(
      title: 'Top spend areas',
      actions: const [SearchButton()],
      value: ref.watch(txProvider),
      onRetry: () => ref.invalidate(txProvider),
      builder: (list) {
        final spent = total(list, 'expense');
        if (areas.isEmpty) {
          return const EmptyState(
            icon: Icons.donut_large_outlined,
            title: 'No spending this month',
            message: 'Once you add expenses, you will see which areas take the most money.',
          );
        }
        return PageList(children: [
          _Donut(areas, spent),
          const SectionBand(),
          for (var i = 0; i < areas.length; i++) _AreaRow(areas[i], spent, _color(i)),
          const SectionBand(),
          _CashFlow(earned: total(list, 'income'), spent: spent),
        ]);
      },
    );
  }
}

class _Donut extends StatelessWidget {
  final List<MapEntry<String, int>> areas;
  final int spent;
  const _Donut(this.areas, this.spent);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rest = areas.skip(_palette.length).fold<int>(0, (a, e) => a + e.value);
    PieChartSectionData slice(int value, Color c) =>
        PieChartSectionData(value: value / 100, color: c, showTitle: false, radius: 24);
    return SizedBox(
      height: 232,
      child: Stack(alignment: Alignment.center, children: [
        ExcludeSemantics(
          child: PieChart(PieChartData(
            sectionsSpace: 2,
            centerSpaceRadius: 88,
            startDegreeOffset: -90,
            sections: [
              for (var i = 0; i < areas.length && i < _palette.length; i++) slice(areas[i].value, _color(i)),
              if (rest > 0) slice(rest, _restColor),
            ],
          )),
        ),
        SizedBox(
          width: 144,
          child: MergeSemantics(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Total expenses', textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(money(spent),
                    style: theme.textTheme.headlineSmall?.copyWith(fontFeatures: moneyFigures)),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _AreaRow extends StatelessWidget {
  final MapEntry<String, int> area;
  final int spent;
  final Color color;
  const _AreaRow(this.area, this.spent, this.color);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(controlRadius),
      onTap: () => openCategoryHistory(context, area.key, 'expense'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: MergeSemantics(
          child: Row(children: [
            CategoryBadge(area.key, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                    Expanded(
                      child: Text(area.key,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
                    ),
                    const SizedBox(width: 8),
                    Text(money(area.value),
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700, fontFeatures: moneyFigures)),
                ]),
                const SizedBox(height: 4),
                Row(children: [
                  Expanded(
                    child: ExcludeSemantics(
                      child: LinearProgressIndicator(
                          value: area.value / spent,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(3),
                          color: color),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('${(area.value * 100 / spent).toStringAsFixed(1)}%',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant, fontFeatures: moneyFigures)),
                ]),
              ]),
            ),
            Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant),
          ]),
        ),
      ),
    );
  }
}

class _CashFlow extends StatelessWidget {
  final int earned, spent;
  const _CashFlow({required this.earned, required this.spent});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final net = earned - spent;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
      Text('${money(earned)} in, ${money(spent)} out',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
    ]);
  }
}

void openCategoryHistory(BuildContext context, String category, String type) => Navigator.push(
    context, MaterialPageRoute(builder: (_) => CategoryHistoryScreen(category: category, type: type)));

/// Every transaction in one category, month by month.
class CategoryHistoryScreen extends ConsumerWidget {
  final String category, type;
  const CategoryHistoryScreen({super.key, required this.category, required this.type});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return MonthPage<List<Tx>>(
      title: category,
      actions: const [SearchButton()],
      value: ref.watch(txProvider),
      onRetry: () => ref.invalidate(txProvider),
      builder: (all) {
        final list = all.where((t) => t.category == category && t.type == type).toList();
        return PageList(children: [
          Text(type == 'income' ? 'Received from $category' : 'Spent on $category'),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(money(total(list, type)),
                style: theme.textTheme.headlineLarge?.copyWith(fontFeatures: moneyFigures)),
          ),
          Text(list.length == 1 ? '1 transaction' : '${list.length} transactions',
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SectionBand(),
          if (list.isEmpty) const Text('Nothing in this month. Use the arrows to check another one.'),
          for (final t in list) TxTile(t, showDate: true),
        ]);
      },
    );
  }
}
