class Tx {
  final int? id;
  final String type; // income or expense
  final int amount; // centavos
  final String category;
  final String method;
  final String note;
  final DateTime date;

  Tx({this.id, required this.type, required this.amount, required this.category,
      required this.method, this.note = '', required this.date});

  Map<String, Object?> toMap() => {
        'type': type,
        'amount': amount,
        'category': category,
        'method': method,
        'note': note,
        'date': date.toIso8601String(),
      };

  factory Tx.fromMap(Map<String, Object?> m) => Tx(
        id: m['id'] as int,
        type: m['type'] as String,
        amount: m['amount'] as int,
        category: m['category'] as String,
        method: m['method'] as String,
        note: (m['note'] as String?) ?? '',
        date: DateTime.parse(m['date'] as String),
      );
}

class Budget {
  final int? id;
  final String category;
  final int limit; // centavos

  Budget({this.id, required this.category, required this.limit});

  factory Budget.fromMap(Map<String, Object?> m) => Budget(
        id: m['id'] as int,
        category: m['category'] as String,
        limit: m['limit_amount'] as int,
      );
}
