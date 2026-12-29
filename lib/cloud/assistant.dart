import 'package:flutter/foundation.dart';

import '../app_state.dart';
import '../data/tx.dart';
import '../ui/format.dart';
import 'api.dart';
import 'backup.dart';

class Turn {
  Turn(this.question);

  final String question;
  String? answer;
  String? problem;

  bool get waiting => answer == null && problem == null;
}

/// Answers about spending from free AI models, through the KashFlow server.
/// Nothing is sent before the user has agreed, see [AppState.useAi].
class Assistant extends ChangeNotifier {
  Assistant({required this.app, required this.backup});

  final AppState app;
  final Backup backup;

  static const _wait = Duration(seconds: 70);

  /// Kept until the app closes, never saved.
  final List<Turn> turns = [];
  bool _disposed = false;

  bool get ready => app.useAi && backup.signedIn;
  bool get waiting => turns.lastOrNull?.waiting ?? false;

  Future<void> ask(String question) async {
    final text = question.trim();
    if (text.isEmpty || waiting || !ready) return;
    // A question that failed is replaced, not repeated.
    turns.removeWhere((t) => t.answer == null);
    final earlier = [
      for (final t in turns.skip(turns.length > 3 ? turns.length - 3 : 0))
        {'question': t.question, 'answer': t.answer},
    ];
    final turn = Turn(text);
    turns.add(turn);
    _tell();
    try {
      final reply = await backup.request('/ai/ask', {
        'question': text,
        'figures': figures(app, DateTime.now()),
        'earlier': earlier,
      }, wait: _wait);
      turn.answer = reply['answer'] as String?;
      if (turn.answer == null) turn.problem = 'No answer came back. Ask again.';
    } on ApiError catch (e) {
      turn.problem = e.message;
    }
    _tell();
  }

  /// Names in "Other" that a model could know. At most what one request takes.
  List<String> get unsortedNames => {
    for (final t in app.unsorted)
      if (t.payee != null && _public(t.title) == t.title) t.title,
  }.take(40).toList();

  /// A category for each name the AI is sure about.
  Future<Map<String, String>> suggest(List<String> names) async {
    final reply = await backup.request('/ai/categories', {
      'names': names,
    }, wait: _wait);
    final found = reply['categories'];
    return {
      if (found is Map<String, Object?>)
        for (final name in names)
          if (categories.contains(found[name])) name: found[name]! as String,
    };
  }

  void _tell() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// A name that is fit to send: a UPI ID can be somebody's phone number.
String _public(String name) {
  final clean = name.replaceAll(RegExp(r'\d{5,}'), 'number').trim();
  return clean.length > 60 ? clean.substring(0, 60) : clean;
}

/// Rent, and payments no rule knows, mostly go to people. Their names stay on
/// the phone.
bool _isPrivate(Tx t) => t.category == 'Other' || t.category == 'Rent';

double _rupees(int paise) => paise / 100;

/// Everything the AI gets to see: totals, and the shops that were paid most.
/// Never a message, an account, a bank or a person's name.
Map<String, Object?> figures(AppState app, DateTime now) => {
  'today': '${now.day} ${monthName(now)} ${now.year}',
  if (app.budgetPaise case final budget?) 'monthly_budget': _rupees(budget),
  'months': [
    for (var back = 0; back < 4; back++)
      ?_month(app, DateTime(now.year, now.month - back), now),
  ],
};

Map<String, Object?>? _month(AppState app, DateTime month, DateTime now) {
  final spent = app.inMonth(month).toList();
  final received = app.receivedIn(month);
  if (spent.isEmpty && received == 0) return null;
  final inProgress = month.year == now.year && month.month == now.month;

  Map<String, List<Tx>> by(Iterable<Tx> items, String Function(Tx) key) {
    final groups = <String, List<Tx>>{};
    for (final t in items) {
      groups.putIfAbsent(key(t), () => []).add(t);
    }
    return groups;
  }

  final shops = spent.where((t) => !_isPrivate(t));
  final payees = by(shops, (t) => _public(t.title)).entries.toList()
    ..sort(
      (a, b) => AppState.total(b.value).compareTo(AppState.total(a.value)),
    );
  final largest = [...spent]
    ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise));
  return {
    'month': '${monthName(month)} ${month.year}',
    'in_progress': inProgress,
    'spent': _rupees(AppState.total(spent)),
    if (!inProgress)
      'spent_by_same_day': _rupees(
        AppState.total(spent.where((t) => t.at.day <= now.day)),
      ),
    'received': _rupees(received),
    'categories': {
      for (final e in by(spent, (t) => t.category).entries.take(30))
        e.key: _rupees(AppState.total(e.value)),
    },
    'paid_most_to': [
      for (final p in payees.take(12))
        {
          'name': p.key,
          'total': _rupees(AppState.total(p.value)),
          'times': p.value.length,
        },
    ],
    'largest_payments': [
      for (final t in largest.take(6))
        {
          'name': _isPrivate(t) ? 'Hidden name' : _public(t.title),
          'amount': _rupees(t.amountPaise),
          'day': t.at.day,
          'category': t.category,
        },
    ],
  };
}
