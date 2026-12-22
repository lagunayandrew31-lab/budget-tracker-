import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:budget_tracker/app.dart';
import 'package:budget_tracker/data/assistant_api.dart';
import 'package:budget_tracker/data/db.dart';
import 'package:budget_tracker/features/assistant.dart';
import 'package:budget_tracker/models/models.dart';
import 'package:budget_tracker/providers.dart';
import 'util.dart';

final sent = <http.Request>[];
Map<String, dynamic> get body => jsonDecode(sent.last.body) as Map<String, dynamic>;
late http.Response Function() answer;

http.Response reply(String text, [List<Map<String, Object?>> tx = const []]) =>
    http.Response.bytes(utf8.encode(jsonEncode({'reply': text, 'transactions': tx})), 200);
http.Response error(int status, String code) => http.Response(jsonEncode({'error': code}), status);
String ymd(DateTime d) => d.toIso8601String().substring(0, 10);
Map<String, Object?> tx(num amount, String category, {String? date, String type = 'expense', String method = 'Cash'}) =>
    {'type': type, 'amount': amount, 'category': category, 'method': method, 'note': '', 'date': date ?? ymd(DateTime.now())};

Future<void> tap(WidgetTester t, Finder f) async { await settle(t); await t.tap(f); await settle(t); }
Future<void> say(WidgetTester t, String s) async {
  await t.enterText(find.byType(TextField), s);
  await tap(t, find.byTooltip('Send'));
}

Future<void> open(WidgetTester t, {String? passcode = 'code', Size size = const Size(375, 812), double scale = 1}) async {
  sent.clear();
  await clear(t); await seed(t);
  t.view.devicePixelRatio = 1; t.view.physicalSize = size;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.reset); addTearDown(t.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues({if (passcode != null) 'assistant_passcode': passcode});
  final p = await SharedPreferences.getInstance();
  await t.pumpWidget(ProviderScope(key: UniqueKey(), overrides: [
    prefsProvider.overrideWithValue(p),
    httpClientProvider.overrideWithValue(MockClient((r) async { sent.add(r); return answer(); })),
  ], child: const BudgetApp()));
  await tap(t, find.text('Tell me what you spent'));
}

Future<List<Tx>> all(WidgetTester t) async => (await t.runAsync(() => AppDb.transactions(DateTime.now())))!;

void main() {
  setUpAll(setUpDb);

  testWidgets('saves what the user says, and undo removes it', (t) async {
    await open(t);
    answer = () => reply('Saved.', [tx(250.75, 'food'), tx(99, 'Load', method: 'E-wallet')]);
    await say(t, 'spent 250.75 on food and 99 load');
    expect(find.text('Food, ₱250.75'), findsOneWidget); // matched to the existing category
    final load = (await all(t)).firstWhere((x) => x.category == 'Load');
    expect([load.amount, load.method], [9900, 'E-wallet']);
    expect(await all(t), hasLength(9));

    await tap(t, find.text('Undo').last);
    expect(await all(t), hasLength(8));
    expect(find.textContaining('Removed'), findsOneWidget);

    answer = () => reply('Ok');
    await say(t, 'thanks');
    final messages = body['messages'] as List;
    expect(messages.map((m) => m['role']), ['user', 'assistant', 'user']);
    expect(messages[1]['text'], contains('[Saved: expense 250.75 Food]'));
    expect(messages[1]['text'], contains('[Undone by the user: expense 99.0 Load]'));
    await tap(t, find.byType(BackButton));
    expect(find.text('₱8,076.00'), findsOneWidget); // Home already counts it
  });

  testWidgets('unusable records are not saved', (t) async {
    await open(t);
    answer = () => reply('Saved.', [
      tx(-5, 'Food'), tx(0, 'Food'), tx(5, 'Food', date: '2026-02-31'), tx(5, 'Food', date: 'today'), tx(5, 'x' * 40),
      tx(5, 'Food', date: ymd(DateTime.now().add(const Duration(days: 2)))), tx(5, 'Food', type: 'gift'), {'amount': 5},
    ]);
    await say(t, 'test');
    expect(await all(t), hasLength(7));
    expect(find.textContaining('Not saved: 8 records'), findsOneWidget);
  });

  testWidgets('sends totals but not notes', (t) async {
    await open(t);
    answer = () => reply('You spent ₱7,825.25.');
    await tap(t, find.text('Summary for everything'));
    expect(find.text('You spent ₱7,825.25.'), findsOneWidget);
    final totals = body['data']['totals'];
    expect(totals['all_time']['expenses'], 7825.25);
    expect(totals['all_time']['left'], 20674.75);
    expect(totals['today']['expenses_by_category'], {'Food': 185.5, 'Transportation': 45});
    expect(sent.last.body, isNot(contains('officemates')));
    expect(sent.last.headers['x-passcode'], 'code');
  });

  testWidgets('asks for the passcode, and again when it is wrong', (t) async {
    await open(t, passcode: null);
    expect(find.text('Passcode'), findsOneWidget);
    await tap(t, find.text('Start'));
    expect(find.text('Enter the passcode'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'pera ₱');
    await tap(t, find.text('Start'));
    answer = () => error(401, 'passcode');
    await say(t, 'hi');
    expect(sent.last.headers['x-passcode'], Uri.encodeComponent('pera ₱'));
    expect(find.text('That passcode is not correct'), findsOneWidget);
  });

  testWidgets('a failed message comes back to the box', (t) async {
    await open(t);
    for (final (a, message) in [
      (() => error(503, 'not_set_up'), 'not set up yet'),
      (() => error(429, 'too_many'), 'Too many messages'),
      (() => http.Response('<html>', 502), 'could not answer'),
      (() => throw http.ClientException('x'), 'No connection'),
    ]) {
      answer = a;
      await say(t, 'spent 10 on food');
      expect(find.textContaining(message), findsOneWidget);
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'spent 10 on food');
    }
    expect(await all(t), hasLength(7));
  });

  test('periods', () {
    DayTotal e(DateTime d, int a) => (day: d, type: 'expense', category: 'Food', amount: a);
    final data = assistantData(now: DateTime(2026, 1, 1, 10), currency: '₱', budgets: const [], categories: const {}, methods: const [], totals: [
      e(DateTime(2026, 1, 1), 100), e(DateTime(2025, 12, 31), 200), e(DateTime(2025, 12, 28), 400), e(DateTime(2025, 11, 5), 800),
    ]);
    final totals = data['totals'] as Map;
    num spent(String k) => (totals[k] as Map)['expenses'] as num;
    // January 1, 2026 is a Thursday.
    expect([for (final k in ['today', 'yesterday', 'this_week_since_monday', 'last_7_days', 'this_month', 'last_month', 'all_time']) spent(k)],
        [1, 2, 3, 7, 1, 6, 15]);
    expect((data['earlier_months'] as Map).keys, ['2025-11']);
  });

  for (final (name, size, scale) in [('phone', const Size(375, 812), 1.0), ('small', const Size(320, 640), 1.6), ('wide', const Size(1440, 900), 1.0)]) {
    testWidgets('layout and access $name', (t) async {
      await open(t, size: size, scale: scale);
      if (scale == 1) {
        await expectLater(t, meetsGuideline(textContrastGuideline));
        await expectLater(t, meetsGuideline(androidTapTargetGuideline));
        await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      }
      answer = () => reply('Saved ₱250.00 for Food. You have spent ₱435.50 on food today.', [tx(250, 'Food')]);
      await say(t, 'I spent 250 on food today');
      expect(t.takeException(), isNull);
      if (scale == 1) await expectLater(t, meetsGuideline(textContrastGuideline));
      if (const bool.fromEnvironment('SHOTS')) {
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/chat-$name.png'));
      }
    });
  }
}
