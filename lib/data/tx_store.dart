import 'package:sqflite/sqflite.dart';

import 'tx.dart';

/// Where payments are kept. Tests use [MemoryTxStore].
abstract interface class TxStore {
  Future<List<Tx>> load();
  Future<void> save(Tx tx);
  Future<void> delete(String id);
  Future<void> clear();
  Future<void> eraseMessagesBefore(DateTime time);
  Future<bool> flag(String name);
  Future<void> setFlag(String name);
}

class SqfliteTxStore implements TxStore {
  Future<Database>? _opening;

  Future<Database> get _db => _opening ??= _open();

  Future<Database> _open() async {
    final folder = await getDatabasesPath();
    return openDatabase(
      '$folder/kashflow.db',
      version: 1,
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
            raw TEXT
          )
        ''');
        await db.execute('CREATE INDEX tx_at ON tx (at)');
        await db.execute('CREATE TABLE flags (name TEXT PRIMARY KEY)');
      },
    );
  }

  @override
  Future<List<Tx>> load() async {
    final rows = await (await _db).query('tx', orderBy: 'at DESC');
    return rows.map(Tx.fromRow).toList();
  }

  @override
  Future<void> save(Tx tx) async {
    await (await _db).insert(
      'tx',
      tx.toRow(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> delete(String id) async {
    await (await _db).delete('tx', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> clear() async {
    await (await _db).delete('tx');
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
  Future<bool> flag(String name) async {
    final rows = await (await _db).query(
      'flags',
      where: 'name = ?',
      whereArgs: [name],
    );
    return rows.isNotEmpty;
  }

  @override
  Future<void> setFlag(String name) async {
    await (await _db).insert('flags', {
      'name': name,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }
}

class MemoryTxStore implements TxStore {
  MemoryTxStore([Iterable<Tx> initial = const []])
    : _rows = {for (final t in initial) t.id: t};

  final Map<String, Tx> _rows;
  final Set<String> _flags = {};

  @override
  Future<List<Tx>> load() async =>
      _rows.values.toList()..sort((a, b) => b.at.compareTo(a.at));

  @override
  Future<void> save(Tx tx) async => _rows[tx.id] = tx;

  @override
  Future<void> delete(String id) async => _rows.remove(id);

  @override
  Future<void> clear() async => _rows.clear();

  @override
  Future<void> eraseMessagesBefore(DateTime time) async {}

  @override
  Future<bool> flag(String name) async => _flags.contains(name);

  @override
  Future<void> setFlag(String name) async => _flags.add(name);
}
