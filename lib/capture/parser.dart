/// Turns bank SMS and payment notifications into transactions, on the phone.
///
/// Every pattern lives in assets/rules/rules.json, so a new bank format is a
/// data change. tools/check_rules.mjs mirrors these steps for a quick check
/// without Flutter; both run test/fixtures/messages.json.
library;

enum ParseStatus { parsed, review, ignored }

class ParseResult {
  const ParseResult({
    required this.status,
    this.reason,
    this.isDebit = true,
    this.amountPaise,
    this.payee,
    this.account,
    this.ref,
    this.balancePaise,
    this.channel = 'other',
    this.transfer = false,
    this.bank,
    this.category = 'Other',
  });

  const ParseResult.ignored(String why)
    : this(status: ParseStatus.ignored, reason: why);

  final ParseStatus status;
  final String? reason;
  final bool isDebit;

  /// Null only for a review item whose rupee amount is unknown.
  final int? amountPaise;
  final String? payee;
  final String? account;
  final String? ref;
  final int? balancePaise;
  final String channel;
  final bool transfer;
  final String? bank;
  final String category;
}

/// "1,234.5" to 123450. Uses text, not doubles, so no paise are lost.
int toPaise(String raw) {
  final parts = raw.replaceAll(',', '').split('.');
  final paise = parts.length > 1 ? parts[1] : '';
  return int.parse(parts[0]) * 100 +
      int.parse(paise.padRight(2, '0').substring(0, 2));
}

class _NotificationRules {
  _NotificationRules(Map<String, dynamic> json)
    : reject = _compile(json['reject']),
      transfer = _compile(json['transfer']),
      credit = _compile(json['credit']),
      debit = _compile(json['debit']),
      payeeDebit = _compile(json['payeeDebit']),
      payeeCredit = _compile(json['payeeCredit']);

  final List<RegExp> reject;
  final List<RegExp> transfer;
  final List<RegExp> credit;
  final List<RegExp> debit;
  final List<RegExp> payeeDebit;
  final List<RegExp> payeeCredit;
}

RegExp _regex(String source) => RegExp(source, caseSensitive: false);

/// Short words must stand alone, or "lic" would match "Delicious Foods".
RegExp _wordRegex(String word) {
  final escaped = RegExp.escape(word);
  return _regex(word.length <= 4 ? '\\b$escaped\\b' : escaped);
}

List<RegExp> _compile(Object? sources) => [
  for (final s in sources! as List<dynamic>) _regex(s as String),
];

class MessageParser {
  MessageParser(Map<String, dynamic> json)
    : _reviewAbovePaise = json['reviewAbovePaise'] as int,
      _bankSenders = (json['bankSenders'] as Map<String, dynamic>)
          .cast<String, String>(),
      _otp = _compile(json['otp']),
      _reject = _compile(json['reject']),
      _cardBill = _compile(json['cardBill']),
      _reversal = _compile(json['reversal']),
      _futureDebit = _compile(json['futureDebit']),
      _upcoming = _compile(json['upcoming']),
      _credit = _compile(json['credit']),
      _debit = _compile(json['debit']),
      _informational = _compile(json['informational']),
      _transfer = _compile(json['transfer']),
      _balanceClause = _compile(json['balanceClause']),
      _balance = _compile(json['balance']),
      _amount = _compile(json['amount']),
      _foreignAmount = _compile(json['foreignAmount']),
      _ref = _compile(json['ref']),
      _account = _compile(json['account']),
      _payeeDebit = _compile(json['payeeDebit']),
      _payeeCredit = _compile(json['payeeCredit']),
      _channels = (json['channels'] as Map<String, dynamic>).map(
        (k, v) => MapEntry(k, _regex(v as String)),
      ),
      _categories = (json['categories'] as Map<String, dynamic>).map(
        (k, v) => MapEntry(k, [
          for (final word in v as List<dynamic>) _wordRegex(word as String),
        ]),
      ),
      _notification = _NotificationRules(
        json['notification'] as Map<String, dynamic>,
      );

  final int _reviewAbovePaise;
  final Map<String, String> _bankSenders;
  final List<RegExp> _otp;
  final List<RegExp> _reject;
  final List<RegExp> _cardBill;
  final List<RegExp> _reversal;
  final List<RegExp> _futureDebit;
  final List<RegExp> _upcoming;
  final List<RegExp> _credit;
  final List<RegExp> _debit;
  final List<RegExp> _informational;
  final List<RegExp> _transfer;
  final List<RegExp> _balanceClause;
  final List<RegExp> _balance;
  final List<RegExp> _amount;
  final List<RegExp> _foreignAmount;
  final List<RegExp> _ref;
  final List<RegExp> _account;
  final List<RegExp> _payeeDebit;
  final List<RegExp> _payeeCredit;
  final Map<String, RegExp> _channels;
  final Map<String, List<RegExp>> _categories;
  final _NotificationRules _notification;

  static final _sender = RegExp(
    r'^(?:[A-Z0-9]{2}-)?([A-Z0-9]{3,9})(?:-([A-Z]))?$',
  );
  static final _letter = RegExp('[A-Z]');

  ParseResult parseSms(String sender, String body) {
    final text = body.trim();

    // Who sent it decides whether it may count: a phishing SMS can copy a
    // bank's words, but it comes from a phone number.
    final header = _sender.firstMatch(sender.trim().toUpperCase());
    if (header == null ||
        !_letter.hasMatch(header.group(1)!) ||
        header.group(2) == 'P') {
      return const ParseResult.ignored('sender');
    }
    String? bank;
    for (final entry in _bankSenders.entries) {
      if (header.group(1)!.contains(entry.key)) {
        bank = entry.value;
        break;
      }
    }

    // The order matters. An OTP quotes the amount of a payment that has not
    // happened yet, so it is checked first.
    if (_any(_otp, text)) return const ParseResult.ignored('otp');
    if (_any(_reject, text)) return const ParseResult.ignored('not_a_payment');
    if (_any(_cardBill, text)) return const ParseResult.ignored('bill');

    final reversal = _any(_reversal, text);
    // "Will be debited" is not a debit, so remove it before looking for one.
    var completed = text;
    for (final r in _futureDebit) {
      completed = completed.replaceAll(r, ' ');
    }
    final isDebit = !reversal && _any(_debit, completed);
    if (!isDebit && !reversal && _any(_upcoming, text)) {
      return const ParseResult.ignored('upcoming');
    }
    final isCredit = reversal || (!isDebit && _any(_credit, text));

    final amount = _amountIn(text);
    if (amount == null) {
      if (isDebit && _any(_foreignAmount, text)) {
        return ParseResult(
          status: ParseStatus.review,
          reason: 'foreign_currency',
          account: _lastFour(_first(_account, text)),
          bank: bank,
        );
      }
      return const ParseResult.ignored('no_amount');
    }
    if (!isDebit && !isCredit) {
      if (bank == null || _any(_informational, text)) {
        return const ParseResult.ignored('unclear');
      }
      return ParseResult(
        status: ParseStatus.review,
        reason: 'unclear',
        amountPaise: amount.paise,
        account: _lastFour(_first(_account, text)),
        bank: bank,
      );
    }

    // In a debit the payee follows the amount. Looking only there keeps names
    // out of the greeting text.
    final payee = _cleanPayee(
      isDebit
          ? _first(_payeeDebit, text.substring(amount.end))
          : _first(_payeeCredit, text),
    );
    final balance = _first(_balance, text);
    final String? reason = bank == null
        ? 'unknown_sender'
        : amount.paise > _reviewAbovePaise
        ? 'large_amount'
        : null;
    return ParseResult(
      status: reason == null ? ParseStatus.parsed : ParseStatus.review,
      reason: reason,
      isDebit: isDebit,
      amountPaise: amount.paise,
      payee: payee,
      account: _lastFour(_first(_account, text)),
      ref: _first(_ref, text),
      balancePaise: balance == null ? null : toPaise(balance),
      channel: _channelOf(text),
      transfer: _any(_transfer, text),
      bank: bank,
      category: categoryOf(payee),
    );
  }

  ParseResult parseNotification(String title, String body) {
    final t = title.trim();
    final b = body.trim();
    final String text;
    if (t.isEmpty || b.toLowerCase().contains(t.toLowerCase())) {
      text = b;
    } else if (b.isEmpty) {
      text = t;
    } else {
      text = '${t.replaceFirst(RegExp(r'[.!:]+$'), '')}. $b';
    }

    final rules = _notification;
    if (_any(rules.reject, text)) {
      return const ParseResult.ignored('not_a_payment');
    }
    final amount = _amountIn(text);
    if (amount == null) return const ParseResult.ignored('no_amount');
    final isCredit = _any(rules.credit, text);
    if (!isCredit && !_any(rules.debit, text)) {
      return const ParseResult.ignored('unclear');
    }
    final payee = _cleanPayee(
      _first(isCredit ? rules.payeeCredit : rules.payeeDebit, text),
    );
    return ParseResult(
      status: ParseStatus.parsed,
      isDebit: !isCredit,
      amountPaise: amount.paise,
      payee: payee,
      account: _lastFour(_first(_account, text)),
      ref: _first(_ref, text),
      channel: 'upi',
      transfer: _any(rules.transfer, text),
      category: categoryOf(payee),
    );
  }

  String categoryOf(String? payee) {
    if (payee == null) return 'Other';
    for (final entry in _categories.entries) {
      if (_any(entry.value, payee)) return entry.key;
    }
    return 'Other';
  }

  /// The earliest amount that is not a balance or a card limit.
  ({int paise, int end})? _amountIn(String text) {
    var masked = text;
    for (final r in _balanceClause) {
      masked = masked.replaceAllMapped(r, (m) => ' ' * m.group(0)!.length);
    }
    RegExpMatch? best;
    for (final r in _amount) {
      final m = r.firstMatch(masked);
      if (m != null && (best == null || m.start < best.start)) best = m;
    }
    if (best == null) return null;
    final paise = toPaise(best.group(1)!);
    return paise > 0 ? (paise: paise, end: best.end) : null;
  }

  String _channelOf(String text) {
    for (final entry in _channels.entries) {
      if (entry.value.hasMatch(text)) return entry.key;
    }
    return 'other';
  }

  static bool _any(List<RegExp> patterns, String text) =>
      patterns.any((r) => r.hasMatch(text));

  static String? _first(List<RegExp> patterns, String text) {
    for (final r in patterns) {
      final found = r.firstMatch(text)?.group(1);
      if (found != null && found.isNotEmpty) return found;
    }
    return null;
  }

  static String? _lastFour(String? digits) => digits == null
      ? null
      : digits.substring(digits.length > 4 ? digits.length - 4 : 0);

  static String? _cleanPayee(String? raw) {
    if (raw == null) return null;
    final name = raw
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .replaceFirst(RegExp(r'[\s.,:;-]+$'), '');
    return name.length >= 2 ? name : null;
  }
}
