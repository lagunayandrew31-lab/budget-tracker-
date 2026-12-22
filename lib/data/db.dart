import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import '../models/models.dart';
import 'assistant_api.dart' show DayTotal;

class AppDb {
  static Future<Database>? _db;

  // Earlier versions used _oldFile, some with different tables, so records are
  // copied into a new file. The old one is kept until the user clears all data.
  static const _file = 'budget_tracker_v2.db';
  static const _oldFile = 'budget_tracker.db';

  static Future<String> _path(String file) async {
    if (kIsWeb) {
      databaseFactory = databaseFactoryFfiWeb;
      return file;
    }
    return p.join(await getDatabasesPath(), file);
  }

  /// Opened once and shared, so the import cannot run twice at the same time.
  static Future<Database> get db => _db ??= _open().onError((Object e, StackTrace s) {
        _db = null; // let "Try again" reopen it
        Error.throwWithStackTrace(e, s);
      });

  static Future<Database> _open() async {
    final d = await _openFile();
    try {
      await _importOld(d);
    } catch (e) {
      // The import is all or nothing and is tried again on the next launch.
      debugPrint('Old records not imported: ${e.runtimeType}');
    }
    return d;
  }

  static Future<void> _importOld(Database d) async {
    await d.execute('CREATE TABLE IF NOT EXISTS imports(file TEXT PRIMARY KEY)');
    if ((await d.query('imports', where: 'file = ?', whereArgs: [_oldFile])).isNotEmpty) return;
    final path = await _path(_oldFile);
    if (!await databaseExists(path)) return;

    final old = await openDatabase(path);
    final List<Map<String, Object?>> txs, budgets;
    try {
      txs = await old.query('transactions', orderBy: 'date, id');
      budgets = await old.query('budgets');
    } finally {
      await old.close();
    }

    int centavos(Object? pesos) => ((pesos as num) * 100).round();
    await d.transaction((t) async {
      final batch = t.batch();
      for (final m in txs) {
        // Files with payment_method hold pesos; the others already hold centavos.
        final pesos = m.containsKey('payment_method');
        batch.insert('transactions', {
          'type': m['type'],
          'amount': pesos ? centavos(m['amount']) : m['amount'],
          'category': m['category'],
          'method': pesos ? m['payment_method'] : m['method'],
          'note': pesos ? m['notes'] : m['note'],
          'date': m['date'],
        });
      }
      for (final m in budgets) {
        final limit = m.containsKey('limit_amount') ? m['limit_amount'] as int : centavos(m['amount']);
        if (limit <= 0) continue;
        // A budget already set in this version wins.
        batch.insert('budgets', {'category': m['category'], 'limit_amount': limit, 'month': m['month']},
            conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      batch.insert('imports', {'file': _oldFile});
      await batch.commit(noResult: true);
    });
  }

  /// Permanently erases every record, including the file from earlier versions.
  static Future<void> clearAll() async {
    final d = await db;
    await deleteDatabase(await _path(_oldFile));
    await d.transaction((t) async {
      await t.delete('splits');
      await t.delete('transactions');
      await t.delete('budgets');
    });
    await d.execute('VACUUM'); // drop erased rows from the file itself
  }

  @visibleForTesting
  static Future<void> close() async {
    await (await _db)?.close();
    _db = null;
  }

  static Future<Database> _openFile() async => openDatabase(
        await _path(_file),
        version: 2,
        onCreate: (d, v) async {
          await d.execute('CREATE TABLE transactions('
              'id INTEGER PRIMARY KEY AUTOINCREMENT, type TEXT NOT NULL, '
              'amount INTEGER NOT NULL, category TEXT NOT NULL, method TEXT NOT NULL, '
              'note TEXT, date TEXT NOT NULL, excluded INTEGER NOT NULL DEFAULT 0)');
          await d.execute(_createSplits);
          await d.execute('CREATE TABLE budgets('
              'id INTEGER PRIMARY KEY AUTOINCREMENT, category TEXT NOT NULL, '
              'limit_amount INTEGER NOT NULL, month TEXT NOT NULL, UNIQUE(category, month))');
        },
        onUpgrade: (d, from, to) async {
          await d.execute('ALTER TABLE transactions ADD COLUMN excluded INTEGER NOT NULL DEFAULT 0');
          await d.execute(_createSplits);
        },
      );

  static const _createSplits = 'CREATE TABLE splits('
      'id INTEGER PRIMARY KEY AUTOINCREMENT, tx_id INTEGER NOT NULL, person TEXT NOT NULL, '
      'amount INTEGER NOT NULL, paid INTEGER NOT NULL DEFAULT 0, UNIQUE(tx_id, person))';

  static String _key(DateTime m) => '${m.year}-${m.month.toString().padLeft(2, '0')}';

  static Future<List<Tx>> transactions(DateTime month) async {
    final d = await db;
    final rows = await d.query('transactions',
        where: 'date >= ? AND date < ?',
        whereArgs: [
          DateTime(month.year, month.month).toIso8601String(),
          DateTime(month.year, month.month + 1).toIso8601String(),
        ],
        orderBy: 'date DESC');
    return rows.map(Tx.fromMap).toList();
  }

  static Future<int> insertTx(Tx t) async => (await db).insert('transactions', t.toMap());

  static Future<List<DayTotal>> dayTotals() async {
    final rows = await (await db).rawQuery('SELECT substr(date, 1, 10) AS day, type, category, SUM(amount) AS amount '
        'FROM transactions WHERE excluded = 0 GROUP BY day, type, category');
    return [
      for (final r in rows)
        (
          day: DateTime.parse(r['day'] as String),
          type: r['type'] as String,
          category: r['category'] as String,
          amount: r['amount'] as int
        ),
    ];
  }

  static Future<Tx?> transaction(int id) async {
    final rows = await (await db).query('transactions', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Tx.fromMap(rows.single);
  }

  /// Newest matches from every month.
  static Future<List<Tx>> search(String text) async {
    final q = '%${text.trim().replaceAllMapped(RegExp(r'[\\%_]'), (m) => '\\${m[0]}')}%';
    final rows = await (await db).query('transactions',
        where: r"category LIKE ? ESCAPE '\' OR note LIKE ? ESCAPE '\' OR method LIKE ? ESCAPE '\'",
        whereArgs: [q, q, q],
        orderBy: 'date DESC',
        limit: 200);
    return rows.map(Tx.fromMap).toList();
  }

  /// Saves an edit and keeps any split in step with the new amount.
  static Future<void> updateTx(Tx t) async => (await db).transaction((d) async {
        await d.update('transactions', t.toMap(), where: 'id = ?', whereArgs: [t.id]);
        if (t.type != 'expense') {
          await d.delete('splits', where: 'tx_id = ?', whereArgs: [t.id]);
          return;
        }
        final people = await d.query('splits', where: 'tx_id = ?', whereArgs: [t.id]);
        if (people.isEmpty) return;
        await d.update('splits', {'amount': equalShare(t.amount, people.length)},
            where: 'tx_id = ?', whereArgs: [t.id]);
      });

  static Future<void> setExcluded(int id, bool excluded) async => (await db)
      .update('transactions', {'excluded': excluded ? 1 : 0}, where: 'id = ?', whereArgs: [id]);

  static Future<void> deleteTx(int id) async => (await db).transaction((d) async {
        await d.delete('splits', where: 'tx_id = ?', whereArgs: [id]);
        await d.delete('transactions', where: 'id = ?', whereArgs: [id]);
      });

  static Future<List<SplitShare>> splits(int txId) async {
    final rows = await (await db).query('splits', where: 'tx_id = ?', whereArgs: [txId], orderBy: 'person');
    return rows.map(SplitShare.fromMap).toList();
  }

  /// Splits [t] equally with [people]. Anyone already marked as paid back stays marked.
  static Future<void> saveSplits(Tx t, Set<String> people) async => (await db).transaction((d) async {
        final old = await d.query('splits', where: 'tx_id = ? AND paid = 1', whereArgs: [t.id]);
        final paid = {for (final m in old) m['person']};
        await d.delete('splits', where: 'tx_id = ?', whereArgs: [t.id]);
        for (final person in people) {
          await d.insert('splits', {
            'tx_id': t.id,
            'person': person,
            'amount': equalShare(t.amount, people.length),
            'paid': paid.contains(person) ? 1 : 0,
          });
        }
      });

  static Future<void> setSplitPaid(int id, bool paid) async =>
      (await db).update('splits', {'paid': paid ? 1 : 0}, where: 'id = ?', whereArgs: [id]);

  static Future<List<Budget>> budgets(DateTime month) async {
    final rows = await (await db).query('budgets', where: 'month = ?', whereArgs: [_key(month)], orderBy: 'category');
    return rows.map(Budget.fromMap).toList();
  }

  static Future<void> saveBudget(Budget b, DateTime month) async => (await db).insert(
        'budgets',
        {'category': b.category, 'limit_amount': b.limit, 'month': _key(month)},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  static Future<void> deleteBudget(int id) async =>
      (await db).delete('budgets', where: 'id = ?', whereArgs: [id]);
}
