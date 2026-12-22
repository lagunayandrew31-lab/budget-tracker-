import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:budget_tracker/data/db.dart';
import 'package:budget_tracker/models/models.dart';
import 'package:budget_tracker/providers.dart';
import 'util.dart';

Finder btn(String s) => find.widgetWithText(FilledButton, s);
Future<void> tap(WidgetTester t, Finder f) async { await settle(t); await t.ensureVisible(f); await settle(t); await t.tap(f); await settle(t); }

void main() {
  setUpAll(setUpDb);

  test('amount parsing', () {
    expect(parseCentavos('1,234.50'), 123450);
    for (final s in ['', '0', '0.00', 'NaN', 'Infinity', '-5', 'x', '1000000001']) { expect(parseCentavos(s), isNull, reason: s); }
  });

  testWidgets('add expense with a typed-in category', (t) async {
    await clear(t);
    final prefs = await launch(t, const Size(375, 812));
    await tap(t, find.text('Add transaction'));
    await tap(t, btn('Save expense'));
    expect(find.text('Enter an amount'), findsOneWidget);
    expect(find.text('Choose a category'), findsOneWidget);
    await t.enterText(find.byType(TextFormField).first, '250.75');
    await tap(t, find.text('New category'));
    await tap(t, btn('Add category'));
    expect(find.text('Enter a category name'), findsOneWidget);
    final field = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextFormField));
    await t.enterText(field, ' food ');
    await tap(t, btn('Add category'));
    expect(find.text('You already have this category'), findsOneWidget);
    await t.enterText(field, '  Pet   care ');
    await tap(t, btn('Add category'));
    expect(find.byType(AlertDialog), findsNothing);
    expect(t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Pet care')).selected, isTrue);
    expect(prefs.getStringList('custom_categories_expense'), ['Pet care']);
    // double tap must record once
    await t.tap(btn('Save expense')); await t.tap(btn('Save expense'), warnIfMissed: false);
    await settle(t);
    final rows = await t.runAsync(() => AppDb.transactions(DateTime.now()));
    expect(rows!.length, 1);
    expect(rows.single.category, 'Pet care');
    expect(rows.single.amount, 25075);
    expect(find.text('Pet care'), findsWidgets);
    expect(find.textContaining('Added ₱250.75 to Pet care'), findsOneWidget);
    // remains after restart; expense only
    await launch(t, const Size(375, 812), prefs: {'custom_categories_expense': ['Pet care']});
    await tap(t, find.text('Add transaction'));
    expect(find.widgetWithText(ChoiceChip, 'Pet care'), findsOneWidget);
    await tap(t, find.text('Income'));
    expect(find.widgetWithText(ChoiceChip, 'Pet care'), findsNothing);
    expect(find.widgetWithText(ChoiceChip, 'Salary'), findsOneWidget);
  });

  testWidgets('removing a category keeps its records', (t) async {
    await clear(t); await seed(t);
    final prefs = await launch(t, const Size(375, 812), prefs: {'custom_categories_expense': ['Pet care']});
    await tap(t, find.text('Settings'));
    await tap(t, find.text('Categories'));
    await tap(t, find.byTooltip('Remove Pet care'));
    await tap(t, btn('Remove'));
    expect(prefs.getStringList('custom_categories_expense'), isEmpty);
    final rows = await t.runAsync(() => AppDb.transactions(DateTime.now()));
    expect(rows!.any((x) => x.category == 'Pet care'), isTrue);
  });

  testWidgets('budget add, validate, edit, remove, undo', (t) async {
    await clear(t);
    await launch(t, const Size(375, 812));
    Future<List<Budget>> all() async => (await t.runAsync(() => AppDb.budgets(DateTime.now())))!;
    await tap(t, find.text('Budgets'));
    await tap(t, find.text('Add budget'));
    await tap(t, btn('Save budget'));
    expect(find.text('Enter an amount'), findsOneWidget);
    await tap(t, find.widgetWithText(ChoiceChip, 'Food'));
    await t.enterText(find.byType(TextFormField), '5000');
    await tap(t, btn('Save budget'));
    expect((await all()).single.limit, 500000);
    await tap(t, find.byTooltip('Edit Food budget'));
    expect(find.text('5000'), findsOneWidget);
    await t.enterText(find.byType(TextFormField), '6000.50');
    await tap(t, btn('Save budget'));
    expect((await all()).single.limit, 600050);
    await tap(t, find.byTooltip('Remove Food budget'));
    expect(await all(), isEmpty);
    await tap(t, find.text('Undo'));
    expect((await all()).single.limit, 600050);
  });

  testWidgets('delete transaction', (t) async {
    await clear(t); await seed(t);
    await launch(t, const Size(375, 812));
    await tap(t, find.text('History'));
    await tap(t, find.text('Transportation').last);
    await tap(t, find.byTooltip('Delete'));
    await tap(t, btn('Delete'));
    final rows = await t.runAsync(() => AppDb.transactions(DateTime.now()));
    expect(rows!.length, 6);
  });
}
