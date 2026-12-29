import 'package:flutter_test/flutter_test.dart';
import 'package:kashflow/data/dedupe.dart';
import 'package:kashflow/data/tx.dart';
import 'package:kashflow/ui/format.dart';

final _noon = DateTime(2026, 12, 12, 12);

Tx _tx(
  String id, {
  int amount = 24000,
  bool debit = true,
  int minute = 0,
  String source = 'sms',
  String? payee,
  String? account,
  String? ref,
  String? raw,
}) => Tx(
  id: id,
  amountPaise: amount,
  isDebit: debit,
  at: _noon.add(Duration(minutes: minute)),
  source: source,
  payee: payee,
  account: account,
  ref: ref,
  raw: raw ?? id,
);

void main() {
  test('an SMS and a notification for one payment become one entry', () {
    final sms = _tx('a', payee: 'swiggy@ybl', account: '1001', ref: '1');
    final app = _tx('b', source: 'notification', payee: 'Swiggy', minute: 1);
    expect(findDuplicate([sms], app), same(sms));

    final joined = combine(sms, app);
    expect(joined.id, 'a');
    expect(joined.source, 'both');
    expect(joined.payee, 'Swiggy');
    expect(joined.account, '1001');
    expect(joined.ref, '1');
  });

  test('the notification may arrive first', () {
    final app = _tx('b', source: 'notification', payee: 'Swiggy');
    final sms = _tx('a', payee: 'swiggy@ybl', account: '1001', minute: 2);
    expect(findDuplicate([app], sms), same(app));
    expect(combine(app, sms).payee, 'Swiggy');
    expect(combine(app, sms).account, '1001');
  });

  test('a UPI ID is shown as a name', () {
    expect(_tx('a', payee: 'swiggy@ybl').title, 'Swiggy');
    expect(_tx('a', payee: '9876543210@ybl').title, '9876543210');
    expect(_tx('a', payee: 'IRCTC').title, 'IRCTC');
    expect(_tx('a', payee: '@').title, '@');
  });

  test('two equal payments stay two', () {
    expect(findDuplicate([_tx('a')], _tx('b', minute: 1)), isNull);
    expect(
      findDuplicate([_tx('a', ref: '1')], _tx('b', ref: '2', minute: 1)),
      isNull,
    );
  });

  test('a joined payment does not swallow the next one', () {
    final joined = combine(_tx('a'), _tx('b', source: 'notification'));
    expect(
      findDuplicate([joined], _tx('c', source: 'notification', minute: 2)),
      isNull,
    );
  });

  test('different accounts or far apart times are different payments', () {
    final saved = _tx('a', account: '1001');
    expect(
      findDuplicate([
        saved,
      ], _tx('b', source: 'notification', account: '2002')),
      isNull,
    );
    expect(
      findDuplicate([saved], _tx('b', source: 'notification', minute: 30)),
      isNull,
    );
  });

  test('money between own accounts is recognised', () {
    final out = _tx('a', ref: '77', account: '1001');
    final into = _tx('b', ref: '77', account: '2002', debit: false);
    expect(findDuplicate([out], into), isNull);
    expect(findOwnTransfer([out], into), same(out));
    expect(out.asTransfer().counts, isFalse);
  });

  test('a payment survives being saved and loaded', () {
    final tx = _tx('a', payee: 'Swiggy', account: '1001', ref: '1');
    expect(Tx.fromRow(tx.toRow()).toRow(), tx.toRow());
  });

  test('rupees use Indian grouping', () {
    expect(formatRupees(12345650), '₹1,23,456.50');
    expect(formatRupees(100000), '₹1,000');
    expect(formatRupees(1234567800), '₹1,23,45,678');
    expect(formatRupees(7), '₹0.07');
  });
}
