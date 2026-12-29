// Draws every screen with made-up payments. See .github/workflows/screens.yml.
//   flutter test --update-goldens screens
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kashflow/cloud/backup.dart';
import 'package:kashflow/data/tx.dart';
import 'package:kashflow/main.dart';
import 'package:material_ui/material_ui.dart';

import '../test/fakes.dart';

final _now = DateTime.now();

List<Tx> _payments() {
  var id = 0;
  Tx tx(
    int daysAgo,
    int hour,
    String payee,
    num rupees,
    String category, {
    bool paid = true,
    bool transfer = false,
    String bank = 'Kotak',
    String account = '1234',
    String? review,
  }) => Tx(
    id: '${id++}',
    amountPaise: (rupees * 100).round(),
    isDebit: paid,
    at: DateTime(_now.year, _now.month, _now.day - daysAgo, hour, 42),
    source: 'sms',
    payee: payee,
    category: category,
    bank: bank,
    account: account,
    channel: 'upi',
    transfer: transfer,
    reviewReason: review,
    raw: 'Sent Rs.$rupees from Kotak Bank AC X1234 to $payee.',
  );
  return [
    tx(0, 9, 'Swiggy', 240, 'Food'),
    tx(0, 8, 'Namma Metro', 45, 'Travel'),
    tx(1, 20, 'BigBasket', 1284.5, 'Groceries', bank: 'HDFC', account: '1001'),
    tx(1, 13, 'Third Wave Coffee', 320, 'Food'),
    tx(1, 10, 'Own savings', 5000, 'Other', transfer: true),
    tx(3, 19, 'Amazon', 2199, 'Shopping', bank: 'HDFC', account: '1001'),
    tx(4, 11, 'Airtel', 799, 'Bills'),
    tx(6, 18, 'PVR INOX', 940, 'Entertainment'),
    tx(8, 9, 'Apollo Pharmacy', 465, 'Health'),
    tx(11, 21, 'Zomato', 612, 'Food'),
    tx(14, 8, 'IRCTC', 1845, 'Travel'),
    tx(18, 17, 'DMart', 3120, 'Groceries', bank: 'HDFC', account: '1001'),
    tx(22, 12, 'BESCOM', 1460, 'Bills'),
    tx(25, 10, 'Landlord', 14000, 'Rent'),
    tx(26, 10, 'Acme Payroll', 62000, 'Other', paid: false),
    tx(35, 10, 'Landlord', 14000, 'Rent'),
    tx(40, 10, 'Croma', 18990, 'Shopping'),
    tx(2, 15, 'Unknown', 150, 'Other', review: 'unsure'),
    tx(5, 16, 'Ramesh Stores', 380, 'Other'),
    tx(9, 16, 'Sri Krishna Bhavan', 210, 'Other'),
  ];
}

Future<void> _font(String family, String file) =>
    (FontLoader(family)..addFont(
          Future.value(
            ByteData.sublistView(File('assets/fonts/$file').readAsBytesSync()),
          ),
        ))
        .load();

void main() {
  late Backup backup;
  late FakeServer server;

  setUpAll(() async {
    await _font('Anek Latin', 'AnekLatin.ttf');
    await _font('Phosphor', 'Phosphor.ttf');
  });

  Future<void> open(
    WidgetTester tester, {
    bool firstRun = false,
    bool empty = false,
  }) async {
    tester.view
      ..physicalSize = const Size(824, 1830)
      ..devicePixelRatio = 2
      ..padding = const FakeViewPadding(top: 76, bottom: 40)
      ..viewPadding = const FakeViewPadding(top: 76, bottom: 40);
    addTearDown(tester.view.reset);
    final store = MemoryTxStore(empty ? const [] : _payments());
    if (!firstRun) {
      await store.saveSetting('onboarded', 'yes');
      await store.saveSetting('budget', '3200000');
    }
    final app = appWith(store);
    backup = Backup(app: app, api: server = FakeServer());
    addTearDown(backup.dispose);
    await tester.pumpWidget(KashFlowApp(state: app, backup: backup));
  }

  Future<void> shot(WidgetTester tester, String name) => expectLater(
    find.byType(KashFlowApp),
    matchesGoldenFile('out/$name.png'),
  );

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  void screen(String name, Future<void> Function(WidgetTester) body) =>
      testWidgets(name, (tester) async {
        debugDisableShadows = false;
        try {
          await body(tester);
        } finally {
          debugDisableShadows = true;
        }
      });

  screen('splash', (tester) async {
    await open(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    await shot(tester, '01-splash-a');
    await tester.pump(const Duration(milliseconds: 750));
    await shot(tester, '02-splash-b');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, '03-splash-to-home');
    await tester.pumpAndSettle();
  });

  screen('onboarding', (tester) async {
    await open(tester, firstRun: true);
    await tester.pumpAndSettle();
    await shot(tester, '04-welcome');
    await tap(tester, find.text('Set up tracking'));
    await shot(tester, '05-sms');
    await tap(tester, find.text('Skip SMS'));
    await tap(tester, find.text('Continue'));
    await tap(tester, find.text('Create account'));
    await shot(tester, '06-sign-up');
    await tester.enterText(find.byType(TextField).first, 'asha@example.com');
    await tester.enterText(find.byType(TextField).last, 'correct horse');
    await tap(tester, find.widgetWithText(FilledButton, 'Create account'));
    await shot(tester, '07-recovery-code');
  });

  screen('main', (tester) async {
    await open(tester);
    await tester.pumpAndSettle();
    await shot(tester, '08-home');
    await tester.drag(find.byType(ListView).first, const Offset(0, -420));
    await tester.pumpAndSettle();
    await shot(tester, '09-home-scrolled');
    await tap(tester, find.text('Payments'));
    await shot(tester, '10-payments');
    await tap(tester, find.text('Swiggy'));
    await shot(tester, '11-edit');
    await tap(tester, find.text('Save'));
    await tap(tester, find.text('Insights'));
    await shot(tester, '12-insights');
    await tap(tester, find.text('Home'));
    await tester.drag(find.byType(ListView).first, const Offset(0, 900));
    await tester.pumpAndSettle();
    await tap(tester, find.bySemanticsLabel('Settings'));
    await shot(tester, '13-settings');
    await tap(tester, find.text('Delete all payments'));
    await shot(tester, '14-confirm');
  });

  screen('ask', (tester) async {
    await open(tester);
    await tester.pumpAndSettle();
    await tap(tester, find.text('Insights'));
    await tap(tester, find.text('Ask about your spending'));
    await shot(tester, '16-ask-agree');
    await tap(tester, find.text('Create account and turn on'));
    await tester.enterText(find.byType(TextField).first, 'asha@example.com');
    await tester.enterText(find.byType(TextField).last, 'correct horse');
    await tap(tester, find.widgetWithText(FilledButton, 'Create account'));
    await tap(tester, find.text('I saved it'));
    await shot(tester, '17-ask');
    await tap(tester, find.text('Suggest categories'));
    await shot(tester, '18-sort-names');
    await tap(tester, find.text('Send and get suggestions'));
    await shot(tester, '18-sort-result');
    await tap(tester, find.text('Cancel'));
    server
      ..aiAnswer =
          'Rent took the most, ₹14,000 of the ₹27,919.50 you spent. '
          'Groceries came next with ₹4,404.50, mostly one ₹3,120 visit to '
          'DMart.'
      ..meanwhile = () => Future.delayed(const Duration(seconds: 1));
    await tester.tap(find.textContaining('Where did most'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await shot(tester, '19-thinking');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await shot(tester, '20-answer');
  });

  screen('empty', (tester) async {
    await open(tester, empty: true);
    await tester.pumpAndSettle();
    await shot(tester, '15-empty');
  });
}
