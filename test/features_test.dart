import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:budget_tracker/data/db.dart';
import 'package:budget_tracker/models/models.dart';
import 'util.dart';

Future<void> tap(WidgetTester t, Finder f) async {
  await settle(t); await t.ensureVisible(f); await settle(t); await t.tap(f); await settle(t);
}
Finder btn(String s) => find.widgetWithText(FilledButton, s);
final month = DateTime.now();
Future<List<Tx>> all(WidgetTester t) async => (await t.runAsync(() => AppDb.transactions(month)))!;

void main() {
  setUpAll(setUpDb);

  test('records saved by the live version survive the upgrade', () async {
    await AppDb.close();
    final path = p.join(await getDatabasesPath(), 'budget_tracker_v2.db');
    await deleteDatabase(path);
    final d = await openDatabase(path, version: 1, onCreate: (d, _) async {
      await d.execute('CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT, type TEXT NOT NULL, amount INTEGER NOT NULL, category TEXT NOT NULL, method TEXT NOT NULL, note TEXT, date TEXT NOT NULL)');
      await d.execute('CREATE TABLE budgets(id INTEGER PRIMARY KEY AUTOINCREMENT, category TEXT NOT NULL, limit_amount INTEGER NOT NULL, month TEXT NOT NULL, UNIQUE(category, month))');
    });
    await d.insert('transactions', {'type': 'expense', 'amount': 12345, 'category': 'Food', 'method': 'Cash', 'note': '', 'date': month.toIso8601String()});
    await d.close();
    final tx = (await AppDb.transactions(month)).single;
    expect([tx.amount, tx.excluded], [12345, false]);
    await AppDb.saveSplits(tx, {'Ana'});
    expect(await AppDb.splits(tx.id!), hasLength(1));
  });

  testWidgets('safe to spend uses the budget, then income', (t) async {
    await clear(t); await seed(t);
    await launch(t, const Size(375, 812));
    expect(find.text('Safe to spend'), findsOneWidget);
    expect(find.text('₱2,674.75'), findsOneWidget); // 10,500 budget - 7,825.25
    await t.runAsync(() async { for (final b in await AppDb.budgets(month)) { await AppDb.deleteBudget(b.id!); } });
    await launch(t, const Size(375, 812));
    expect(find.text('₱20,674.75'), findsOneWidget); // 28,500 income - 7,825.25
  });

  testWidgets('top spend, area history, exclude, edit', (t) async {
    await clear(t); await seed(t);
    await launch(t, const Size(375, 812));
    await tap(t, find.text('Top spend'));
    expect(find.text('41.5%'), findsOneWidget); // Bills 3,245.75 of 7,825.25
    await tap(t, find.text('Food'));
    expect(find.text('Spent on Food'), findsOneWidget);
    expect(find.text('₱2,285.50'), findsOneWidget);
    expect(find.text('2 transactions'), findsOneWidget);
    await tap(t, find.textContaining('Groceries'));
    await tap(t, find.text('Remove from expenses'));
    expect((await all(t)).where((x) => x.excluded).single.note, 'Groceries');
    await tap(t, find.byTooltip('Edit'));
    expect(find.text('2100'), findsOneWidget);
    await t.enterText(find.byType(TextFormField).first, '1500.50');
    await tap(t, btn('Save changes'));
    final edited = (await all(t)).where((x) => x.note == 'Groceries').single;
    expect([edited.amount, edited.excluded, edited.category], [150050, true, 'Food']);
    expect(find.text('−₱1,500.50'), findsOneWidget);
    await tap(t, find.byType(BackButton));
    expect(find.text('₱185.50'), findsOneWidget); // excluded one no longer counted
  });

  testWidgets('split money', (t) async {
    await clear(t); await seed(t);
    await launch(t, const Size(375, 812));
    await tap(t, find.text('Food').first);
    await tap(t, find.text('Split money'));
    for (final n in ['Ana Cruz', 'Ben']) {
      await tap(t, find.text('Add person').first);
      await t.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextFormField)), n);
      await tap(t, btn('Add person'));
    }
    expect(find.text('Owes you ₱61.83'), findsNWidgets(2)); // 185.50 / 3
    expect(find.text('Your share is ₱61.84'), findsOneWidget);
    await tap(t, btn('Save split'));
    expect(find.text('You are owed ₱123.66'), findsOneWidget);
    await tap(t, find.text('Ana Cruz'));
    expect(find.text('You are owed ₱61.83'), findsOneWidget);
    // a new amount updates shares but not who has paid
    final id = (await all(t)).firstWhere((x) => x.amount == 18550).id!;
    await tap(t, find.byTooltip('Edit'));
    await t.enterText(find.byType(TextFormField).first, '300');
    await tap(t, btn('Save changes'));
    final s = (await t.runAsync(() => AppDb.splits(id)))!;
    expect([for (final x in s) (x.person, x.amount, x.paid)], [('Ana Cruz', 10000, true), ('Ben', 10000, false)]);
    await tap(t, find.byTooltip('Delete'));
    await tap(t, btn('Delete'));
    expect(await t.runAsync(() => AppDb.splits(id)), isEmpty);
  });

  testWidgets('search every month, literally', (t) async {
    await clear(t); await seed(t);
    await t.runAsync(() => AppDb.insertTx(Tx(type: 'expense', amount: 5000, category: 'Health', method: 'Cash', note: '100% off_sale', date: DateTime(2024, 2, 3))));
    await launch(t, const Size(375, 812));
    await tap(t, find.text('Search transactions'));
    Future<void> type(String s) async { await t.enterText(find.byType(TextField), s); await t.pump(const Duration(milliseconds: 300)); await settle(t); }
    await type('0% off_');
    expect(find.text('Health'), findsOneWidget);
    expect(find.textContaining('2024'), findsOneWidget);
    await type('%%');
    expect(find.text('Nothing matches "%%"'), findsOneWidget);
  });

  testWidgets('history filter and receipt', (t) async {
    await clear(t); await seed(t);
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copied = (c.arguments as Map)['text'] as String;
      return null;
    });
    await launch(t, const Size(375, 812));
    await tap(t, find.text('History'));
    await tap(t, find.widgetWithText(ChoiceChip, 'Income'));
    expect(find.text('Bills'), findsNothing);
    await tap(t, find.text('Salary').last);
    expect(find.text('Split money'), findsNothing);
    await tap(t, find.text('Copy receipt'));
    expect(copied, contains('Income: ₱28,500.00'));
  });

  testWidgets('dollar sign everywhere, amounts unchanged, remembered', (t) async {
    await clear(t); await seed(t);
    final prefs = await launch(t, const Size(375, 812));
    for (final tab in ['History', 'Budgets', 'Top spend', 'Settings']) { await tap(t, find.text(tab)); }
    await tap(t, find.text(r'$ USD'));
    for (final (tab, amount) in [('Home', r'$2,674.75'), ('History', r'−$185.50'), ('Budgets', r'Over by $245.75'), ('Top spend', r'$7,825.25')]) {
      await tap(t, find.text(tab));
      expect(find.text(amount), findsOneWidget, reason: tab);
      expect(find.textContaining('₱'), findsNothing, reason: tab);
    }
    await tap(t, find.text('Home'));
    await tap(t, find.text('Add transaction'));
    expect(find.text(r'$ '), findsOneWidget);
    expect(find.textContaining('₱'), findsNothing);
    await tap(t, find.byType(BackButton));
    expect((await all(t)).fold(0, (a, x) => a + x.amount), 2850000 + 782525);
    await launch(t, const Size(375, 812), prefs: {'currency': prefs.getString('currency')!});
    expect(find.text(r'$2,674.75'), findsOneWidget);
    await tap(t, find.text('Settings'));
    await tap(t, find.text('₱ PHP'));
    await tap(t, find.text('Home'));
    expect(find.text('₱2,674.75'), findsOneWidget);
  });
}
