import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:budget_tracker/data/db.dart';
import 'util.dart';

final month = DateTime.now();
final key = '${month.year}-${month.month.toString().padLeft(2, '0')}';
Future<String> oldPath() async => p.join(await getDatabasesPath(), 'budget_tracker.db');

/// The tables and value formats used before the redesign.
Future<void> writeOld({bool centavos = false, bool broken = false}) async {
  final d = await openDatabase(await oldPath(), version: 1, singleInstance: false);
  if (!broken) {
    final date = DateTime(month.year, month.month, 1, 9).toIso8601String();
    if (centavos) {
      await d.execute('CREATE TABLE transactions(id INTEGER PRIMARY KEY, type TEXT, amount INTEGER, category TEXT, method TEXT, note TEXT, date TEXT)');
      await d.execute('CREATE TABLE budgets(id INTEGER PRIMARY KEY, category TEXT, limit_amount INTEGER, month TEXT)');
      await d.insert('transactions', {'type': 'expense', 'amount': 1999, 'category': 'Food', 'method': 'Card', 'note': 'x', 'date': date});
      await d.insert('budgets', {'category': 'Food', 'limit_amount': 50000, 'month': key});
    } else {
      await d.execute('CREATE TABLE transactions(id INTEGER PRIMARY KEY, type TEXT, amount REAL, category TEXT, date TEXT, payment_method TEXT, notes TEXT, recurring INTEGER)');
      await d.execute('CREATE TABLE budgets(id INTEGER PRIMARY KEY, category TEXT, amount REAL, month TEXT)');
      await d.insert('transactions', {'type': 'expense', 'amount': 19.99, 'category': 'Food', 'payment_method': 'Card', 'notes': 'x', 'date': date, 'recurring': 1});
      await d.insert('budgets', {'category': 'Food', 'amount': 500.0, 'month': key});
    }
  }
  await d.close();
}

Future<void> reset() async {
  await AppDb.close();
  for (final f in Directory(await getDatabasesPath()).listSync()) { f.deleteSync(); }
}

void main() {
  setUpAll(setUpDb);

  for (final centavos in [false, true]) {
    test('imports once, keeps old file (centavos: $centavos)', () async {
      await reset();
      await writeOld(centavos: centavos);
      for (var launch = 0; launch < 2; launch++) {
        // Both screens ask at the same moment, as in the app.
        final r = await Future.wait([AppDb.transactions(month), AppDb.budgets(month)]);
        final tx = (r[0] as List).single;
        expect([tx.amount, tx.category, tx.method, tx.note, tx.type], [1999, 'Food', 'Card', 'x', 'expense']);
        expect((r[1] as List).single.limit, 50000);
        await AppDb.close();
      }
      expect(File(await oldPath()).existsSync(), isTrue);
    });
  }

  test('unreadable old file does not block the app and is retried', () async {
    await reset();
    await writeOld(broken: true);
    expect(await AppDb.transactions(month), isEmpty);
    await AppDb.close();
    File(await oldPath()).deleteSync();
    await writeOld();
    expect(await AppDb.transactions(month), hasLength(1));
  });

  testWidgets('clear all data', (t) async {
    await t.runAsync(() async { await reset(); await writeOld(); });
    final prefs = await launch(t, const Size(375, 812), prefs: {'custom_categories_expense': ['Pet care'], 'theme': 'dark'});
    expect(find.text('Food'), findsOneWidget);
    await t.tap(find.text('Settings')); await settle(t);
    Future<void> open() async { await t.tap(find.text('Clear all data')); await settle(t); }
    await open();
    await t.tap(find.text('Cancel')); await settle(t);
    expect(await t.runAsync(() => AppDb.transactions(month)), hasLength(1));
    await open();
    await t.tap(find.text('Delete everything')); await settle(t);
    expect(find.text('All data cleared'), findsOneWidget);
    expect(await t.runAsync(() => AppDb.transactions(month)), isEmpty);
    expect(await t.runAsync(() => AppDb.budgets(month)), isEmpty);
    expect(await t.runAsync(() async => File(await oldPath()).existsSync()), isFalse);
    expect(prefs.getStringList('custom_categories_expense'), isNull);
    expect(prefs.getString('theme'), 'dark');
  });
}
