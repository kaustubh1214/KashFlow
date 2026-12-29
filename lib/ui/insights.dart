import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/tx.dart';
import 'format.dart';
import 'glass.dart';
import 'icons.dart';
import 'shell.dart';
import 'theme.dart';

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({
    super.key,
    required this.state,
    required this.onCategory,
    required this.onAsk,
  });

  final AppState state;
  final VoidCallback onAsk;
  final void Function(String category, DateTime month) onCategory;

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  static List<MapEntry<String, List<Tx>>> _ranked(
    Iterable<Tx> items,
    String Function(Tx) key,
  ) {
    final groups = <String, List<Tx>>{};
    for (final t in items) {
      groups.putIfAbsent(key(t), () => []).add(t);
    }
    return groups.entries.toList()..sort(
      (a, b) => AppState.total(b.value).compareTo(AppState.total(a.value)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final spent = widget.state.inMonth(_month).toList();
    final total = AppState.total(spent);
    final first = widget.state.all.lastOrNull?.at ?? now;
    final canGoBack = _month.isAfter(DateTime(first.year, first.month));
    final canGoOn = _month.isBefore(DateTime(now.year, now.month));
    final payees = _ranked(
      spent.where((t) => t.payee != null),
      (t) => t.title,
    ).take(5).toList();

    return ListView(
      key: const PageStorageKey('insights'),
      padding: EdgeInsets.fromLTRB(
        0,
        MediaQuery.paddingOf(context).top + 12,
        0,
        dockSpace(context),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _month.year == now.year
                      ? monthName(_month)
                      : '${monthName(_month)} ${_month.year}',
                  style: type(28, weight: 600, width: 112),
                ),
              ),
              _step(KashIcons.back, 'Earlier month', canGoBack, -1),
              const SizedBox(width: 8),
              _step(KashIcons.forward, 'Later month', canGoOn, 1),
            ],
          ),
        ),
        if (widget.state.all.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Pressable(
              onTap: widget.onAsk,
              child: Glass(
                radius: 27,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    const Icon(
                      KashIcons.chat,
                      size: 24,
                      color: KashColors.peacock,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Ask about your spending',
                        style: type(17, weight: 550),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 18),
        if (spent.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Glass(
              child: Text(
                'Nothing spent in ${monthName(_month)}. Once you pay for '
                'something, you will see here where the money went.',
                style: type(16, color: KashColors.slate, height: 1.4),
              ),
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              '${formatRupees(total)} went here',
              style: type(18, color: KashColors.slate),
            ),
          ),
          const SizedBox(height: 14),
          _FlowSplit(
            key: ValueKey(_month),
            total: total,
            parts: _ranked(spent, (t) => t.category),
            onTap: (category) => widget.onCategory(category, _month),
          ),
          if (payees.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
              child: Glass(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Paid the most to', style: type(18, weight: 600)),
                    const SizedBox(height: 6),
                    for (final p in payees) _payee(p.key, p.value),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _step(IconData icon, String label, bool enabled, int by) => Opacity(
    opacity: enabled ? 1 : 0.35,
    child: GlassButton(
      icon: icon,
      label: label,
      onTap: enabled
          ? () => setState(
              () => _month = DateTime(_month.year, _month.month + by),
            )
          : null,
    ),
  );

  static Widget _payee(String name, List<Tx> items) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              text: name,
              style: type(17, weight: 550),
              children: [
                TextSpan(
                  text: items.length == 1
                      ? '  once'
                      : '  ${items.length} times',
                  style: type(14.5, weight: 450, color: KashColors.slate),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 12),
        RowAmount(
          formatRupees(AppState.total(items)),
          style: type(17, weight: 600),
        ),
      ],
    ),
  );
}

/// The month's money as one river that splits into a stream per category.
/// Each stream is as thick as its share.
class _FlowSplit extends StatelessWidget {
  const _FlowSplit({
    super.key,
    required this.total,
    required this.parts,
    required this.onTap,
  });

  final int total;
  final List<MapEntry<String, List<Tx>>> parts;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final row = math.max(
      60.0,
      MediaQuery.textScalerOf(context).scale(17) * 1.2 +
          MediaQuery.textScalerOf(context).scale(14.5) * 1.3 +
          18,
    );
    final amounts = [for (final p in parts) AppState.total(p.value)];
    final river = MediaQuery.sizeOf(context).width * 0.36;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: motion(context, 1100),
      curve: Curves.easeInOutCubic,
      builder: (context, drawn, _) => CustomPaint(
        painter: _RiverPainter(
          shares: [for (final a in amounts) a / total],
          row: row,
          width: river,
          drawn: drawn,
        ),
        child: Column(
          children: [
            for (final (i, part) in parts.indexed)
              Opacity(
                opacity: ((drawn - 0.55) / 0.45).clamp(0, 1),
                child: Pressable(
                  onTap: () => onTap(part.key),
                  child: SizedBox(
                    height: row,
                    child: Padding(
                      padding: EdgeInsets.only(left: river + 14, right: 20),
                      child: Row(
                        children: [
                          Icon(
                            KashIcons.category(part.key),
                            size: 23,
                            color: KashColors.ink,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  part.key,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: type(17, weight: 550, height: 1.2),
                                ),
                                Text(
                                  _percent(amounts[i] / total),
                                  maxLines: 1,
                                  softWrap: false,
                                  style: type(
                                    14.5,
                                    weight: 450,
                                    color: KashColors.slate,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          RowAmount(
                            formatRupees(amounts[i]),
                            style: type(18, weight: 600),
                            share: 0.28,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _percent(double share) =>
      share < 0.01 ? 'Under 1%' : '${(share * 100).round()}%';
}

class _RiverPainter extends CustomPainter {
  const _RiverPainter({
    required this.shares,
    required this.row,
    required this.width,
    required this.drawn,
  });

  /// Largest first, adding up to 1.
  final List<double> shares;
  final double row;
  final double width;
  final double drawn;

  @override
  void paint(Canvas canvas, Size size) {
    // As thick as fits without the largest stream touching the next row.
    final river = math.min((row - 10) / shares.first, size.height * 0.8);
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(0, 0, width * drawn, size.height));
    var from = (size.height - river) / 2;
    for (final (i, share) in shares.indexed) {
      final thick = math.max(share * river, 2.5);
      final to = row * (i + 0.5) - thick / 2;
      final bend = width * 0.5;
      final color = Color.lerp(
        KashColors.peacock,
        KashColors.aqua,
        shares.length == 1 ? 0 : i / (shares.length - 1),
      )!;
      canvas.drawPath(
        Path()
          ..moveTo(0, from)
          ..cubicTo(bend, from, width - bend, to, width, to)
          ..lineTo(width, to + thick)
          ..cubicTo(
            width - bend,
            to + thick,
            bend,
            from + thick,
            0,
            from + thick,
          )
          ..close(),
        Paint()..color = color,
      );
      from += share * river;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RiverPainter old) =>
      old.drawn != drawn || old.shares != shares || old.width != width;
}
