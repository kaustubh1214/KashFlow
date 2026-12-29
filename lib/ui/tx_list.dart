import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/tx.dart';
import 'format.dart';
import 'glass.dart';
import 'icons.dart';
import 'theme.dart';
import 'tx_sheet.dart';

/// Splits payments, newest first, into days.
List<List<Tx>> byDay(Iterable<Tx> items) {
  final days = <DateTime, List<Tx>>{};
  for (final t in items) {
    days
        .putIfAbsent(DateTime(t.at.year, t.at.month, t.at.day), () => [])
        .add(t);
  }
  return days.values.toList();
}

/// A glass panel of payments under one heading.
class TxGroup extends StatelessWidget {
  const TxGroup({
    super.key,
    required this.title,
    required this.items,
    required this.state,
    this.note,
  });

  /// One day, with what was spent on it.
  factory TxGroup.day(List<Tx> items, AppState state) => TxGroup(
    title: dayLabel(items.first.at, DateTime.now()),
    items: items,
    state: state,
  );

  final String title;
  final String? note;
  final List<Tx> items;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final spent = AppState.total(items.where((t) => t.counts && t.isDebit));
    return Glass(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: type(17, weight: 600))),
              if (spent > 0 && items.length > 1)
                Text(
                  formatRupees(spent),
                  style: type(15, color: KashColors.slate),
                ),
            ],
          ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                note!,
                style: type(15, color: KashColors.amber, height: 1.35),
              ),
            ),
          const SizedBox(height: 4),
          for (final (i, t) in items.indexed) ...[
            if (i > 0)
              const Divider(
                height: 1,
                thickness: 1,
                indent: 38,
                color: KashColors.line,
              ),
            TxRow(tx: t, onTap: () => showTxSheet(context, state, t)),
          ],
        ],
      ),
    );
  }
}

class TxRow extends StatelessWidget {
  const TxRow({super.key, required this.tx, required this.onTap});

  final Tx tx;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final account = [?tx.bank, ?tx.account].join(' ');
    return Pressable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            Icon(
              tx.transfer ? KashIcons.transfer : KashIcons.category(tx.category),
              size: 24,
              color: tx.needsReview ? KashColors.amber : KashColors.peacock,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tx.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type(17, weight: 550, height: 1.2),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      tx.transfer ? 'Transfer' : tx.category,
                      timeLabel(tx.at),
                      if (account.isNotEmpty) account,
                    ].join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type(14, weight: 450, color: KashColors.slate),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            RowAmount(
              tx.amountPaise == 0
                  ? 'Add amount'
                  : '${tx.isDebit ? '' : '+'}${formatRupees(tx.amountPaise)}',
              style: type(
                18,
                weight: 600,
                color: tx.amountPaise == 0
                    ? KashColors.amber
                    : tx.isDebit
                    ? KashColors.ink
                    : KashColors.peacock,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
