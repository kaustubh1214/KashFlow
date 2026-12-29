import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import 'tx.dart';

/// Where payments and settings are kept on the phone.
abstract interface class TxStore {
  /// Newest first, without removed ones.
  Future<List<Tx>> load();

  /// [byUser] marks an edit the user made. It beats anything read
  /// automatically, also when another phone reads the same message later.
  Future<void> save(Tx tx, {bool byUser = false});

  /// Forgets the details but remembers the ID, so importing old SMS does not
  /// bring the payment back.
  Future<void> remove(String id);

  /// True if the user removed this payment.
  Future<bool> wasRemoved(String id);

  /// Removes every payment. [alsoFromBackup] keeps the bare IDs until the
  /// backup has been told.
  Future<void> clear({required bool alsoFromBackup});

  Future<void> eraseMessagesBefore(DateTime time);

  Future<String?> setting(String name);
  Future<void> saveSetting(String name, String? value);

  /// Changes the backup does not have yet, in the form the server expects.
  /// Payments the user still has to check are left out.
  Future<List<Map<String, Object?>>> unsent(int limit);
  Future<void> markSent(List<Map<String, Object?>> changes);
  Future<void> markAllUnsent();

  /// Saves changes that came from the backup.
  Future<void> applyBackup(List<Map<String, Object?>> changes);
}

class SqfliteTxStore implements TxStore {
  SqfliteTxStore({this.factory, this.path});

  /// Only set by tests.
  final DatabaseFactory? factory;
  final String? path;

  static const _live = 0;
  static const _removed = 1;

  /// Removed by "Delete all payments". Unlike [_removed], importing the same
  /// message again brings it back.
  static const _cleared = 2;

  static const _blank =
      'sent = 0, updated = MAX(?, updated + 1), amount_paise = 0, '
      'payee = NULL, account = NULL, bank = NULL, ref = NULL, '
      'balance_paise = NULL, review_reason = NULL, raw = NULL';

  Future<Database>? _opening;

  Future<Database> get _db => _opening ??= _open();

  Future<Database> _open() async {
    final source = factory ?? databaseFactory;
    return source.openDatabase(
      path ?? '${await source.getDatabasesPath()}/kashflow.db',
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE tx (
              id TEXT PRIMARY KEY,
              amount_paise INTEGER NOT NULL,
              is_debit INTEGER NOT NULL,
              at INTEGER NOT NULL,
              source TEXT NOT NULL,
              payee TEXT,
              account TEXT,
              bank TEXT,
              ref TEXT,
              balance_paise INTEGER,
              channel TEXT NOT NULL,
              category TEXT NOT NULL,
              transfer INTEGER NOT NULL,
              review_reason TEXT,
              raw TEXT,
              updated INTEGER NOT NULL DEFAULT 0,
              removed INTEGER NOT NULL DEFAULT 0,
              sent INTEGER NOT NULL DEFAULT 0
            )
          ''');
          await db.execute('CREATE INDEX tx_at ON tx (at)');
          await db.execute(
            'CREATE TABLE settings (name TEXT PRIMARY KEY, value TEXT)',
          );
        },
        onUpgrade: (db, from, to) async {
          for (final column in ['updated', 'removed', 'sent']) {
            await db.execute(
              'ALTER TABLE tx ADD COLUMN $column INTEGER NOT NULL DEFAULT 0',
            );
          }
          await db.execute('UPDATE tx SET updated = at');
          await db.execute(
            'CREATE TABLE settings (name TEXT PRIMARY KEY, value TEXT)',
          );
          await db.execute(
            "INSERT INTO settings SELECT name, 'yes' FROM flags",
          );
          await db.execute('DROP TABLE flags');
        },
      ),
    );
  }

  static int get _now => DateTime.now().millisecondsSinceEpoch;

  @override
  Future<List<Tx>> load() async {
    final rows = await (await _db).query(
      'tx',
      where: 'removed = $_live',
      orderBy: 'at DESC',
    );
    return rows.map(Tx.fromRow).toList();
  }

  @override
  Future<void> save(Tx tx, {bool byUser = false}) async {
    await (await _db).transaction((db) async {
      final old = await _find(db, tx.id);
      final time = byUser ? _now : tx.at.millisecondsSinceEpoch;
      await db.insert('tx', {
        ...tx.toRow(),
        'updated': old == null
            ? time
            : math.max(time, (old['updated']! as int) + 1),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  static Future<Map<String, Object?>?> _find(
    DatabaseExecutor db,
    String id,
  ) async {
    final rows = await db.query(
      'tx',
      columns: ['updated', 'removed', 'sent'],
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows.firstOrNull;
  }

  @override
  Future<void> remove(String id) async {
    await (await _db).rawUpdate(
      'UPDATE tx SET removed = $_removed, $_blank WHERE id = ?',
      [_now, id],
    );
  }

  @override
  Future<bool> wasRemoved(String id) async =>
      (await _find(await _db, id))?['removed'] == _removed;

  @override
  Future<void> clear({required bool alsoFromBackup}) async {
    final db = await _db;
    if (alsoFromBackup) {
      await db.rawUpdate('UPDATE tx SET removed = $_cleared, $_blank', [_now]);
    } else {
      await db.delete('tx');
    }
  }

  @override
  Future<void> eraseMessagesBefore(DateTime time) async {
    await (await _db).update(
      'tx',
      {'raw': null},
      where: 'raw IS NOT NULL AND at < ?',
      whereArgs: [time.millisecondsSinceEpoch],
    );
  }

  @override
  Future<String?> setting(String name) async {
    final rows = await (await _db).query(
      'settings',
      where: 'name = ?',
      whereArgs: [name],
    );
    return rows.firstOrNull?['value'] as String?;
  }

  @override
  Future<void> saveSetting(String name, String? value) async {
    final db = await _db;
    if (value == null) {
      await db.delete('settings', where: 'name = ?', whereArgs: [name]);
    } else {
      await db.insert('settings', {
        'name': name,
        'value': value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  @override
  Future<List<Map<String, Object?>>> unsent(int limit) async {
    final rows = await (await _db).query(
      'tx',
      where: 'sent = 0 AND review_reason IS NULL',
      orderBy: 'updated',
      limit: limit,
    );
    return [
      for (final r in rows)
        {
          'id': r['id'],
          'amount_paise': r['amount_paise'],
          'is_debit': r['is_debit'] == 1,
          'at_ms': r['at'],
          'payee': _short(r['payee'], 200),
          'account': r['account'],
          'bank': _short(r['bank'], 60),
          'channel': r['channel'],
          'category': _short(r['category'], 60),
          'transfer': r['transfer'] == 1,
          'deleted': r['removed'] != _live,
          'updated_ms': r['updated'],
        },
    ];
  }

  /// The server refuses a whole batch if one text is too long or broken.
  static String? _short(Object? text, int most) => text == null
      ? null
      : String.fromCharCodes(
          (text as String).runes
              .where((c) => c != 0 && (c < 0xD800 || c > 0xDFFF))
              .take(most),
        );

  @override
  Future<void> markSent(List<Map<String, Object?>> changes) async {
    final batch = (await _db).batch();
    for (final c in changes) {
      // A payment edited while it was being sent has a newer time, and stays
      // unsent.
      batch.rawUpdate('UPDATE tx SET sent = 1 WHERE id = ? AND updated = ?', [
        c['id'],
        c['updated_ms'],
      ]);
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<void> markAllUnsent() async {
    await (await _db).update('tx', {'sent': 0});
  }

  @override
  Future<void> applyBackup(List<Map<String, Object?>> changes) async {
    await (await _db).transaction((db) async {
      for (final c in changes) {
        final id = c['id']! as String;
        final updated = c['updated_ms']! as int;
        final old = await _find(db, id);
        if (old != null &&
            old['sent'] == 0 &&
            (old['updated']! as int) > updated) {
          continue; // This phone has a newer edit that is still to be sent.
        }
        final deleted = c['deleted'] == true;
        final row = <String, Object?>{
          'amount_paise': c['amount_paise'],
          'is_debit': c['is_debit'] == true ? 1 : 0,
          'at': c['at_ms'],
          'payee': c['payee'],
          'account': c['account'],
          'bank': c['bank'],
          'channel': c['channel'],
          'category': c['category'],
          'transfer': c['transfer'] == true ? 1 : 0,
          'review_reason': null,
          'updated': updated,
          'removed': !deleted
              ? _live
              // The server repeats what this phone just told it.
              : old?['removed'] == _cleared
              ? _cleared
              : _removed,
          'sent': 1,
        };
        if (old != null && old['removed'] == _live && !deleted) {
          // Keeps what only this phone knows, such as the original message.
          await db.update('tx', row, where: 'id = ?', whereArgs: [id]);
        } else {
          await db.insert('tx', {
            'id': id,
            'source': 'backup',
            ...row,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
    });
  }
}
