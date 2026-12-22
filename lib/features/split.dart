import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/db.dart';
import '../models/models.dart';
import '../providers.dart';

const _avatarColors = [expense, accentPurple, accentAmber, income];

class _Avatar extends StatelessWidget {
  final String name;
  const _Avatar(this.name);

  @override
  Widget build(BuildContext context) {
    final words = name.split(' ').where((w) => w.isNotEmpty).toList();
    final initials = [words.first, if (words.length > 1) words.last].map((w) => w.characters.first.toUpperCase());
    return ExcludeSemantics(
      child: IconTile(
        color: _avatarColors[name.codeUnits.fold(0, (a, c) => a + c) % _avatarColors.length],
        child: (on) => Text(initials.join(),
            textScaler: TextScaler.noScaling,
            style: TextStyle(color: on, fontSize: 16, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

/// Who still owes the user for this expense.
class SplitSummary extends ConsumerWidget {
  final Tx t;
  const SplitSummary(this.t, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final splits = ref.watch(splitsProvider(t.id!)).valueOrNull ?? const <SplitShare>[];
    if (splits.isEmpty) return const SizedBox();
    final theme = Theme.of(context);
    final owed = splits.where((s) => !s.paid).fold(0, (a, s) => a + s.amount);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionBand(),
      Text(owed == 0 ? 'Everyone paid you back' : 'You are owed ${money(owed)}',
          style: theme.textTheme.titleMedium),
      Text('Your share is ${money(t.amount - splits.fold(0, (a, s) => a + s.amount))}',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      for (final s in splits)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          secondary: _Avatar(s.person),
          title: Text(s.person),
          subtitle: Text('${money(s.amount)} \u00B7 ${s.paid ? 'Paid back' : 'Not paid yet'}'),
          value: s.paid,
          onChanged: (v) async {
            await AppDb.setSplitPaid(s.id, v!);
            ref.invalidate(splitsProvider);
          },
        ),
    ]);
  }
}

class SplitScreen extends ConsumerStatefulWidget {
  final Tx t;
  const SplitScreen(this.t, {super.key});
  @override
  ConsumerState<SplitScreen> createState() => _SplitState();
}

class _SplitState extends ConsumerState<SplitScreen> {
  // Starts from the saved split, if there is one.
  Set<String>? _picked;
  bool _saving = false;

  Future<void> _addPerson() async {
    final people = ref.read(peopleProvider.notifier);
    final name = await showNameDialog(context,
        title: 'Add person', label: 'Name', hint: 'Maria Santos', action: 'Add person', validate: people.validate);
    if (name == null || !mounted) return;
    people.add(name);
    setState(() => _picked!.add(name));
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await AppDb.saveSplits(widget.t, _picked!);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Not saved. Please try again.')));
      return;
    }
    if (!mounted) return;
    ref.invalidate(splitsProvider);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final t = widget.t;
    final saved = ref.watch(splitsProvider(t.id!)).valueOrNull;
    if (saved == null) return Scaffold(appBar: AppBar(title: const Text('Split payment')));
    final picked = _picked ??= {for (final s in saved) s.person};
    final known = ref.watch(peopleProvider);
    final people = [...known, ...picked.where((p) => !known.contains(p))];
    final share = equalShare(t.amount, picked.length);
    return Scaffold(
      appBar: AppBar(title: const Text('Split payment')),
      body: Column(children: [
        Expanded(
          child: PageList(children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                  color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(panelRadius)),
              child: Column(children: [
                Text('You paid', style: TextStyle(color: scheme.onSecondaryContainer)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(money(t.amount),
                      style: theme.textTheme.headlineLarge
                          ?.copyWith(color: scheme.onSecondaryContainer, fontFeatures: moneyFigures)),
                ),
                Text(t.note.isEmpty ? t.category : '${t.category} \u00B7 ${t.note}',
                    textAlign: TextAlign.center, style: TextStyle(color: scheme.onSecondaryContainer)),
              ]),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: IconTile(color: income, child: (on) => Icon(Icons.person_add_alt, color: on)),
              title: const Text('Add person'),
              onTap: _addPerson,
            ),
            FieldLabel(people.isEmpty ? 'Who are you splitting with?' : 'Split equally with'),
            if (people.isEmpty)
              Text('Add the people who shared this expense. Names stay on this device.',
                  style: TextStyle(color: scheme.onSurfaceVariant)),
            for (final p in people)
              Row(children: [
                Expanded(
                  child: CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: _Avatar(p),
                    title: Text(p),
                    subtitle: picked.contains(p) ? Text('Owes you ${money(share)}') : null,
                    value: picked.contains(p),
                    onChanged: (v) => setState(() => v! ? picked.add(p) : picked.remove(p)),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove $p from this list',
                  icon: Icon(Icons.close, color: scheme.onSurfaceVariant),
                  onPressed: () {
                    ref.read(peopleProvider.notifier).remove(p);
                    setState(() => picked.remove(p));
                  },
                ),
              ]),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(children: [
                if (picked.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('Your share is ${money(t.amount - share * picked.length)}',
                        style: theme.textTheme.titleSmall),
                  ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _saving || (picked.isEmpty && saved.isEmpty) ? null : _save,
                    child: Text(picked.isEmpty && saved.isNotEmpty ? 'Remove split' : 'Save split'),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}
