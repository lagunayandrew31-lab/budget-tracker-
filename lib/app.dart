import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme.dart';
import 'providers.dart';
import 'features/home.dart';
import 'features/transactions.dart';
import 'features/budgets.dart';
import 'features/top_spend.dart';
import 'features/settings.dart';

class BudgetApp extends ConsumerWidget {
  const BudgetApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Budget Tracker',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: ref.watch(themeProvider),
      home: const Shell(),
    );
  }
}

class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});
  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> {
  static const _tabs = [
    (Icons.home_outlined, Icons.home, 'Home'),
    (Icons.receipt_long_outlined, Icons.receipt_long, 'History'),
    (Icons.savings_outlined, Icons.savings, 'Budgets'),
    (Icons.donut_large_outlined, Icons.donut_large, 'Top spend'),
    (Icons.settings_outlined, Icons.settings, 'Settings'),
  ];
  int _index = 0;

  void _go(int i) => setState(() => _index = i);

  Widget? _addButton() => switch (_index) {
        0 || 1 => FloatingActionButton.extended(
            onPressed: () => openAddTx(context),
            icon: const Icon(Icons.add),
            label: const Text('Add transaction'),
          ),
        2 => FloatingActionButton.extended(
            onPressed: () => showBudgetSheet(context),
            icon: const Icon(Icons.add),
            label: const Text('Add budget'),
          ),
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final currency = ref.watch(currencyProvider);
    // New keys make every tab that shows money rebuild with the new sign.
    final pages = IndexedStack(index: _index, children: [
      HomeScreen(key: ValueKey(('home', currency)), onSeeAll: () => _go(1)),
      TransactionsScreen(key: ValueKey(('history', currency))),
      BudgetsScreen(key: ValueKey(('budgets', currency))),
      TopSpendScreen(key: ValueKey(('top', currency))),
      const SettingsScreen(),
    ]);
    return Scaffold(
      body: Row(children: [
        if (wide)
          NavigationRail(
            selectedIndex: _index,
            onDestinationSelected: _go,
            labelType: NavigationRailLabelType.all,
            destinations: [
              for (final (icon, active, label) in _tabs)
                NavigationRailDestination(icon: Icon(icon), selectedIcon: Icon(active), label: Text(label)),
            ],
          ),
        Expanded(key: const ValueKey('pages'), child: pages),
      ]),
      floatingActionButton: _addButton(),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: _go,
              destinations: [
                for (final (icon, active, label) in _tabs)
                  NavigationDestination(icon: Icon(icon), selectedIcon: Icon(active), label: label),
              ],
            ),
    );
  }
}
