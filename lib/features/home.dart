import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../models/models.dart';
import '../providers.dart';
import 'budgets.dart';
import 'search.dart';
import 'transactions.dart';

class HomeScreen extends ConsumerWidget {
  final VoidCallback onSeeAll;
  const HomeScreen({super.key, required this.onSeeAll});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return MonthPage<List<Tx>>(
      value: ref.watch(txProvider),
      onRetry: () => ref.invalidate(txProvider),
      builder: (list) => PageList(bottom: 96, children: [
        const SearchBarButton(),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: _Stat(Icons.arrow_upward, 'Income', total(list, 'income'), income)),
          SizedBox(height: 48, child: VerticalDivider(width: 32, color: theme.colorScheme.outlineVariant)),
          Expanded(child: _Stat(Icons.arrow_downward, 'Expenses', total(list, 'expense'), expense)),
        ]),
        const SizedBox(height: 24),
        const _SafeToSpendRing(),
        const SizedBox(height: 24),
        Row(children: [
          Expanded(
            child:
                Semantics(header: true, child: Text('Recent transactions', style: theme.textTheme.titleMedium)),
          ),
          if (list.isNotEmpty) TextButton(onPressed: onSeeAll, child: const Text('See all')),
        ]),
        if (list.isEmpty)
          const EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'Nothing recorded this month',
            message: 'Tap Add transaction to record your first expense.',
          ),
        for (final t in list.take(5)) TxTile(t, showDate: true),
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
        Text(label, style: text.bodyMedium),
        const SizedBox(height: 4),
        Row(children: [
          IconTile(color: color, size: 24, child: (on) => Icon(icon, size: 16, color: on)),
          const SizedBox(width: 8),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(money(amount),
                  style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, fontFeatures: moneyFigures)),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _SafeToSpendRing extends ConsumerWidget {
  const _SafeToSpendRing();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant, fontFeatures: moneyFigures);
    final safe = ref.watch(safeToSpendProvider);
    final days = daysLeft(ref.watch(monthProvider));
    final over = safe.left < 0;
    final label = over ? 'Overspent by' : (days == null ? 'Left over' : 'Safe to spend');
    return Column(children: [
      SizedBox.square(
        dimension: 232,
        child: CustomPaint(
          painter: _RingPainter(safe.fraction, track: scheme.surfaceContainerHigh, color: over ? expense : income),
          child: Center(
            child: SizedBox(
              width: 156,
              child: MergeSemantics(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(label, style: theme.textTheme.bodyMedium),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(money(safe.left.abs()),
                        style: theme.textTheme.headlineSmall
                            ?.copyWith(color: over ? scheme.error : null, fontFeatures: moneyFigures)),
                  ),
                  if (days != null) Text(days == 1 ? 'Last day' : '$days days left', style: muted),
                ]),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
      if (!over && days != null && safe.left > 0)
        Text('About ${money(safe.left ~/ days)} a day', style: theme.textTheme.titleSmall),
      Text(
        safe.fromBudget ? 'From your ${money(safe.base)} budget' : 'Income minus expenses',
        textAlign: TextAlign.center,
        style: muted,
      ),
      if (!safe.fromBudget)
        TextButton(onPressed: () => showBudgetSheet(context), child: const Text('Set a budget')),
    ]);
  }
}

class _RingPainter extends CustomPainter {
  final double fraction;
  final Color track, color;
  const _RingPainter(this.fraction, {required this.track, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const width = 24.0;
    final rect = (Offset.zero & size).deflate(width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width;
    canvas.drawArc(rect, 0, 2 * math.pi, false, paint..color = track);
    if (fraction > 0) canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * fraction, false, paint..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction || old.track != track || old.color != color;
}
