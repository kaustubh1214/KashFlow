import 'dart:convert';
import 'dart:io';

import 'package:kashflow/app_state.dart';
import 'package:kashflow/capture/capture_source.dart';
import 'package:kashflow/capture/parser.dart';
import 'package:kashflow/cloud/api.dart';
import 'package:kashflow/data/tx.dart';
import 'package:kashflow/data/tx_store.dart';

MessageParser parser() => MessageParser(
  jsonDecode(File('assets/rules/rules.json').readAsStringSync())
      as Map<String, dynamic>,
);

AppState appWith(TxStore store, [CaptureSource? source]) => AppState(
  store: store,
  source: source ?? FakeSource(),
  loadParser: () async => parser(),
);

class FakeSource implements CaptureSource {
  FakeSource([List<CapturedMessage> waiting = const []])
    : _waiting = [...waiting];

  final List<CapturedMessage> _waiting;

  void add(CapturedMessage message) => _waiting.add(message);

  @override
  set onQueued(void Function()? callback) {}

  @override
  Future<CaptureStatus> status() async => (sms: true, notifications: true);

  @override
  Future<bool> requestSms() async => true;

  @override
  Future<void> openNotificationAccess() async {}

  @override
  Future<void> openAppSettings() async {}

  @override
  Future<int> importSms(int days) async => 0;

  @override
  Future<List<CapturedMessage>> pending() async => [..._waiting];

  @override
  Future<void> ack(List<int> ids) async =>
      _waiting.removeWhere((m) => ids.contains(m.id));

  @override
  Future<void> clear() async => _waiting.clear();
}

/// For widget tests, which can't wait for a real database.
class MemoryTxStore implements TxStore {
  MemoryTxStore([Iterable<Tx> initial = const []])
    : _rows = {for (final t in initial) t.id: t};

  final Map<String, Tx> _rows;
  final _settings = <String, String>{};

  @override
  Future<List<Tx>> load() async =>
      _rows.values.toList()..sort((a, b) => b.at.compareTo(a.at));

  @override
  Future<void> save(Tx tx, {bool byUser = false}) async => _rows[tx.id] = tx;

  @override
  Future<void> remove(String id) async => _rows.remove(id);

  @override
  Future<bool> wasRemoved(String id) async => false;

  @override
  Future<void> clear({required bool alsoFromBackup}) async => _rows.clear();

  @override
  Future<void> eraseMessagesBefore(DateTime time) async {}

  @override
  Future<String?> setting(String name) async => _settings[name];

  @override
  Future<void> saveSetting(String name, String? value) async =>
      value == null ? _settings.remove(name) : _settings[name] = value;

  @override
  Future<List<Map<String, Object?>>> unsent(int limit) async => [];

  @override
  Future<void> markSent(List<Map<String, Object?>> changes) async {}

  @override
  Future<void> markAllUnsent() async {}

  @override
  Future<void> applyBackup(List<Map<String, Object?>> changes) async {}
}

/// Follows the same rules as backend/main.py.
class FakeServer implements Api {
  final _passwords = <String, String>{};
  final _codes = <String, String>{};
  final _tokens = <String, String>{};
  final _saved = <String, Map<String, Map<String, Object?>>>{};
  int _seq = 0;
  int pageSize = 500;
  bool offline = false;
  int requests = 0;

  /// Runs while a request is on its way.
  Future<void> Function()? meanwhile;

  /// What the AI says, or null while it is busy.
  String? aiAnswer = 'Travel took the most, ₹900.';

  /// The last question, for checking what leaves the phone.
  Map<String, Object?> lastQuestion = const {};

  void logEveryoneOut() => _tokens.clear();

  Map<String, Object?> _logIn(String email) {
    final token = 'token-${++_seq}';
    _tokens[token] = email;
    return {'token': token};
  }

  @override
  Future<Map<String, Object?>> post(
    String path,
    Map<String, Object?> body, {
    String? token,
    Duration wait = Duration.zero,
  }) async {
    requests++;
    if (offline) throw const ApiError(0, 'Check your internet and try again.');
    // What the network would do, so tests catch anything JSON can't carry.
    final sent = jsonDecode(jsonEncode(body)) as Map<String, Object?>;
    final during = meanwhile;
    meanwhile = null;
    await during?.call();
    final email = (sent['email'] as String?)?.trim().toLowerCase();
    switch (path) {
      case '/auth/signup':
        if (_passwords.containsKey(email)) {
          throw const ApiError(409, 'This email already has an account.');
        }
        _passwords[email!] = sent['password']! as String;
        _codes[email] = 'ABCDE-FGHJK-MNPQR-STUVW';
        return {..._logIn(email), 'recovery_code': _codes[email]};
      case '/auth/login':
        if (_passwords[email] != sent['password']) {
          throw const ApiError(401, 'Wrong email or password.');
        }
        return _logIn(email!);
      case '/auth/logout':
        _tokens.remove(token);
        return {};
    }
    final user = _tokens[token];
    if (user == null) throw const ApiError(401, 'Please log in again.');
    if (path == '/ai/ask') {
      lastQuestion = sent;
      if (aiAnswer == null) {
        throw const ApiError(503, 'The free AI models are busy right now.');
      }
      return {'answer': aiAnswer};
    }
    if (path == '/ai/categories') {
      lastQuestion = sent;
      return {
        'categories': {
          for (final name in (sent['names']! as List).cast<String>())
            name: 'Groceries',
        },
      };
    }
    if (path == '/account/delete') {
      if (_passwords[user] != sent['password']) {
        throw const ApiError(403, 'Wrong password.');
      }
      _passwords.remove(user);
      _saved.remove(user);
      _tokens.removeWhere((_, email) => email == user);
      return {};
    }
    final saved = _saved.putIfAbsent(user, () => {});
    for (final c in (sent['changes']! as List).cast<Map<String, Object?>>()) {
      final old = saved[c['id']];
      if (old == null ||
          (c['updated_ms']! as int) > (old['updated_ms']! as int)) {
        saved[c['id']! as String] = {...c, 'seq': ++_seq};
      }
    }
    final since = sent['since']! as int;
    final rows = saved.values.where((c) => (c['seq']! as int) > since).toList()
      ..sort((a, b) => (a['seq']! as int).compareTo(b['seq']! as int));
    final page = rows.take(pageSize).toList();
    return {
      'changes': [
        for (final c in page) {...c}..remove('seq'),
      ],
      'since': page.isEmpty ? since : page.last['seq'],
      'more': page.length == pageSize,
    };
  }
}
