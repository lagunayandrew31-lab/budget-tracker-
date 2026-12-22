import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import '../models/models.dart';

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
        version: 1,
        onCreate: (d, v) async {
          await d.execute('CREATE TABLE transactions('
              'id INTEGER PRIMARY KEY AUTOINCREMENT, type TEXT NOT NULL, '
              'amount INTEGER NOT NULL, category TEXT NOT NULL, method TEXT NOT NULL, '
              'note TEXT, date TEXT NOT NULL)');
          await d.execute('CREATE TABLE budgets('
              'id INTEGER PRIMARY KEY AUTOINCREMENT, category TEXT NOT NULL, '
              'limit_amount INTEGER NOT NULL, month TEXT NOT NULL, UNIQUE(category, month))');
        },
      );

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

  static Future<void> insertTx(Tx t) async => (await db).insert('transactions', t.toMap());

  static Future<void> deleteTx(int id) async =>
      (await db).delete('transactions', where: 'id = ?', whereArgs: [id]);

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
