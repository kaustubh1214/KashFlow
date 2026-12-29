// Checks assets/rules/rules.json against test/fixtures/messages.json.
// Needs only Node, no packages:  node tools/check_rules.mjs
//
// The parse steps here mirror lib/capture/parser.dart. The Dart tests run the
// same fixtures, so a difference between the two shows up there.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const root = new URL('../', import.meta.url);
const read = (p) => readFileSync(fileURLToPath(new URL(p, root)), 'utf8');
const rules = JSON.parse(read('assets/rules/rules.json'));
const fixtures = JSON.parse(read('test/fixtures/messages.json'));

const rx = (s, g = '') => new RegExp(s, 'i' + g);
const any = (list, t) => list.some((s) => rx(s).test(t));
const first = (list, t) => {
  for (const s of list) {
    const m = rx(s).exec(t);
    if (m && m[1]) return m[1];
  }
  return null;
};

export function toPaise(raw) {
  const [r, p = ''] = raw.replace(/,/g, '').split('.');
  return parseInt(r, 10) * 100 + parseInt(p.padEnd(2, '0').slice(0, 2), 10);
}

export function senderBank(sender) {
  const s = sender.trim().toUpperCase();
  const m = /^(?:[A-Z0-9]{2}-)?([A-Z0-9]{3,9})(?:-([A-Z]))?$/.exec(s);
  if (!m || !/[A-Z]/.test(m[1]) || m[2] === 'P') return { trusted: false, bank: null };
  for (const [k, v] of Object.entries(rules.bankSenders)) {
    if (m[1].includes(k)) return { trusted: true, bank: v };
  }
  return { trusted: true, bank: null };
}

function amountIn(text) {
  let masked = text;
  for (const s of rules.balanceClause) masked = masked.replace(rx(s, 'g'), (m) => ' '.repeat(m.length));
  let best = null;
  for (const s of rules.amount) {
    const m = rx(s).exec(masked);
    if (m && (best === null || m.index < best.index)) best = { index: m.index, end: m.index + m[0].length, raw: m[1] };
  }
  if (!best) return null;
  const paise = toPaise(best.raw);
  return paise > 0 ? { paise, end: best.end } : null;
}

function cleanPayee(raw) {
  if (!raw) return null;
  const s = raw.replace(/\s+/g, ' ').trim().replace(/[\s.,:;-]+$/, '');
  return s.length >= 2 ? s : null;
}

function channelOf(text) {
  for (const [k, s] of Object.entries(rules.channels)) if (rx(s).test(text)) return k;
  return 'other';
}

export function categoryOf(payee) {
  const p = payee ?? '';
  // Short words must stand alone, or "lic" would match "Delicious Foods".
  const hit = (w) => {
    const escaped = w.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    return rx(w.length <= 4 ? `\\b${escaped}\\b` : escaped).test(p);
  };
  for (const [c, words] of Object.entries(rules.categories)) if (words.some(hit)) return c;
  return 'Other';
}

const ignored = (reason) => ({ status: 'ignored', reason });

export function parseSms(sender, body) {
  const text = body.trim();
  const from = senderBank(sender);
  if (!from.trusted) return ignored('sender');
  if (any(rules.otp, text)) return ignored('otp');
  if (any(rules.reject, text)) return ignored('not_a_payment');
  if (any(rules.cardBill, text)) return ignored('bill');

  const reversal = any(rules.reversal, text);
  let completed = text;
  for (const s of rules.futureDebit) completed = completed.replace(rx(s, 'g'), ' ');
  const isDebit = !reversal && any(rules.debit, completed);
  if (!isDebit && !reversal && any(rules.upcoming, text)) return ignored('upcoming');
  const isCredit = reversal || (!isDebit && any(rules.credit, text));

  const amount = amountIn(text);
  if (!amount) {
    if (isDebit && any(rules.foreignAmount, text)) return { status: 'review', reason: 'foreign_currency' };
    return ignored('no_amount');
  }
  if (!isDebit && !isCredit) {
    if (any(rules.informational, text) || !from.bank) return ignored('unclear');
    return { status: 'review', reason: 'unclear', amountPaise: amount.paise, bank: from.bank };
  }

  const payee = cleanPayee(isDebit ? first(rules.payeeDebit, text.slice(amount.end)) : first(rules.payeeCredit, text));
  const account = first(rules.account, text);
  const balance = first(rules.balance, text);
  const review = !from.bank || amount.paise > rules.reviewAbovePaise;
  return {
    status: review ? 'review' : 'parsed',
    reason: review ? (from.bank ? 'large_amount' : 'unknown_sender') : null,
    direction: isDebit ? 'debit' : 'credit',
    amountPaise: amount.paise,
    payee,
    account: account ? account.slice(-4) : null,
    ref: first(rules.ref, text),
    balancePaise: balance ? toPaise(balance) : null,
    channel: channelOf(text),
    transfer: any(rules.transfer, text),
    bank: from.bank,
    category: categoryOf(payee),
  };
}

export function parseNotification(title, body) {
  const r = rules.notification;
  const t = title.trim();
  const b = body.trim();
  const text = !t || b.toLowerCase().includes(t.toLowerCase()) ? b : !b ? t : `${t.replace(/[.!:]+$/, '')}. ${b}`;
  if (any(r.reject, text)) return ignored('not_a_payment');
  const amount = amountIn(text);
  if (!amount) return ignored('no_amount');
  const isCredit = any(r.credit, text);
  if (!isCredit && !any(r.debit, text)) return ignored('unclear');
  const payee = cleanPayee(first(isCredit ? r.payeeCredit : r.payeeDebit, text));
  const account = first(rules.account, text);
  return {
    status: 'parsed',
    reason: null,
    direction: isCredit ? 'credit' : 'debit',
    amountPaise: amount.paise,
    payee,
    account: account ? account.slice(-4) : null,
    ref: first(rules.ref, text),
    balancePaise: null,
    channel: 'upi',
    transfer: any(r.transfer, text),
    bank: null,
    category: categoryOf(payee),
  };
}

let failed = 0;
for (const f of fixtures) {
  const got = f.source === 'notification' ? parseNotification(f.title ?? '', f.body) : parseSms(f.sender, f.body);
  for (const [k, want] of Object.entries(f.expect)) {
    if ((got[k] ?? null) !== want) {
      failed++;
      console.log(`FAIL ${f.name}: ${k} = ${JSON.stringify(got[k] ?? null)}, expected ${JSON.stringify(want)}`);
    }
  }
}
console.log(`Rules: ${fixtures.length} messages, ${failed} wrong values`);

// The Kotlin gate runs before anything is stored. It must drop every OTP and
// must let every real payment through.
const kt = read('android/app/src/main/kotlin/app/kashflow/CaptureFilter.kt');
const ktRx = (name) => {
  const block = new RegExp(`val ${name} =([\\s\\S]*?)\\n\\r?\\n`).exec(kt)[1];
  return [...block.matchAll(/"""([\s\S]*?)"""/g)].map((m) => new RegExp(m[1], 'i'));
};
const [amountRx, otpRx, senderRx] = ['AMOUNT', 'OTP', 'BUSINESS_SENDER'].map(ktRx);
if (!amountRx.length || !otpRx.length || !senderRx.length) throw new Error('Could not read CaptureFilter.kt');
let gate = 0;
for (const f of fixtures) {
  const text = `${f.title ?? ''} ${f.body}`;
  const sender = (f.sender ?? 'APP').trim();
  const kept = amountRx.some((r) => r.test(text)) && !otpRx.some((r) => r.test(text)) && senderRx.some((r) => r.test(sender));
  const mustKeep = f.expect.status !== 'ignored';
  const mustDrop = f.expect.reason === 'otp' || f.expect.reason === 'sender';
  if ((mustKeep && !kept) || (mustDrop && kept)) {
    gate++;
    console.log(`FAIL gate ${f.name}: ${kept ? 'stored' : 'dropped'}`);
  }
}
console.log(`Phone filter: ${fixtures.length} messages, ${gate} wrong`);
process.exit(failed + gate ? 1 : 0);
