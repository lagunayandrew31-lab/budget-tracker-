class Tx {
  final int? id;
  final String type; // income or expense
  final int amount; // centavos
  final String category;
  final String method;
  final String note;
  final DateTime date;
  final bool excluded; // kept as a record, but left out of totals

  Tx({this.id, required this.type, required this.amount, required this.category,
      required this.method, this.note = '', required this.date, this.excluded = false});

  Map<String, Object?> toMap() => {
        'type': type,
        'amount': amount,
        'category': category,
        'method': method,
        'note': note,
        'date': date.toIso8601String(),
        'excluded': excluded ? 1 : 0,
      };

  factory Tx.fromMap(Map<String, Object?> m) => Tx(
        id: m['id'] as int,
        type: m['type'] as String,
        amount: m['amount'] as int,
        category: m['category'] as String,
        method: m['method'] as String,
        note: (m['note'] as String?) ?? '',
        date: DateTime.parse(m['date'] as String),
        excluded: m['excluded'] == 1,
      );
}

/// What one person owes the user for a shared expense.
class SplitShare {
  final int id;
  final String person;
  final int amount; // centavos
  final bool paid;

  SplitShare.fromMap(Map<String, Object?> m)
      : id = m['id'] as int,
        person = m['person'] as String,
        amount = m['amount'] as int,
        paid = m['paid'] == 1;
}

/// Each person's equal share, counting the user. Leftover centavos stay with the user.
int equalShare(int amount, int others) => amount ~/ (others + 1);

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
