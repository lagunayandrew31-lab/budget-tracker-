import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import '../models/models.dart';

class AppDb {
  static Database? _db;

  // Not 'budget_tracker.db': earlier versions used that name with different tables.
  static const _file = 'budget_tracker_v2.db';

  static Future<String> _path() async {
    if (kIsWeb) {
      databaseFactory = databaseFactoryFfiWeb;
      return _file;
    }
    return p.join(await getDatabasesPath(), _file);
  }

  static Future<Database> get db async => _db ??= await openDatabase(
        await _path(),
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
