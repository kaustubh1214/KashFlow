import 'package:flutter_test/flutter_test.dart';
import 'package:kashflow/capture/capture_source.dart';
import 'package:kashflow/cloud/backup.dart';
import 'package:kashflow/data/tx.dart';
import 'package:kashflow/main.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

Future<(MemoryTxStore, FakeSource)> _open(
  WidgetTester tester, {
  bool firstRun = false,
  List<Tx> payments = const [],
  List<CapturedMessage> waiting = const [],
  FakeServer? server,
}) async {
  // A phone, not the wide window tests use by default.
  tester.view
    ..physicalSize = const Size(1080, 2400)
    ..devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  final store = MemoryTxStore(payments);
  if (!firstRun) await store.saveSetting('onboarded', 'yes');
  final source = FakeSource(waiting);
  final app = appWith(store, source);
  final backup = Backup(app: app, api: server ?? FakeServer());
  addTearDown(backup.dispose);
  await tester.pumpWidget(KashFlowApp(state: app, backup: backup));
  await tester.pumpAndSettle();
  return (store, source);
}

Future<void> _signUp(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField).first, 'me@example.com');
  await tester.enterText(find.byType(TextField).last, 'correct horse');
  await _tap(tester, find.widgetWithText(FilledButton, 'Create account'));
  expect(find.text('Save your recovery code'), findsOneWidget);
  await _tap(tester, find.text('I saved it'));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Tx _tx(String id, String payee, int rupees, String category, {int days = 0}) {
  final now = DateTime.now();
  return Tx(
    id: id,
    amountPaise: rupees * 100,
    isDebit: true,
    at: DateTime(now.year, now.month, now.day - days, 0, 1),
    source: 'sms',
    payee: payee,
    category: category,
  );
}

void main() {
  testWidgets('first run explains itself and can be skipped', (tester) async {
    await _open(tester, firstRun: true);
    expect(find.text('Stop typing your expenses'), findsOneWidget);
    await _tap(tester, find.text('Not now'));
    expect(find.text('No payments yet'), findsOneWidget);
  });

  testWidgets('set-up ends with an account and a recovery code', (
    tester,
  ) async {
    final (store, _) = await _open(tester, firstRun: true);
    await _tap(tester, find.text('Set up tracking'));
    await _tap(tester, find.text('Allow bank SMS'));
    expect(find.text('UPI apps are connected'), findsOneWidget);
    await _tap(tester, find.text('Continue'));
    await _tap(tester, find.text('Create account'));

    await _tap(tester, find.widgetWithText(FilledButton, 'Create account'));
    expect(find.textContaining('Enter your email'), findsOneWidget);

    await _signUp(tester);
    expect(find.text('No payments yet'), findsOneWidget);
    expect(await store.setting('recovery_code'), isNull);
    expect(await store.setting('token'), isNotNull);

    await _tap(tester, find.bySemanticsLabel('Settings'));
    expect(find.text('me@example.com'), findsOneWidget);
  });

  testWidgets('one payment seen twice is counted once', (tester) async {
    final now = DateTime.now();
    final (store, source) = await _open(
      tester,
      waiting: [
        CapturedMessage(
          id: 1,
          uid: 'sms',
          isSms: true,
          sender: 'VM-HDFCBK-S',
          title: '',
          body:
              'Sent Rs.240.00\nFrom HDFC Bank A/C *1001\nTo swiggy@ybl\n'
              'On 12/12/26\nRef 634512345678',
          at: now,
        ),
        CapturedMessage(
          id: 2,
          uid: 'app',
          isSms: false,
          sender: 'com.google.android.apps.nbu.paisa.user',
          title: 'Google Pay',
          body: 'You paid ₹240.00 to Swiggy',
          at: now,
        ),
        CapturedMessage(
          id: 3,
          uid: 'otp',
          isSms: true,
          sender: 'VM-HDFCBK-S',
          title: '',
          body: '482913 is SECRET OTP for txn of INR 5,000.00 at AMAZON.',
          at: now,
        ),
      ],
    );
    expect(find.text('Swiggy'), findsOneWidget);
    expect(find.text('₹240'), findsNWidgets(2), reason: 'total and row');
    expect(await store.load(), hasLength(1));
    expect(await source.pending(), isEmpty);
  });

  testWidgets('a cash payment can be added, edited and removed', (
    tester,
  ) async {
    final (store, _) = await _open(tester);
    await _tap(tester, find.bySemanticsLabel('Add a cash payment'));
    await _tap(tester, find.text('Add payment'));
    expect(find.textContaining('Enter an amount'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '1,250.50');
    await tester.enterText(find.byType(TextField).last, 'Vegetable market');
    await _tap(tester, find.text('Groceries'));
    await _tap(tester, find.text('Add payment'));
    expect(find.text('Vegetable market'), findsOneWidget);
    final saved = (await store.load()).single;
    expect(saved.amountPaise, 125050);
    expect(saved.category, 'Groceries');

    await _tap(tester, find.text('Vegetable market'));
    await _tap(tester, find.text('Remove payment'));
    expect(find.text('No payments yet'), findsOneWidget);
  });

  testWidgets('insights lead to the payments behind them', (tester) async {
    await _open(
      tester,
      payments: [
        _tx('a', 'Swiggy', 300, 'Food'),
        _tx('b', 'IRCTC', 900, 'Travel'),
      ],
    );
    await _tap(tester, find.text('Insights'));
    expect(find.text('75%'), findsOneWidget);
    await _tap(tester, find.text('Travel'));
    expect(find.text('IRCTC'), findsOneWidget);
    expect(find.text('Swiggy'), findsNothing);

    await _tap(tester, find.textContaining('Travel in'));
    await tester.enterText(find.byType(TextField), 'swig');
    await tester.pumpAndSettle();
    expect(find.text('IRCTC'), findsNothing);
    expect(find.text('Swiggy'), findsOneWidget);
  });

  testWidgets('AI is asked only after a clear yes', (tester) async {
    final server = FakeServer();
    final (store, _) = await _open(
      tester,
      server: server,
      payments: [
        _tx('a', 'Swiggy', 300, 'Food'),
        _tx('b', 'IRCTC', 900, 'Travel'),
      ],
    );
    await _tap(tester, find.text('Insights'));
    await _tap(tester, find.text('Ask about your spending'));
    expect(find.textContaining('Never sent'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(server.requests, 0);

    await _tap(tester, find.text('Create account and turn on'));
    await _signUp(tester);
    expect(await store.setting('ai'), isNotNull);
    await _tap(tester, find.textContaining('Where did most'));
    expect(find.text('Travel took the most, ₹900.'), findsOneWidget);

    // Busy models: the question stays and can be asked again.
    server.aiAnswer = null;
    await tester.enterText(find.byType(TextField), 'And food?');
    await _tap(tester, find.bySemanticsLabel('Ask').last);
    expect(find.textContaining('busy'), findsOneWidget);
    server.aiAnswer = 'Food took ₹300.';
    await _tap(tester, find.text('Ask again'));
    expect(find.text('Food took ₹300.'), findsOneWidget);
    expect(find.text('And food?'), findsOneWidget);
    expect(server.lastQuestion['earlier'], hasLength(1));
  });

  testWidgets('AI suggestions change nothing until they are saved', (
    tester,
  ) async {
    final server = FakeServer();
    final (store, _) = await _open(
      tester,
      server: server,
      payments: [
        _tx('a', 'Ramesh Stores', 300, 'Other'),
        _tx('b', 'Ramesh Stores', 200, 'Other', days: 1),
        _tx('c', 'Asha', 100, 'Other', days: 2),
        _tx('e', 'Sri Bhavan', 100, 'Other', days: 2),
        // Somebody's phone number is not sent.
        _tx('d', '9876543210@ybl', 50, 'Other', days: 3),
      ],
    );
    await _tap(tester, find.text('Insights'));
    await _tap(tester, find.text('Ask about your spending'));
    await _tap(tester, find.text('Create account and turn on'));
    await _signUp(tester);
    expect(find.textContaining('3 names'), findsOneWidget);
    await _tap(tester, find.text('Suggest categories'));
    await _tap(tester, find.text('Asha'));
    await _tap(tester, find.text('Send and get suggestions'));
    expect(server.lastQuestion['names'], ['Ramesh Stores', 'Sri Bhavan']);
    expect(find.text('Groceries'), findsNWidgets(2));
    expect((await store.load()).every((t) => t.category == 'Other'), isTrue);

    await _tap(tester, find.text('Groceries').last);
    await _tap(tester, find.text('Save one category'));
    final saved = {for (final t in await store.load()) t.id: t.category};
    expect(saved, {
      'a': 'Groceries',
      'b': 'Groceries',
      'c': 'Other',
      'd': 'Other',
      'e': 'Other',
    });
    // Lets the note at the bottom and the next backup finish.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('a budget shows what is left', (tester) async {
    await _open(tester, payments: [_tx('a', 'Swiggy', 300, 'Food')]);
    await _tap(tester, find.text('Set one'));
    await tester.enterText(find.byType(TextField), '1000');
    await _tap(tester, find.text('Save budget'));
    expect(find.text('₹700'), findsOneWidget);
    expect(find.text('₹300 of ₹1,000'), findsOneWidget);
  });

  testWidgets('very large text still fits', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, payments: [_tx('a', 'Swiggy', 123456, 'Food')]);
    await _tap(tester, find.text('Payments'));
    await _tap(tester, find.text('Insights'));
    await _tap(tester, find.bySemanticsLabel('Add a cash payment'));
  });
}
