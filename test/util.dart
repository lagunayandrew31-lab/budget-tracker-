import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:budget_tracker/app.dart';
import 'package:budget_tracker/data/db.dart';
import 'package:budget_tracker/models/models.dart';
import 'package:budget_tracker/providers.dart';

Future<void> setUpDb() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  await databaseFactory.setDatabasesPath(Directory.systemTemp.createTempSync('bt').path);
  final f = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  Future<ByteData> b(String n) async => ByteData.sublistView(File('$f/$n').readAsBytesSync());
  final r = FontLoader('Roboto');
  for (final w in ['regular', 'medium', 'bold']) { r.addFont(b('roboto-$w.ttf')); }
  await r.load();
  await (FontLoader('MaterialIcons')..addFont(b('materialicons-regular.otf'))).load();
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await t.pump(const Duration(milliseconds: 200));
  }
}

Future<SharedPreferences> launch(WidgetTester t, Size s, {Map<String, Object> prefs = const {}, double scale = 1}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = s;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  await t.pumpWidget(ProviderScope(key: UniqueKey(), overrides: [prefsProvider.overrideWithValue(p)], child: const BudgetApp()));
  await settle(t);
  return p;
}

Future<void> clear(WidgetTester t) => t.runAsync(() async {
  final d = await AppDb.db; await d.delete('transactions'); await d.delete('budgets'); });

Future<void> seed(WidgetTester t) => t.runAsync(() async {
  final n = DateTime.now();
  Future<void> e(String c, int a, int back, [String m = 'Cash', String note = '', String ty = 'expense']) =>
    AppDb.insertTx(Tx(type: ty, amount: a, category: c, method: m, note: note, date: DateTime(n.year, n.month, n.day - back, 9)));
  await e('Salary', 2850000, 6, 'Bank transfer', '', 'income');
  await e('Food', 18550, 0, 'E-wallet', 'Lunch with officemates at the food court');
  await e('Transportation', 4500, 0);
  await e('Pet care', 95000, 1, 'Card', 'Vet checkup');
  await e('Bills', 324575, 2, 'Bank transfer', 'Electricity');
  await e('Shopping', 129900, 3, 'Card');
  await e('Food', 210000, 4, 'Cash', 'Groceries');
  await AppDb.saveBudget(Budget(category: 'Food', limit: 600000), n);
  await AppDb.saveBudget(Budget(category: 'Bills', limit: 300000), n);
  await AppDb.saveBudget(Budget(category: 'Pet care', limit: 150000), n);
});
