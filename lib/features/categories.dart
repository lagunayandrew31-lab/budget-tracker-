import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../providers.dart';

const _icons = <String, IconData>{
  'Food': Icons.restaurant,
  'Transportation': Icons.directions_bus,
  'Bills': Icons.receipt,
  'Shopping': Icons.shopping_bag,
  'Health': Icons.medical_services,
  'Education': Icons.school,
  'Entertainment': Icons.movie,
  'Savings': Icons.savings,
  'Salary': Icons.work,
  'Business': Icons.storefront,
  'Allowance': Icons.wallet,
  'Other Income': Icons.payments,
};

/// Built-in categories have an icon; the user's own show their first letter.
class CategoryGlyph extends StatelessWidget {
  final String category;
  final Color color;
  final double size;
  const CategoryGlyph(this.category, {super.key, required this.color, this.size = 20});

  @override
  Widget build(BuildContext context) {
    final icon = _icons[category];
    if (icon != null) return Icon(icon, size: size, color: color);
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: FittedBox(
          child: Text(category.characters.first.toUpperCase(),
              style: TextStyle(color: color, fontWeight: FontWeight.w700, height: 1.1)),
        ),
      ),
    );
  }
}

class CategoryBadge extends StatelessWidget {
  final String category;
  const CategoryBadge(this.category, {super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
          color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(controlRadius)),
      child: CategoryGlyph(category, color: scheme.onSecondaryContainer),
    );
  }
}

/// Pick a category, or type a new one.
class CategoryPicker extends ConsumerWidget {
  final String type;
  final String? selected;
  final ValueChanged<String> onSelected;
  final bool showError;
  const CategoryPicker(
      {super.key, required this.type, required this.selected, required this.onSelected, this.showError = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final c in ref.watch(categoriesProvider(type)))
          OptionChip(
            label: c,
            avatar: (color) => CategoryGlyph(c, color: color, size: 18),
            selected: c == selected,
            onTap: () => onSelected(c),
          ),
        ActionChip(
          avatar: Icon(Icons.add, size: 18, color: scheme.primary),
          label: const Text('New category'),
          labelStyle: TextStyle(color: scheme.primary, fontWeight: FontWeight.w700),
          onPressed: () async {
            final name = await showNewCategoryDialog(context, type);
            if (name != null) onSelected(name);
          },
        ),
      ]),
      if (showError && selected == null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Semantics(
            liveRegion: true,
            child: Text('Choose a category', style: TextStyle(color: scheme.error, fontSize: 12)),
          ),
        ),
    ]);
  }
}

/// Saves the category and returns its name, or null if the user cancelled.
Future<String?> showNewCategoryDialog(BuildContext context, String type) =>
    showDialog<String>(context: context, builder: (_) => _NewCategoryDialog(type));

class _NewCategoryDialog extends ConsumerStatefulWidget {
  final String type;
  const _NewCategoryDialog(this.type);
  @override
  ConsumerState<_NewCategoryDialog> createState() => _NewCategoryDialogState();
}

class _NewCategoryDialogState extends ConsumerState<_NewCategoryDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    ref.read(customCategoriesProvider.notifier).add(widget.type, _name.text);
    Navigator.pop(context, CustomCategoriesNotifier.clean(_name.text));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text('New ${widget.type} category'),
        content: Form(
          key: _form,
          child: TextFormField(
            controller: _name,
            autofocus: true,
            maxLength: CustomCategoriesNotifier.maxLength,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'Category name',
              hintText: widget.type == 'income' ? 'Freelance' : 'Pet care',
            ),
            validator: (v) => ref.read(customCategoriesProvider.notifier).validate(widget.type, v ?? ''),
            onFieldSubmitted: (_) => _submit(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: _submit, child: const Text('Add category')),
        ],
      );
}

class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  Future<void> _remove(BuildContext context, WidgetRef ref, String type, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Remove "$name"?'),
        content: const Text('You can no longer pick it for new records. '
            'Transactions and budgets that already use it stay as they are.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok == true) ref.read(customCategoriesProvider.notifier).remove(type, name);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final custom = ref.watch(customCategoriesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      body: PageList(children: [
        for (final (type, heading) in const [('expense', 'Expenses'), ('income', 'Income')]) ...[
          FieldLabel(heading),
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(children: [
              for (final c in ref.watch(categoriesProvider(type)))
                ListTile(
                  leading: CategoryBadge(c),
                  title: Text(c),
                  trailing: custom[type]!.contains(c)
                      ? IconButton(
                          tooltip: 'Remove $c',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _remove(context, ref, type, c),
                        )
                      : null,
                ),
              ListTile(
                leading: const SizedBox(width: 40, child: Icon(Icons.add)),
                title: const Text('New category'),
                iconColor: Theme.of(context).colorScheme.primary,
                textColor: Theme.of(context).colorScheme.primary,
                onTap: () => showNewCategoryDialog(context, type),
              ),
            ]),
          ),
        ],
      ]),
    );
  }
}
