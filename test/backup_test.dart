import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kashflow/app_state.dart';
import 'package:kashflow/capture/capture_source.dart';
import 'package:kashflow/cloud/api.dart';
import 'package:kashflow/cloud/assistant.dart';
import 'package:kashflow/cloud/backup.dart';
import 'package:kashflow/data/tx.dart';
import 'package:kashflow/data/tx_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes.dart';

const _email = 'me@example.com';
const _password = 'correct horse';

final _paid = DateTime.now().subtract(const Duration(days: 2));

CapturedMessage _sms(int id, {String to = 'swiggy@ybl', int rupees = 240}) =>
    CapturedMessage(
      id: id,
      uid: 'sms$id',
      isSms: true,
      sender: 'VM-HDFCBK-S',
      title: '',
      body:
          'Sent Rs.$rupees.00\nFrom HDFC Bank A/C *1001\nTo $to\n'
          'On 12/12/26\nRef 6345123456$id',
      at: _paid.add(Duration(hours: id)),
    );

class _Phone {
  _Phone(this.app, this.backup, this.source);

  final AppState app;
  final Backup backup;
  final FakeSource source;

  Future<void> receive(CapturedMessage message) async {
    source.add(message);
    await app.sync();
  }
}

void main() {
  sqfliteFfiInit();

  late Directory folder;
  late FakeServer server;
  final open = <Backup>[];
  var phones = 0;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('kashflow');
    server = FakeServer();
  });

  tearDown(() async {
    for (final backup in open) {
      await backup.run();
      backup.dispose();
    }
    open.clear();
  });

  SqfliteTxStore store(String name) => SqfliteTxStore(
    factory: databaseFactoryFfi,
    path: '${folder.path}/$name.db',
  );

  Future<_Phone> phone([String? name]) async {
    final source = FakeSource();
    final app = appWith(store(name ?? 'phone${phones++}'), source);
    await app.start();
    final backup = Backup(app: app, api: server);
    await backup.start();
    open.add(backup);
    return _Phone(app, backup, source);
  }

  test('a new phone gets every payment back', () async {
    final old = await phone();
    await old.receive(_sms(1));
    await old.app.update(
      old.app.all.single.confirmed(
        amountPaise: 24050,
        isDebit: true,
        payee: 'राम ₹ Kirana',
        category: 'Groceries',
        transfer: false,
      ),
    );
    await old.backup.signUp(_email, _password);
    await old.backup.run();
    expect(old.backup.problem, isNull);
    expect(old.backup.recoveryCode, isNotNull);

    final fresh = await phone();
    await fresh.backup.logIn(_email, _password);
    await fresh.backup.run();
    final tx = fresh.app.all.single;
    expect(tx.amountPaise, 24050);
    expect(tx.payee, 'राम ₹ Kirana');
    expect(tx.category, 'Groceries');
    expect(tx.at.millisecondsSinceEpoch, old.app.all.single.at.millisecondsSinceEpoch);
    expect(tx.raw, isNull, reason: 'the text of the SMS must stay behind');
  });

  test('reading the same SMS again keeps what the user changed', () async {
    final old = await phone();
    await old.backup.signUp(_email, _password);
    await old.receive(_sms(1));
    await old.receive(_sms(2, to: 'spam@ybl', rupees: 99));
    final food = old.app.all.last;
    await old.app.update(
      food.confirmed(
        amountPaise: food.amountPaise,
        isDebit: true,
        payee: food.payee,
        category: 'Rent',
        transfer: false,
      ),
    );
    await old.app.remove(old.app.all.first);
    await old.backup.run();

    // The new phone imports its SMS first and logs in later.
    final fresh = await phone();
    await fresh.receive(_sms(1));
    await fresh.receive(_sms(2, to: 'spam@ybl', rupees: 99));
    expect(fresh.app.all, hasLength(2));
    await fresh.backup.logIn(_email, _password);
    await fresh.backup.run();
    expect(fresh.app.all.single.category, 'Rent');

    await old.backup.run();
    expect(old.app.all.single.category, 'Rent');
  });

  test('a removed payment does not come back from an old SMS', () async {
    final one = await phone();
    await one.receive(_sms(1));
    await one.app.remove(one.app.all.single);
    await one.receive(_sms(1));
    expect(one.app.all, isEmpty);
  });

  test('two phones agree on the latest edit', () async {
    final a = await phone();
    await a.backup.signUp(_email, _password);
    await a.receive(_sms(1));
    await a.backup.run();
    final b = await phone();
    await b.backup.logIn(_email, _password);
    await b.backup.run();

    Future<void> edit(_Phone phone, String category) => phone.app.update(
      phone.app.all.single.confirmed(
        amountPaise: 24000,
        isDebit: true,
        payee: 'Swiggy',
        category: category,
        transfer: false,
      ),
    );
    await edit(a, 'Food');
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await edit(b, 'Travel');
    await b.backup.run();
    await a.backup.run();
    await b.backup.run();
    expect(a.app.all.single.category, 'Travel');
    expect(b.app.all.single.category, 'Travel');

    await a.app.remove(a.app.all.single);
    await a.backup.run();
    await b.backup.run();
    expect(b.app.all, isEmpty);
  });

  test('an edit made while a backup is on its way is not lost', () async {
    final a = await phone();
    await a.receive(_sms(1));
    await a.backup.signUp(_email, _password);
    await a.backup.run();
    Future<void> category(String name) => a.app.update(
      a.app.all.single.confirmed(
        amountPaise: 24000,
        isDebit: true,
        payee: null,
        category: name,
        transfer: false,
      ),
    );
    await category('Bills');
    server.meanwhile = () => category('Health');
    await a.backup.run();
    expect(a.app.all.single.category, 'Health');
    await a.backup.run();

    final b = await phone();
    await b.backup.logIn(_email, _password);
    await b.backup.run();
    expect(b.app.all.single.category, 'Health');
  });

  test('works offline and catches up later', () async {
    final a = await phone();
    await a.backup.signUp(_email, _password);
    await a.backup.run();
    server.offline = true;
    await a.receive(_sms(1));
    await a.backup.run();
    expect(a.backup.problem, contains('internet'));
    expect(a.backup.signedIn, isTrue);
    expect(a.app.all, hasLength(1));

    server.offline = false;
    await a.backup.run();
    expect(a.backup.problem, isNull);
    final b = await phone();
    await b.backup.logIn(_email, _password);
    await b.backup.run();
    expect(b.app.all, hasLength(1));
  });

  test('a long history arrives in several pages', () async {
    server.pageSize = 7;
    final a = await phone();
    for (var i = 1; i <= 30; i++) {
      await a.app.update(
        Tx(
          id: 'manual-$i',
          amountPaise: i * 100,
          isDebit: true,
          at: _paid.add(Duration(minutes: i)),
          source: 'manual',
          channel: 'cash',
        ),
      );
    }
    await a.backup.signUp(_email, _password);
    await a.backup.run();
    final b = await phone();
    await b.backup.logIn(_email, _password);
    await b.backup.run();
    expect(b.app.all, hasLength(30));
  });

  test('payments still to be checked stay on the phone', () async {
    final a = await phone();
    await a.app.update(
      Tx(
        id: 'unsure',
        amountPaise: 100,
        isDebit: true,
        at: _paid,
        source: 'sms',
        reviewReason: 'no_amount',
      ),
    );
    expect(await a.app.store.unsent(10), isEmpty);
  });

  test('delete all also empties the backup, and SMS can be read again', () async {
    final a = await phone();
    await a.backup.signUp(_email, _password);
    await a.receive(_sms(1));
    await a.backup.run();
    await a.app.deleteEverything(alsoFromBackup: true);
    await a.backup.run();
    final b = await phone();
    await b.backup.logIn(_email, _password);
    await b.backup.run();
    expect(b.app.all, isEmpty);

    await a.receive(_sms(1));
    await a.backup.run();
    await b.backup.run();
    expect(a.app.all, hasLength(1));
    expect(b.app.all, hasLength(1));
  });

  test('being logged out elsewhere keeps payments and asks again', () async {
    final a = await phone();
    await a.backup.signUp(_email, _password);
    await a.receive(_sms(1));
    await a.backup.run();
    server.logEveryoneOut();
    await a.backup.run();
    expect(a.backup.signedIn, isFalse);
    expect(a.backup.email, _email);
    expect(a.app.all, hasLength(1));
    await a.backup.logIn(_email, _password);
    await a.backup.run();
    expect(a.backup.problem, isNull);
  });

  test('log out and account deletion', () async {
    final a = await phone();
    await a.receive(_sms(1));
    await a.backup.signUp(_email, _password);
    await a.backup.run();
    await a.backup.logOut();
    final before = server.requests;
    await a.backup.run();
    expect(server.requests, before);
    expect(a.app.all, hasLength(1));

    await a.backup.logIn(_email, _password);
    await expectLater(
      a.backup.deleteAccount('wrong password'),
      throwsA(isA<ApiError>()),
    );
    expect(a.backup.signedIn, isTrue);
    await a.backup.deleteAccount(_password);
    expect(a.backup.signedIn, isFalse);
    expect(a.app.all, hasLength(1));
    await expectLater(
      a.backup.logIn(_email, _password),
      throwsA(isA<ApiError>()),
    );
  });

  test('login and settings are still there after a restart', () async {
    final a = await phone('same');
    await a.app.setBudget(2500000);
    await a.app.finishOnboarding();
    await a.backup.signUp(_email, _password);
    await a.backup.run();
    final again = await phone('same');
    expect(again.backup.signedIn, isTrue);
    expect(again.backup.email, _email);
    expect(again.backup.recoveryCode, isNotNull);
    expect(again.app.budgetPaise, 2500000);
    expect(again.app.showOnboarding, isFalse);
  });

  test('payments saved by the first version survive the update', () async {
    final path = '${folder.path}/old.db';
    final db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE tx (id TEXT PRIMARY KEY, amount_paise INTEGER NOT '
            'NULL, is_debit INTEGER NOT NULL, at INTEGER NOT NULL, source TEXT '
            'NOT NULL, payee TEXT, account TEXT, bank TEXT, ref TEXT, '
            'balance_paise INTEGER, channel TEXT NOT NULL, category TEXT NOT '
            'NULL, transfer INTEGER NOT NULL, review_reason TEXT, raw TEXT)',
          );
          await db.execute('CREATE TABLE flags (name TEXT PRIMARY KEY)');
        },
      ),
    );
    await db.insert('flags', {'name': 'onboarded'});
    await db.insert('tx', {
      'id': 'x',
      'amount_paise': 24000,
      'is_debit': 1,
      'at': _paid.millisecondsSinceEpoch,
      'source': 'sms',
      'channel': 'upi',
      'category': 'Food',
      'transfer': 0,
    });
    await db.close();

    final app = appWith(store('old'));
    await app.start();
    expect(app.all.single.amountPaise, 24000);
    expect(app.showOnboarding, isFalse);
    expect(await app.store.unsent(10), hasLength(1));
  });

  test('a shop only has to be sorted once', () async {
    final one = await phone();
    await one.receive(_sms(1, to: 'qwexports@ybl'));
    expect(one.app.all.single.category, 'Other');
    await one.app.sortByName({'Qwexports': 'Groceries'});
    await one.receive(_sms(2, to: 'qwexports@ybl', rupees: 75));
    expect(one.app.all, hasLength(2));
    expect(one.app.all.every((t) => t.category == 'Groceries'), isTrue);
  });

  test('the AI gets totals and shops, not messages, accounts or people', () async {
    final one = await phone();
    await one.receive(_sms(1));
    await one.receive(_sms(2, to: '9876543210@ybl', rupees: 60));
    await one.receive(_sms(3, to: 'rahulverma@okaxis', rupees: 40));
    await one.app.setBudget(3200000);
    final sent = jsonEncode(figures(one.app, DateTime.now()));
    expect(sent, contains('Swiggy'));
    expect(sent, contains('"monthly_budget":32000.0'));
    for (final secret in [
      '9876543210', '1001', 'hdfc', 'ref', '63451', 'rahul', //
    ]) {
      expect(sent.toLowerCase(), isNot(contains(secret)));
    }
    final month = (figures(one.app, _paid)['months']! as List).first as Map;
    expect(month['spent'], 340.0);
    expect(month['categories'], {'Food': 240.0, 'Other': 100.0});
  });
}
