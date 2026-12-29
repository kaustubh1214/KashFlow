const categories = [
  'Food',
  'Groceries',
  'Travel',
  'Shopping',
  'Bills',
  'Rent',
  'Health',
  'Entertainment',
  'Education',
  'Other',
];

/// One payment. Amounts are whole paise, never doubles.
class Tx {
  const Tx({
    required this.id,
    required this.amountPaise,
    required this.isDebit,
    required this.at,
    required this.source,
    this.payee,
    this.account,
    this.bank,
    this.ref,
    this.balancePaise,
    this.channel = 'other',
    this.category = 'Other',
    this.transfer = false,
    this.reviewReason,
    this.raw,
  });

  factory Tx.fromRow(Map<String, Object?> row) => Tx(
    id: row['id']! as String,
    amountPaise: row['amount_paise']! as int,
    isDebit: row['is_debit'] == 1,
    at: DateTime.fromMillisecondsSinceEpoch(row['at']! as int),
    source: row['source']! as String,
    payee: row['payee'] as String?,
    account: row['account'] as String?,
    bank: row['bank'] as String?,
    ref: row['ref'] as String?,
    balancePaise: row['balance_paise'] as int?,
    channel: row['channel']! as String,
    category: row['category']! as String,
    transfer: row['transfer'] == 1,
    reviewReason: row['review_reason'] as String?,
    raw: row['raw'] as String?,
  );

  final String id;
  final int amountPaise;
  final bool isDebit;
  final DateTime at;

  /// 'sms', 'notification', 'both' once those two have been joined, 'manual',
  /// or 'backup' when it was restored.
  final String source;
  final String? payee;
  final String? account;
  final String? bank;
  final String? ref;
  final int? balancePaise;
  final String channel;
  final String category;

  /// Money moved between your own accounts. It is not spending or income.
  final bool transfer;

  /// Why the user should check this one, or null when it is fine.
  final String? reviewReason;

  /// The message it came from. Stays on the phone, erased after 30 days.
  final String? raw;

  bool get needsReview => reviewReason != null;
  bool get counts => !needsReview && !transfer;

  /// "swiggy@ybl" reads better as "Swiggy".
  String get title {
    final name = payee;
    if (name != null) {
      final id = name.indexOf('@');
      return id < 1 ? name : name[0].toUpperCase() + name.substring(1, id);
    }
    if (channel == 'atm') return 'Cash withdrawal';
    if (channel == 'cash') return isDebit ? 'Cash payment' : 'Cash received';
    return isDebit ? 'Payment' : 'Money received';
  }

  Map<String, Object?> toRow() => {
    'id': id,
    'amount_paise': amountPaise,
    'is_debit': isDebit ? 1 : 0,
    'at': at.millisecondsSinceEpoch,
    'source': source,
    'payee': payee,
    'account': account,
    'bank': bank,
    'ref': ref,
    'balance_paise': balancePaise,
    'channel': channel,
    'category': category,
    'transfer': transfer ? 1 : 0,
    'review_reason': reviewReason,
    'raw': raw,
  };

  /// The same payment, marked as moved between the user's own accounts.
  Tx asTransfer() => Tx(
    id: id,
    amountPaise: amountPaise,
    isDebit: isDebit,
    at: at,
    source: source,
    payee: payee,
    account: account,
    bank: bank,
    ref: ref,
    balancePaise: balancePaise,
    channel: channel,
    category: category,
    transfer: true,
    reviewReason: reviewReason,
    raw: raw,
  );

  /// The same payment after the user checked it.
  Tx confirmed({
    required int amountPaise,
    required bool isDebit,
    required String? payee,
    required String category,
    required bool transfer,
  }) => Tx(
    id: id,
    amountPaise: amountPaise,
    isDebit: isDebit,
    at: at,
    source: source,
    payee: payee,
    account: account,
    bank: bank,
    ref: ref,
    balancePaise: balancePaise,
    channel: channel,
    category: category,
    transfer: transfer,
    raw: raw,
  );
}
