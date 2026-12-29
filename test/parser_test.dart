import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kashflow/capture/parser.dart';

void main() {
  final parser = MessageParser(
    jsonDecode(File('assets/rules/rules.json').readAsStringSync())
        as Map<String, dynamic>,
  );
  final messages =
      jsonDecode(File('test/fixtures/messages.json').readAsStringSync())
          as List<dynamic>;

  for (final m in messages.cast<Map<String, dynamic>>()) {
    test(m['name'] as String, () {
      final body = m['body'] as String;
      final r = m['source'] == 'notification'
          ? parser.parseNotification(m['title'] as String? ?? '', body)
          : parser.parseSms(m['sender'] as String, body);
      final got = <String, Object?>{
        'status': r.status.name,
        'reason': r.reason,
        'direction': r.isDebit ? 'debit' : 'credit',
        'amountPaise': r.amountPaise,
        'payee': r.payee,
        'account': r.account,
        'ref': r.ref,
        'balancePaise': r.balancePaise,
        'channel': r.channel,
        'transfer': r.transfer,
        'bank': r.bank,
        'category': r.category,
      };
      for (final e in (m['expect'] as Map<String, dynamic>).entries) {
        expect(got.containsKey(e.key), isTrue, reason: 'unknown key ${e.key}');
        expect(got[e.key], e.value, reason: e.key);
      }
    });
  }

  test('amounts keep every paisa', () {
    expect(toPaise('1,234.50'), 123450);
    expect(toPaise('180'), 18000);
    expect(toPaise('180.5'), 18050);
    expect(toPaise('0.07'), 7);
  });
}
