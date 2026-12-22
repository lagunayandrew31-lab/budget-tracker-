import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../models/models.dart';

/// The website talks to its own server; installed apps use the published one.
final _endpoint = kIsWeb
    ? Uri.base.resolve('/api/chat')
    : Uri.parse('https://budget-tracker.lagunayandrew31.workers.dev/api/chat');

class AssistantException implements Exception {
  final String code;
  const AssistantException(this.code);

  bool get wrongPasscode => code == 'passcode';

  String get message => switch (code) {
        'passcode' => 'That passcode is not correct',
        'not_set_up' => 'The assistant is not set up yet. Add the API key and passcode in Cloudflare.',
        'bad_key' => 'The AI key was not accepted. Check it in Cloudflare.',
        'too_many' => 'Too many messages right now. Wait a minute, then try again.',
        'too_long' => 'That was too much at once. Clear the chat, then try again.',
        'offline' => 'No connection. Check your internet, then try again.',
        _ => 'The assistant could not answer. Please try again.',
      };
}

class AssistantReply {
  final String text;
  final List<Map<String, dynamic>> transactions;
  const AssistantReply(this.text, this.transactions);
}

Future<AssistantReply> askAssistant(http.Client client,
    {required String passcode,
    required List<({bool mine, String text})> messages,
    required Map<String, Object?> data}) async {
  final http.Response r;
  try {
    r = await client
        .post(_endpoint,
            // Encoded because headers only allow plain letters.
            headers: {'content-type': 'application/json', 'x-passcode': Uri.encodeComponent(passcode)},
            body: jsonEncode({
              'messages': [
                for (final m in messages) {'role': m.mine ? 'user' : 'assistant', 'text': m.text}
              ],
              'data': data,
            }))
        .timeout(const Duration(seconds: 100));
  } on TimeoutException {
    throw const AssistantException('ai_error');
  } on http.ClientException {
    throw const AssistantException('offline');
  }
  try {
    final body = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    if (r.statusCode != 200) throw AssistantException(body['error'] as String);
    return AssistantReply(body['reply'] as String, (body['transactions'] as List).cast<Map<String, dynamic>>());
  } on AssistantException {
    rethrow;
  } catch (_) {
    throw const AssistantException('ai_error');
  }
}

/// Money added up per day, type and category, without excluded records.
typedef DayTotal = ({DateTime day, String type, String category, int amount});

/// What the assistant is told. Totals only: notes and names of people stay on the device.
Map<String, Object?> assistantData(
    {required DateTime now,
    required String currency,
    required List<DayTotal> totals,
    required List<Budget> budgets,
    required Map<String, List<String>> categories,
    required List<String> methods}) {
  final ymd = DateFormat('yyyy-MM-dd');
  final today = DateTime(now.year, now.month, now.day);
  DateTime ago(int days) => DateTime(now.year, now.month, now.day - days);

  Map<String, Object?> sum(bool Function(DateTime) inPeriod) {
    final by = {'income': <String, int>{}, 'expense': <String, int>{}};
    for (final t in totals.where((t) => inPeriod(t.day))) {
      by[t.type]![t.category] = (by[t.type]![t.category] ?? 0) + t.amount;
    }
    int all(String type) => by[type]!.values.fold(0, (a, b) => a + b);
    Map<String, num> amounts(String type) => by[type]!.map((k, v) => MapEntry(k, v / 100));
    return {
      'income': all('income') / 100,
      'expenses': all('expense') / 100,
      'left': (all('income') - all('expense')) / 100,
      if (all('expense') > 0) 'expenses_by_category': amounts('expense'),
      if (all('income') > 0) 'income_by_category': amounts('income'),
    };
  }

  bool sameMonth(DateTime d, DateTime m) => d.year == m.year && d.month == m.month;
  final monday = ago(now.weekday - 1);
  final lastMonth = DateTime(now.year, now.month - 1);
  final spent = sum((d) => sameMonth(d, now))['expenses_by_category'] as Map<String, num>? ?? const {};
  return {
    'today': ymd.format(now),
    'weekday': DateFormat('EEEE').format(now),
    'currency': currency,
    'categories': categories,
    'payment_methods': methods,
    'totals': {
      'today': sum((d) => d == today),
      'yesterday': sum((d) => d == ago(1)),
      'this_week_since_monday': sum((d) => !d.isBefore(monday) && !d.isAfter(today)),
      'last_7_days': sum((d) => d.isAfter(ago(7)) && !d.isAfter(today)),
      'this_month': sum((d) => sameMonth(d, now)),
      'last_month': sum((d) => sameMonth(d, lastMonth)),
      'all_time': sum((_) => true),
    },
    'earlier_months': {
      for (var i = 2; i < 12; i++)
        if (DateTime(now.year, now.month - i) case final m when totals.any((t) => sameMonth(t.day, m)))
          DateFormat('yyyy-MM').format(m): sum((d) => sameMonth(d, m)),
    },
    'expenses_per_day_last_31_days': {
      for (var i = 0; i < 31; i++)
        if (sum((d) => d == ago(i))['expenses'] case final num e when e > 0) ymd.format(ago(i)): e,
    },
    'budgets_this_month': {
      for (final b in budgets) b.category: {'limit': b.limit / 100, 'spent': spent[b.category] ?? 0},
    },
  };
}
