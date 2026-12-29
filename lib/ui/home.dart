import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/tx.dart';
import 'format.dart';
import 'glass.dart';
import 'theme.dart';
import 'tx_sheet.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: GlassBackground(
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) {
          final today = DateTime.now();
          final review = state.toReview.toList();
          final days = _byDay(state.all.where((t) => !t.needsReview));
          final cards = <Widget>[
            _Summary(state: state, month: today),
            if (!state.status.sms || !state.status.notifications)
              _TrackingCard(state: state),
            if (review.isNotEmpty)
              _TxGroup(
                title: 'Please check',
                note: 'KashFlow was not sure about these. They are not counted '
                    'until you save them.',
                items: review,
                state: state,
              ),
            for (final day in days)
              _TxGroup(
                title: dayLabel(day.first.at, today),
                items: day,
                state: state,
              ),
            if (state.all.isEmpty) const _Empty(),
          ];
          final safe = MediaQuery.paddingOf(context);
          final listTop = safe.top + 8 + _TopBar.height + 14;
          return Stack(
            children: [
              RefreshIndicator(
                edgeOffset: listTop,
                onRefresh: state.refresh,
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    16,
                    listTop,
                    16,
                    safe.bottom + 24,
                  ),
                  itemCount: cards.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                  // Only the first cards move in. Fading rows in while the
                  // user scrolls would feel slow.
                  itemBuilder: (context, i) =>
                      i < 5 ? Reveal(order: i, child: cards[i]) : cards[i],
                ),
              ),
              // Stays on top, so payments blur as they scroll behind it.
              Positioned(
                top: safe.top + 8,
                left: 16,
                right: 16,
                height: _TopBar.height,
                child: _TopBar(state: state),
              ),
            ],
          );
        },
      ),
    ),
  );

  static List<List<Tx>> _byDay(Iterable<Tx> items) {
    final days = <DateTime, List<Tx>>{};
    for (final t in items) {
      days.putIfAbsent(DateTime(t.at.year, t.at.month, t.at.day), () => [])
          .add(t);
    }
    return days.values.toList();
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.state});

  static const height = 60.0;

  final AppState state;

  Future<void> _deleteAll(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete all payments?'),
        content: const Text(
          'This erases everything KashFlow saved on this phone. It can\'t be '
          'undone. Your SMS and UPI apps are not touched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep them'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: KashColors.coral),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete all'),
          ),
        ],
      ),
    );
    if (sure ?? false) await state.deleteEverything();
  }

  Future<void> _import(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final String text;
    if (!state.status.sms && !await state.requestSms()) {
      text = 'Allow SMS in App settings to import older payments.';
    } else {
      final found = await state.importSms();
      text = found <= 0
          ? 'No new payments found.'
          : 'Added $found ${found == 1 ? 'payment' : 'payments'}.';
    }
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) => Glass(
    blur: true,
    radius: 22,
    padding: const EdgeInsets.only(left: 20, right: 6),
    child: Row(
      children: [
        const Expanded(
          child: Text(
            'KashFlow',
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
        ),
        PopupMenuButton<VoidCallback>(
          tooltip: 'More',
          onSelected: (action) => action(),
          itemBuilder: (_) => [
            PopupMenuItem(
              value: () => _import(context),
              child: const Text('Import last 3 months'),
            ),
            PopupMenuItem(
              value: () => _deleteAll(context),
              child: const Text('Delete all payments'),
            ),
          ],
        ),
      ],
    ),
  );
}

class _Summary extends StatelessWidget {
  const _Summary({required this.state, required this.month});

  final AppState state;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final spent = state.spentIn(month);
    return Glass(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Spent in ${monthName(month)}',
            style: const TextStyle(fontSize: 15, color: KashColors.muted),
          ),
          const SizedBox(height: 4),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: spent.toDouble()),
            duration: motion(context, 700),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                formatRupees(value.round()),
                style: const TextStyle(
                  fontSize: 46,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.4,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Icon(
                Icons.south_west_rounded,
                size: 18,
                color: KashColors.green,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${formatRupees(state.receivedIn(month))} received',
                  style: const TextStyle(
                    color: KashColors.green,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TrackingCard extends StatelessWidget {
  const _TrackingCard({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => Glass(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Automatic tracking is not fully on',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        if (!state.status.sms)
          TextButton.icon(
            onPressed: () async {
              if (!await state.requestSms()) {
                await state.source.openAppSettings();
              }
            },
            icon: const Icon(Icons.sms_rounded),
            label: const Text('Allow bank SMS'),
          ),
        if (!state.status.notifications)
          TextButton.icon(
            onPressed: state.source.openNotificationAccess,
            icon: const Icon(Icons.notifications_rounded),
            label: const Text('Connect UPI apps'),
          ),
      ],
    ),
  );
}

class _TxGroup extends StatelessWidget {
  const _TxGroup({
    required this.title,
    required this.items,
    required this.state,
    this.note,
  });

  final String title;
  final String? note;
  final List<Tx> items;
  final AppState state;

  @override
  Widget build(BuildContext context) => Glass(
    padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        if (note != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Text(note!, style: const TextStyle(color: KashColors.muted)),
          ),
        const SizedBox(height: 4),
        for (final t in items)
          _TxRow(tx: t, onTap: () => showTxSheet(context, state, t)),
      ],
    ),
  );
}

class _TxRow extends StatelessWidget {
  const _TxRow({required this.tx, required this.onTap});

  final Tx tx;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = tx.transfer ? KashColors.blue : categoryColor(tx.category);
    final account = [
      ?tx.bank,
      if (tx.account != null) '••${tx.account}',
    ].join(' ');
    final amount = tx.amountPaise == 0
        ? 'Add amount'
        : '${tx.isDebit ? '−' : '+'}${formatRupees(tx.amountPaise)}';
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  tx.transfer
                      ? Icons.swap_horiz_rounded
                      : categoryIcon(tx.category),
                  size: 21,
                  color: color,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tx.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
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
                      style: const TextStyle(
                        fontSize: 13,
                        color: KashColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                amount,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: tx.isDebit ? KashColors.ink : KashColors.green,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => const Glass(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'No payments yet',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        SizedBox(height: 6),
        Text(
          'Your next UPI, card or bank payment will show up here. To add '
          'older ones, open the menu at the top and choose Import last '
          '3 months.',
          style: TextStyle(height: 1.45, color: KashColors.muted),
        ),
      ],
    ),
  );
}
