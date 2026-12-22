import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'data/db.dart';
import 'models/models.dart';

const expenseCategories = ['Food', 'Transportation', 'Bills', 'Shopping', 'Health', 'Education', 'Entertainment', 'Savings'];
const incomeCategories = ['Salary', 'Business', 'Allowance', 'Other Income'];
const paymentMethods = ['Cash', 'Bank transfer', 'Card', 'E-wallet'];

final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError());

class ThemeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final v = ref.read(prefsProvider).getString('theme');
    return ThemeMode.values.firstWhere((m) => m.name == v, orElse: () => ThemeMode.light);
  }

  void set(ThemeMode m) {
    state = m;
    ref.read(prefsProvider).setString('theme', m.name);
  }
}

final themeProvider = NotifierProvider<ThemeNotifier, ThemeMode>(ThemeNotifier.new);

/// Categories the user typed in themselves, keyed by transaction type
/// ('expense' or 'income'). Transactions store the category name, so removing a
/// custom category never changes past records.
class CustomCategoriesNotifier extends Notifier<Map<String, List<String>>> {
  static const maxLength = 24;
  static String _key(String type) => 'custom_categories_$type';

  @override
  Map<String, List<String>> build() {
    final prefs = ref.read(prefsProvider);
    return {
      for (final type in const ['expense', 'income']) type: prefs.getStringList(_key(type)) ?? const [],
    };
  }

  static String clean(String name) => name.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// Returns a message to show the user, or null when the name can be added.
  String? validate(String type, String name) {
    final n = clean(name);
    if (n.isEmpty) return 'Enter a category name';
    if (n.length > maxLength) return 'Use $maxLength characters or fewer';
    final taken = [...defaultCategories(type), ...state[type]!];
    if (taken.any((c) => c.toLowerCase() == n.toLowerCase())) return 'You already have this category';
    return null;
  }

  void add(String type, String name) => _save(type, [...state[type]!, clean(name)]);

  void remove(String type, String name) => _save(type, state[type]!.where((c) => c != name).toList());

  Future<void> clear() async {
    state = const {'expense': [], 'income': []};
    final prefs = ref.read(prefsProvider);
    for (final type in state.keys) {
      await prefs.remove(_key(type));
    }
  }

  void _save(String type, List<String> names) {
    state = {...state, type: names};
    ref.read(prefsProvider).setStringList(_key(type), names);
  }
}

final customCategoriesProvider =
    NotifierProvider<CustomCategoriesNotifier, Map<String, List<String>>>(CustomCategoriesNotifier.new);

List<String> defaultCategories(String type) => type == 'income' ? incomeCategories : expenseCategories;

/// Built-in categories followed by the user's own.
final categoriesProvider = Provider.family<List<String>, String>(
    (ref, type) => [...defaultCategories(type), ...ref.watch(customCategoriesProvider)[type]!]);

final monthProvider = StateProvider<DateTime>((ref) {
  final n = DateTime.now();
  return DateTime(n.year, n.month);
});

final txProvider = FutureProvider<List<Tx>>((ref) => AppDb.transactions(ref.watch(monthProvider)));
final budgetsProvider = FutureProvider<List<Budget>>((ref) => AppDb.budgets(ref.watch(monthProvider)));

final spentProvider = Provider<Map<String, int>>((ref) {
  final list = ref.watch(txProvider).maybeWhen(data: (d) => d, orElse: () => <Tx>[]);
  final m = <String, int>{};
  for (final t in list.where((t) => t.type == 'expense' && !t.excluded)) {
    m[t.category] = (m[t.category] ?? 0) + t.amount;
  }
  return m;
});

final txByIdProvider = FutureProvider.autoDispose.family<Tx?, int>((ref, id) => AppDb.transaction(id));
final splitsProvider = FutureProvider.autoDispose.family<List<SplitShare>, int>((ref, id) => AppDb.splits(id));
final searchProvider = FutureProvider.autoDispose.family<List<Tx>, String>((ref, q) => AppDb.search(q));

/// Call after any change to transactions so every open screen shows it.
void refreshTx(WidgetRef ref) => _txProviders.forEach(ref.invalidate);
void refreshTxFrom(Ref ref) => _txProviders.forEach(ref.invalidate);
final _txProviders = <ProviderOrFamily>[txProvider, txByIdProvider, splitsProvider, searchProvider];

/// People the user splits expenses with.
class PeopleNotifier extends Notifier<List<String>> {
  static const _key = 'people';

  @override
  List<String> build() => ref.read(prefsProvider).getStringList(_key) ?? const [];

  String? validate(String name) {
    final n = CustomCategoriesNotifier.clean(name);
    if (n.isEmpty) return 'Enter a name';
    if (state.any((p) => p.toLowerCase() == n.toLowerCase())) return 'You already added this person';
    return null;
  }

  void add(String name) => _save([...state, CustomCategoriesNotifier.clean(name)]);
  void remove(String name) => _save(state.where((p) => p != name).toList());
  void clear() => _save(const []);

  void _save(List<String> names) {
    state = names;
    ref.read(prefsProvider).setStringList(_key, names);
  }
}

final peopleProvider = NotifierProvider<PeopleNotifier, List<String>>(PeopleNotifier.new);

/// What is left to spend: the month's budget if there is one, otherwise its income, minus expenses.
class SafeToSpend {
  final int base, spent;
  final bool fromBudget;
  const SafeToSpend(this.base, this.spent, {required this.fromBudget});

  int get left => base - spent;
  double get fraction => base <= 0 ? 0 : (left / base).clamp(0.0, 1.0);
}

final safeToSpendProvider = Provider<SafeToSpend>((ref) {
  final txs = ref.watch(txProvider).valueOrNull ?? const <Tx>[];
  final budget = (ref.watch(budgetsProvider).valueOrNull ?? const <Budget>[]).fold(0, (a, b) => a + b.limit);
  return SafeToSpend(budget > 0 ? budget : total(txs, 'income'), total(txs, 'expense'), fromBudget: budget > 0);
});

/// Days remaining including today, or null when [month] is not the current month.
int? daysLeft(DateTime month) {
  final n = DateTime.now();
  if (month.year != n.year || month.month != n.month) return null;
  return DateTime(n.year, n.month + 1, 0).day - n.day + 1;
}

int total(List<Tx> l, String type) => l.where((t) => t.type == type && !t.excluded).fold(0, (a, t) => a + t.amount);

enum Currency {
  php('\u20B1'),
  usd('\$');

  final String symbol;
  const Currency(this.symbol);
}

/// Which sign amounts are shown with. Changing it never converts saved amounts.
class CurrencyNotifier extends Notifier<Currency> {
  @override
  Currency build() {
    final v = ref.read(prefsProvider).getString('currency');
    return _use(Currency.values.firstWhere((c) => c.name == v, orElse: () => Currency.php));
  }

  void set(Currency c) {
    state = _use(c);
    ref.read(prefsProvider).setString('currency', c.name);
  }

  static Currency _use(Currency c) {
    _fmt = NumberFormat.currency(locale: 'en_PH', symbol: c.symbol);
    return c;
  }
}

final currencyProvider = NotifierProvider<CurrencyNotifier, Currency>(CurrencyNotifier.new);

NumberFormat _fmt = NumberFormat.currency(locale: 'en_PH', symbol: Currency.php.symbol);

/// Formats with the currency set by [currencyProvider]. Shell rebuilds its tabs when that changes.
String money(int centavos) => _fmt.format(centavos / 100);

/// An amount as the user would type it, for editing.
String plainAmount(int centavos) => NumberFormat('0.##').format(centavos / 100);

/// Reads a typed amount as centavos (or cents). Null when it is not a usable amount.
int? parseCentavos(String text) {
  final n = double.tryParse(text.replaceAll(',', '').trim());
  if (n == null || !n.isFinite || n > 1000000000) return null;
  final c = (n * 100).round();
  return c > 0 ? c : null;
}

/// 'Today', 'Yesterday' or a short date.
String dayLabel(DateTime d) {
  final n = DateTime.now();
  final days = DateTime.utc(n.year, n.month, n.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  return d.year == n.year ? DateFormat('EEE, MMM d').format(d) : DateFormat('MMM d, y').format(d);
}
