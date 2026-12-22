import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../providers.dart';
import 'theme.dart';

/// Lines digits up between rows of amounts.
const moneyFigures = [FontFeature.tabularFigures()];

/// Colored square with an icon or initials.
class IconTile extends StatelessWidget {
  final Color color;
  final Widget Function(Color on) child;
  final double size;
  const IconTile({super.key, required this.color, required this.child, this.size = 40});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(controlRadius)),
        child: child(onAccent(color)),
      );
}

/// Thick full-width band between sections of a page.
class SectionBand extends StatelessWidget {
  const SectionBand({super.key});

  @override
  Widget build(BuildContext context) => Container(
        height: 8,
        margin: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(4)),
      );
}

/// Asks for one name. Returns the cleaned text, or null when cancelled.
Future<String?> showNameDialog(BuildContext context,
        {required String title,
        required String label,
        required String hint,
        required String action,
        required String? Function(String) validate}) =>
    showDialog<String>(
        context: context,
        builder: (_) => _NameDialog(title: title, label: label, hint: hint, action: action, validate: validate));

class _NameDialog extends StatefulWidget {
  final String title, label, hint, action;
  final String? Function(String) validate;
  const _NameDialog(
      {required this.title, required this.label, required this.hint, required this.action, required this.validate});
  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, CustomCategoriesNotifier.clean(_name.text));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(widget.title),
        content: Form(
          key: _form,
          child: TextFormField(
            controller: _name,
            autofocus: true,
            maxLength: CustomCategoriesNotifier.maxLength,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(labelText: widget.label, hintText: widget.hint),
            validator: (v) => widget.validate(v ?? ''),
            onFieldSubmitted: (_) => _submit(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: _submit, child: Text(widget.action)),
        ],
      );
}

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(panelRadius),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: SizedBox(width: double.infinity, child: Padding(padding: padding, child: child)),
    );
  }
}

/// Scrolling page content, kept to a readable width on tablets and desktop.
class PageList extends StatelessWidget {
  final List<Widget> children;
  final double bottom;
  const PageList({super.key, required this.children, this.bottom = 24});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final side = math.max(16.0, (box.maxWidth - 680) / 2);
        return ListView(padding: EdgeInsets.fromLTRB(side, 8, side, bottom), children: children);
      });
}

class MonthBar extends ConsumerWidget {
  const MonthBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(monthProvider);
    final now = DateTime.now();
    final current = m.year == now.year && m.month == now.month;
    final scheme = Theme.of(context).colorScheme;
    void go(DateTime d) => ref.read(monthProvider.notifier).state = d;
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      IconButton(
        tooltip: 'Previous month',
        icon: const Icon(Icons.chevron_left),
        onPressed: () => go(DateTime(m.year, m.month - 1)),
      ),
      ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 160, minHeight: 48),
        child: TextButton(
          onPressed: current ? null : () => go(DateTime(now.year, now.month)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(DateFormat.yMMMM().format(m),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(color: scheme.onSurface)),
            if (!current) const Text('Back to this month', style: TextStyle(fontSize: 12)),
          ]),
        ),
      ),
      IconButton(
        tooltip: 'Next month',
        icon: const Icon(Icons.chevron_right),
        onPressed: () => go(DateTime(m.year, m.month + 1)),
      ),
    ]);
  }
}

/// A page that shows one month of data: title, month switcher, then content,
/// with loading and error handled the same way everywhere.
class MonthPage<T> extends StatelessWidget {
  final String? title;
  final List<Widget> actions;
  final AsyncValue<T> value;
  final VoidCallback onRetry;
  final Widget Function(T data) builder;
  const MonthPage(
      {super.key, this.title, this.actions = const [], required this.value, required this.onRetry, required this.builder});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: title == null ? null : AppBar(title: Text(title!), actions: actions),
        body: SafeArea(
            child: Column(children: [
          if (title == null) const SizedBox(height: 8),
          const MonthBar(),
          Expanded(
            child: value.when(
              loading: () => const _Skeleton(),
              error: (_, __) => EmptyState(
                icon: Icons.error_outline,
                title: 'Your records could not be opened',
                message: 'Try again. If it keeps happening, restart the app.',
                action: FilledButton(onPressed: onRetry, child: const Text('Try again')),
              ),
              data: builder,
            ),
          ),
        ])),
      );
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Loading',
        child: PageList(children: [
          for (final h in const [160.0, 96.0, 96.0])
            Padding(
                padding: const EdgeInsets.only(bottom: 12), child: Panel(child: SizedBox(height: h - 32))),
        ]),
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, message;
  final Widget? action;
  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.action});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 40, color: t.colorScheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: t.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(message,
              textAlign: TextAlign.center,
              style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      ),
    );
  }
}

/// Progress toward a budget. The text next to it always states the same thing.
class BudgetBar extends StatelessWidget {
  final int spent, limit;
  const BudgetBar({super.key, required this.spent, required this.limit});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: LinearProgressIndicator(
        value: (spent / limit).clamp(0.0, 1.0),
        minHeight: 8,
        borderRadius: BorderRadius.circular(4),
        color: spent > limit ? scheme.error : scheme.primary,
      ),
    );
  }
}

/// Amount input shared by transactions and budgets.
class AmountField extends ConsumerWidget {
  final TextEditingController controller;
  final String label;
  final bool autofocus;
  const AmountField({super.key, required this.controller, required this.label, this.autofocus = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = Theme.of(context).textTheme.headlineSmall?.copyWith(fontFeatures: moneyFigures);
    return TextFormField(
      controller: controller,
      autofocus: autofocus,
      style: style,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        // Ignore anything that would stop this being an amount.
        TextInputFormatter.withFunction((old, next) =>
            RegExp(r'^[\d,]*\.?\d{0,2}$').hasMatch(next.text) ? next : old),
      ],
      decoration: InputDecoration(
        labelText: label,
        hintText: '0.00',
        hintStyle: style?.copyWith(
            fontWeight: FontWeight.w400, color: Theme.of(context).colorScheme.onSurfaceVariant),
        floatingLabelBehavior: FloatingLabelBehavior.always,
        prefixText: '${ref.watch(currencyProvider).symbol} ',
        prefixStyle: style,
      ),
      validator: (v) {
        if ((v ?? '').trim().isEmpty) return 'Enter an amount';
        return parseCentavos(v!) == null ? 'Enter an amount from 0.01 to 1,000,000,000' : null;
      },
    );
  }
}

class FieldLabel extends StatelessWidget {
  final String text;
  const FieldLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 8),
        child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleSmall)),
      );
}

/// One option in a pick-one group.
class OptionChip extends StatelessWidget {
  final String label;
  final Widget Function(Color color)? avatar;
  final bool selected;
  final VoidCallback onTap;
  const OptionChip({super.key, required this.label, this.avatar, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = selected ? scheme.onPrimary : scheme.onSurface;
    return ChoiceChip(
      label: Text(label),
      labelStyle: TextStyle(color: fg, fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
      avatar: avatar?.call(selected ? scheme.onPrimary : scheme.primary),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}
