import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kashflow/app_state.dart';
import 'package:kashflow/capture/capture_source.dart';
import 'package:kashflow/capture/parser.dart';
import 'package:kashflow/data/tx_store.dart';
import 'package:kashflow/main.dart';

class _FakeSource implements CaptureSource {
  _FakeSource([List<CapturedMessage> waiting = const []])
    : _waiting = [...waiting];

  final List<CapturedMessage> _waiting;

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

AppState _state(TxStore store, CaptureSource source) => AppState(
  store: store,
  source: source,
  loadParser: () async => MessageParser(
    jsonDecode(File('assets/rules/rules.json').readAsStringSync())
        as Map<String, dynamic>,
  ),
);

void main() {
  testWidgets('first run explains itself and can be skipped', (tester) async {
    await tester.pumpWidget(
      KashFlowApp(state: _state(MemoryTxStore(), _FakeSource())),
    );
    expect(find.text('KashFlow'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Stop typing your expenses'), findsOneWidget);

    await tester.ensureVisible(find.text('Not now'));
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('No payments yet'), findsOneWidget);
  });

  testWidgets('one payment seen twice is counted once', (tester) async {
    final now = DateTime.now();
    final store = MemoryTxStore();
    await store.setFlag('onboarded');
    final source = _FakeSource([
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
    ]);

    await tester.pumpWidget(KashFlowApp(state: _state(store, source)));
    await tester.pumpAndSettle();

    expect(find.text('Swiggy'), findsOneWidget);
    expect(find.text('₹240'), findsOneWidget);
    expect(await store.load(), hasLength(1));
    expect(await source.pending(), isEmpty);
  });
}
