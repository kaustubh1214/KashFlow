import 'dart:async';

import 'package:flutter/foundation.dart';

import '../app_state.dart';
import 'api.dart';

/// The user's account, and keeping its copy of the payments up to date.
///
/// The phone always has the main copy. Nothing here can block tracking.
class Backup extends ChangeNotifier {
  Backup({required this.app, required this.api});

  final AppState app;
  final Api api;

  static const _batch = 500;

  String? _token;
  String? _email;
  String? _recoveryCode;
  DateTime? _lastBackup;
  String? _problem;
  Future<void>? _running;
  bool _again = false;
  Timer? _soon;
  bool _disposed = false;

  bool get signedIn => _token != null;
  String? get email => _email;
  DateTime? get lastBackup => _lastBackup;
  bool get working => _running != null;

  /// Why the last backup did not finish, or null.
  String? get problem => _problem;

  /// Kept only until the user says they have written it down.
  String? get recoveryCode => _recoveryCode;

  Future<void> start() async {
    final store = app.store;
    _token = await store.setting('token');
    _email = await store.setting('email');
    _recoveryCode = await store.setting('recovery_code');
    final last = int.tryParse(await store.setting('last_backup') ?? '');
    _lastBackup = last == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(last);
    app.onChanged = _backUpSoon;
    _tell();
    unawaited(run());
  }

  Future<void> signUp(String email, String password) async {
    final reply = await api.post('/auth/signup', {
      'email': email,
      'password': password,
    });
    await _signedIn(email, reply);
  }

  Future<void> logIn(String email, String password) async {
    final reply = await api.post('/auth/login', {
      'email': email,
      'password': password,
    });
    await _signedIn(email, reply);
  }

  Future<void> resetPassword(
    String email,
    String recoveryCode,
    String password,
  ) async {
    final reply = await api.post('/auth/reset', {
      'email': email,
      'recovery_code': recoveryCode,
      'new_password': password,
    });
    await _signedIn(email, reply);
  }

  Future<void> _signedIn(String email, Map<String, Object?> reply) async {
    final store = app.store;
    // This may be a different account, so compare everything again.
    await store.saveSetting('since', null);
    await store.markAllUnsent();
    await store.saveSetting('email', _email = email.trim().toLowerCase());
    final code = reply['recovery_code'] as String?;
    if (code != null) await store.saveSetting('recovery_code', code);
    _recoveryCode = code ?? _recoveryCode;
    await store.saveSetting('token', _token = reply['token']! as String);
    _problem = null;
    _tell();
    unawaited(run());
  }

  /// Sends something for the logged-in user, such as a question to the AI.
  Future<Map<String, Object?>> request(
    String path,
    Map<String, Object?> body, {
    required Duration wait,
  }) async {
    final token = _token;
    try {
      return await api.post(path, body, token: token, wait: wait);
    } on ApiError catch (e) {
      if (e.status == 401 && _token == token) await _loggedOut();
      rethrow;
    }
  }

  /// The login was ended elsewhere, for example by a password reset.
  Future<void> _loggedOut() async {
    await app.store.saveSetting('token', _token = null);
    _tell();
  }

  Future<void> savedRecoveryCode() async {
    await app.store.saveSetting('recovery_code', _recoveryCode = null);
    _tell();
  }

  /// Payments stay on the phone.
  Future<void> logOut() async {
    final token = _token;
    await _forget();
    try {
      await api.post('/auth/logout', const {}, token: token);
    } on ApiError {
      // The phone has already forgotten the login, which is what matters.
    }
  }

  /// Erases the account and its backup. Payments stay on the phone.
  Future<void> deleteAccount(String password) async {
    await api.post('/account/delete', {'password': password}, token: _token);
    await _forget();
  }

  Future<void> _forget() async {
    _soon?.cancel();
    _token = _email = _recoveryCode = _problem = null;
    _lastBackup = null;
    for (final name in [
      'token',
      'email',
      'recovery_code',
      'since',
      'last_backup',
    ]) {
      await app.store.saveSetting(name, null);
    }
    _tell();
  }

  void _backUpSoon() {
    if (!signedIn) return;
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 2), run);
  }

  /// Sends what is new here and fetches what is new there. A call made while
  /// one is running makes that one go round again.
  Future<void> run() {
    if (!signedIn || _disposed) return Future.value();
    _again = true;
    return _running ??= _work().whenComplete(() {
      _running = null;
      _tell();
      // Asked for while the last round was stopping, for example by logging
      // in again.
      if (_again) unawaited(run());
    });
  }

  Future<void> _work() async {
    final token = _token;
    final store = app.store;
    var received = false;
    // Lets run() finish first, so [working] is already true for listeners.
    await null;
    _tell();
    try {
      while (_again) {
        _again = false;
        while (true) {
          final changes = await store.unsent(_batch);
          final reply = await api.post('/sync', {
            'since': int.parse(await store.setting('since') ?? '0'),
            'changes': changes,
          }, token: token);
          if (_token != token) return; // Logged out while waiting.
          final incoming = (reply['changes']! as List)
              .cast<Map<String, Object?>>();
          await store.markSent(changes);
          await store.applyBackup(incoming);
          await store.saveSetting('since', '${reply['since']}');
          received |= incoming.isNotEmpty;
          if (reply['more'] != true && changes.length < _batch) break;
        }
      }
      _problem = null;
      _lastBackup = DateTime.now();
      await store.saveSetting(
        'last_backup',
        '${_lastBackup!.millisecondsSinceEpoch}',
      );
    } on ApiError catch (e) {
      if (_token != token) return;
      _problem = e.message;
      if (e.status == 401) await _loggedOut();
    } finally {
      if (received) await app.reload();
    }
  }

  void _tell() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _soon?.cancel();
    super.dispose();
  }
}
