import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../cloud/assistant.dart';
import '../data/tx.dart';
import 'budget_sheet.dart';
import 'flow.dart';
import 'format.dart';
import 'glass.dart';
import 'icons.dart';
import 'settings.dart';
import 'shell.dart';
import 'theme.dart';
import 'tx_list.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.state,
    required this.assistant,
    required this.onSeeAll,
  });

  final AppState state;
  final Assistant assistant;
  final VoidCallback onSeeAll;

  static const _curve = 150.0;
  static const _shownRows = 12;

  /// Where the words end and the curve starts. The words and the curve are
  /// drawn by different widgets, so both use this.
  static double _curveTop(BuildContext context) {
    final text = MediaQuery.textScalerOf(context);
    return MediaQuery.paddingOf(context).top +
        12 +
        math.max(48, text.scale(24) * 1.2) +
        18 +
        text.scale(17) * 1.4 +
        text.scale(60) * 1.05 +
        text.scale(16) * 1.5 +
        20;
  }

  /// This month's spending so far, as the shape of the flow.
  static FlowScene flow(BuildContext context, AppState state) {
    final now = DateTime.now();
    final days = DateTime(now.year, now.month + 1, 0).day;
    final spent = List.filled(days + 1, 0);
    for (final t in state.inMonth(now)) {
      spent[t.at.day] += t.amountPaise;
    }
    for (var d = 1; d <= days; d++) {
      spent[d] += spent[d - 1];
    }
    final total = spent[days];
    final top = _curveTop(context);
    if (total == 0) {
      return FlowScene.calm(top: top + 20, height: 80, strength: 0.7);
    }
    final budget = state.budgetPaise;
    final highest = math.max(total, budget ?? 0);
    return FlowScene(
      points: [
        for (var i = 0; i < FlowScene.samples; i++)
          () {
            final day = i / (FlowScene.samples - 1) * days;
            final from = spent[day.floor()];
            final to = spent[math.min(day.floor() + 1, days)];
            return (from + (to - from) * (day - day.floor())) / highest;
          }(),
      ],
      top: top,
      height: _curve,
      now: now.day / days,
      dot: 1,
      limit: budget == null ? 1 : budget / highest,
      limitOpacity: budget == null ? 0 : 1,
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final review = state.toReview.toList();
    final recent = <List<Tx>>[];
    var rows = 0;
    for (final day in byDay(state.all.where((t) => !t.needsReview))) {
      if (rows >= _shownRows) break;
      recent.add(day);
      rows += day.length;
    }
    final top = MediaQuery.paddingOf(context).top;
    return RefreshIndicator(
      edgeOffset: top + 60,
      onRefresh: () async {
        await state.refresh();
        await assistant.backup.run();
      },
      child: ListView(
        key: const PageStorageKey('home'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, top + 12, 16, dockSpace(context)),
        children: [
          SizedBox(
            height: _curveTop(context) - top - 12 + _curve + 14,
            child: _Hero(state: state, assistant: assistant, month: now),
          ),
          _MonthPanel(state: state, month: now),
          if (!state.status.sms || !state.status.notifications) ...[
            const SizedBox(height: 14),
            _TrackingPanel(state: state),
          ],
          if (review.isNotEmpty) ...[
            const SizedBox(height: 14),
            TxGroup(
              title: 'Please check',
              note: 'KashFlow was not sure about these. They count once you '
                  'save them.',
              items: review,
              state: state,
            ),
          ],
          for (final day in recent) ...[
            const SizedBox(height: 14),
            TxGroup.day(day, state),
          ],
          if (state.all.isEmpty) ...[
            const SizedBox(height: 14),
            const _Empty(),
          ] else if (rows < state.all.length - review.length)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: TextButton(
                onPressed: onSeeAll,
                child: const Text('See all payments'),
              ),
            ),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.state,
    required this.assistant,
    required this.month,
  });

  final AppState state;
  final Assistant assistant;
  final DateTime month;

  /// Compared with the same days of last month, when there is something to
  /// compare with.
  String? get _comparison {
    final last = DateTime(month.year, month.month - 1);
    final before = AppState.total(
      state.inMonth(last).where((t) => t.at.day <= month.day),
    );
    if (before == 0) return null;
    final gap = state.spentIn(month) - before;
    final rupees = formatRupees((gap.abs() / 100).round() * 100);
    return gap == 0
        ? 'Same as this time in ${monthName(last)}'
        : '$rupees ${gap < 0 ? 'less' : 'more'} than this time in '
              '${monthName(last)}';
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _line(
                monthName(month),
                type(24, weight: 600, width: 112, height: 1.2),
              ),
            ),
            GlassButton(
              icon: KashIcons.gear,
              label: 'Settings',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SettingsScreen(assistant: assistant),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          'Spent so far',
          style: type(17, color: KashColors.slate, height: 1.4),
        ),
        CountUp(
          value: state.spentIn(month),
          builder: (value) => _line(
            formatRupees(value),
            type(60, weight: 600, width: 104, height: 1.05),
          ),
        ),
        if (_comparison case final text?)
          _line(text, type(16, color: KashColors.slate, height: 1.5)),
      ],
    ),
  );

  /// Always one line, or the words would run into the curve below them.
  static Widget _line(String text, TextStyle style) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(text, maxLines: 1, style: style),
  );
}

/// Money in, and what is left of the budget.
class _MonthPanel extends StatelessWidget {
  const _MonthPanel({required this.state, required this.month});

  final AppState state;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final budget = state.budgetPaise;
    final spent = state.spentIn(month);
    final left = budget == null ? 0 : budget - spent;
    return Glass(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _figure(
                  'Received',
                  formatRupees(state.receivedIn(month)),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Pressable(
                  onTap: () => showBudgetSheet(context, state),
                  child: budget == null
                      ? _figure('Budget', 'Set one', KashColors.peacock)
                      : _figure(
                          left < 0 ? 'Over budget by' : 'Left to spend',
                          formatRupees(left.abs()),
                          left < 0 ? KashColors.brick : null,
                        ),
                ),
              ),
            ],
          ),
          if (budget != null) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: TweenAnimationBuilder<double>(
                tween: Tween(
                  begin: 0,
                  end: (spent / budget).clamp(0, 1).toDouble(),
                ),
                duration: motion(context, 900),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) => LinearProgressIndicator(
                  value: value,
                  minHeight: 7,
                  semanticsLabel: 'Budget used',
                  color: left < 0 ? KashColors.brick : KashColors.peacock,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${formatRupees(spent)} of ${formatRupees(budget)}',
              style: type(14, color: KashColors.slate),
            ),
          ],
        ],
      ),
    );
  }

  static Widget _figure(String label, String value, [Color? color]) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: type(15, color: KashColors.slate)),
      const SizedBox(height: 2),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          value,
          style: type(25, weight: 600, height: 1.15, color: color),
        ),
      ),
    ],
  );
}

class _TrackingPanel extends StatelessWidget {
  const _TrackingPanel({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => Glass(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Tracking is not fully on', style: type(18, weight: 600)),
        const SizedBox(height: 4),
        Text(
          'Payments can be missed until you allow this.',
          style: type(15, color: KashColors.slate, height: 1.35),
        ),
        const SizedBox(height: 6),
        if (!state.status.sms)
          _allow(KashIcons.message, 'Allow bank SMS', () async {
            if (!await state.requestSms()) await state.source.openAppSettings();
          }),
        if (!state.status.notifications)
          _allow(
            KashIcons.bell,
            'Connect UPI apps',
            state.source.openNotificationAccess,
          ),
      ],
    ),
  );

  static Widget _allow(IconData icon, String label, VoidCallback onTap) =>
      Pressable(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 23, color: KashColors.peacock),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: type(17, weight: 600, color: KashColors.peacock),
                ),
              ),
              const Icon(KashIcons.forward, size: 18, color: KashColors.slate),
            ],
          ),
        ),
      );
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => Glass(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('No payments yet', style: type(20, weight: 600)),
        const SizedBox(height: 6),
        Text(
          'Your next UPI, card or bank payment will show up here. To add '
          'older ones, open Settings and choose Import last 3 months.',
          style: type(16, color: KashColors.slate, height: 1.4),
        ),
      ],
    ),
  );
}
