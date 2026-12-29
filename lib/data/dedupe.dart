import 'tx.dart';

/// How far apart a bank SMS and an app notification for one payment may be.
const _nearby = Duration(minutes: 5);
const _sameRefWithin = Duration(days: 3);

Duration _gap(Tx a, Tx b) => a.at.difference(b.at).abs();

bool _accountsClash(Tx a, Tx b) {
  final x = a.account;
  final y = b.account;
  // Banks show 3 to 6 digits, so compare the ending only.
  return x != null && y != null && !x.endsWith(y) && !y.endsWith(x);
}

/// The saved payment that [next] is a second message about, or null.
Tx? findDuplicate(Iterable<Tx> saved, Tx next) {
  Tx? best;
  for (final t in saved) {
    // Cash the user typed in has no message, so it can't be a second copy.
    if (t.source == 'manual') continue;
    if (t.amountPaise != next.amountPaise || t.isDebit != next.isDebit) {
      continue;
    }
    final bool same;
    if (t.ref != null && next.ref != null) {
      same = t.ref == next.ref && _gap(t, next) <= _sameRefWithin;
    } else if (_gap(t, next) > _nearby || _accountsClash(t, next)) {
      same = false;
    } else if (t.source == next.source) {
      // Two equal payments in a row are real. The same text twice is not.
      same = t.raw != null && t.raw == next.raw;
    } else {
      // One SMS and one notification. 'both' already has its pair.
      same = t.source != 'both';
    }
    if (same && (best == null || _gap(t, next) < _gap(best, next))) best = t;
  }
  return best;
}

/// Joins two messages about one payment and keeps the best of each.
Tx combine(Tx saved, Tx next) {
  final sms = saved.source == 'notification' ? next : saved;
  final other = identical(sms, saved) ? next : saved;

  // Apps give a readable name where the bank often gives a UPI ID or nothing.
  final smsName = sms.payee;
  final useOtherName =
      other.payee != null && (smsName == null || smsName.contains('@'));

  return Tx(
    id: saved.id,
    amountPaise: saved.amountPaise,
    isDebit: saved.isDebit,
    at: saved.at,
    source: saved.source == next.source ? saved.source : 'both',
    payee: useOtherName ? other.payee : smsName,
    account: sms.account ?? other.account,
    bank: sms.bank ?? other.bank,
    ref: sms.ref ?? other.ref,
    balancePaise: sms.balancePaise ?? other.balancePaise,
    channel: sms.channel == 'other' ? other.channel : sms.channel,
    // The saved category may be one the user picked, so it wins.
    category: saved.category != 'Other' ? saved.category : next.category,
    transfer: saved.transfer || next.transfer,
    // Two sources that agree need no check.
    reviewReason: saved.reviewReason == null || next.reviewReason == null
        ? null
        : saved.reviewReason,
    raw: sms.raw ?? other.raw,
  );
}

/// The other half when money moved between two of the user's own accounts:
/// one bank reports it leaving, another reports it arriving, same reference.
Tx? findOwnTransfer(Iterable<Tx> saved, Tx next) {
  if (next.ref == null) return null;
  for (final t in saved) {
    if (t.ref == next.ref &&
        t.isDebit != next.isDebit &&
        t.amountPaise == next.amountPaise &&
        _gap(t, next) <= _sameRefWithin) {
      return t;
    }
  }
  return null;
}
