import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/tx.dart';
import 'format.dart';
import 'glass.dart';
import 'icons.dart';
import 'shell.dart';
import 'theme.dart';
import 'tx_list.dart';

enum TxKind {
  all('All'),
  paid('Paid'),
  received('Received'),
  transfers('Transfers'),
  review('To check');

  const TxKind(this.label);

  final String label;

  bool matches(Tx t) => switch (this) {
    all => true,
    paid => t.isDebit && !t.transfer && !t.needsReview,
    received => !t.isDebit && !t.transfer && !t.needsReview,
    transfers => t.transfer,
    review => t.needsReview,
  };
}

/// What the payments screen shows. Lives in the shell, so it survives
/// switching screens and Insights can set it.
class ActivityFilter extends ChangeNotifier {
  ActivityFilter() {
    search.addListener(notifyListeners);
  }

  final search = TextEditingController();
  TxKind _kind = TxKind.all;
  String? _category;
  DateTime? _month;

  TxKind get kind => _kind;
  String? get category => _category;
  DateTime? get month => _month;

  set kind(TxKind kind) {
    _kind = kind;
    notifyListeners();
  }

  void reset({String? category, DateTime? month}) {
    _kind = category == null ? TxKind.all : TxKind.paid;
    _category = category;
    _month = month;
    search.clear();
    notifyListeners();
  }

  bool matches(Tx t) {
    if (!_kind.matches(t)) return false;
    if (_category != null && t.category != _category) return false;
    final month = _month;
    if (month != null &&
        (t.at.year != month.year || t.at.month != month.month)) {
      return false;
    }
    final words = search.text.trim().toLowerCase();
    if (words.isEmpty) return true;
    final amount = formatRupees(t.amountPaise).substring(1);
    return t.title.toLowerCase().contains(words) ||
        t.category.toLowerCase().contains(words) ||
        (t.bank?.toLowerCase().contains(words) ?? false) ||
        amount.startsWith(words) ||
        amount.replaceAll(',', '').startsWith(words);
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }
}

class ActivityScreen extends StatelessWidget {
  const ActivityScreen({super.key, required this.state, required this.filter});

  final AppState state;
  final ActivityFilter filter;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: filter,
    builder: (context, _) {
      final days = byDay(state.all.where(filter.matches));
      final top = MediaQuery.paddingOf(context).top;
      return ListView.builder(
        key: const PageStorageKey('activity'),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(
          16,
          top + 12,
          16,
          dockSpace(context) + MediaQuery.viewInsetsOf(context).bottom,
        ),
        itemCount: 1 + (days.isEmpty ? 1 : days.length),
        itemBuilder: (context, i) => i == 0
            ? _header()
            : Padding(
                padding: const EdgeInsets.only(top: 14),
                child: days.isEmpty
                    ? _nothing()
                    : TxGroup.day(days[i - 1], state),
              ),
      );
    },
  );

  Widget _header() {
    final kinds = [
      TxKind.all,
      TxKind.paid,
      TxKind.received,
      if (state.all.any((t) => t.transfer)) TxKind.transfers,
      if (state.toReview.isNotEmpty || filter.kind == TxKind.review)
        TxKind.review,
    ];
    final month = filter.month;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: SizedBox(
            height: 48,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Payments',
                style: type(28, weight: 600, width: 112),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: filter.search,
          textInputAction: TextInputAction.search,
          style: type(17),
          decoration: InputDecoration(
            hintText: 'Name, bank or amount',
            prefixIcon: const Icon(KashIcons.search, size: 22),
            suffixIcon: filter.search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(KashIcons.close, size: 20),
                    onPressed: filter.search.clear,
                  ),
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            spacing: 8,
            children: [
              if (filter.category case final category?)
                KashChip(
                  label: month == null
                      ? category
                      : '$category in ${monthName(month)}',
                  icon: KashIcons.close,
                  selected: true,
                  onTap: filter.reset,
                )
              else
                for (final kind in kinds)
                  KashChip(
                    label: kind.label,
                    selected: filter.kind == kind,
                    onTap: () => filter.kind = kind,
                  ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _nothing() => Glass(
    child: Text(
      state.all.isEmpty
          ? 'Payments will be listed here as they happen.'
          : 'No payment matches this. Try a shorter word, or choose All.',
      style: type(16, color: KashColors.slate, height: 1.4),
    ),
  );
}

/// A choice in a row of choices.
class KashChip extends StatelessWidget {
  const KashChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.white : KashColors.ink;
    return Pressable(
      onTap: onTap,
      selected: selected,
      child: AnimatedContainer(
        duration: motion(context, 220),
        curve: Curves.easeOut,
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? KashColors.peacock
              : Colors.white.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 19, color: color),
              const SizedBox(width: 7),
            ],
            Flexible(
              child: Text(label, style: type(15.5, weight: 550, color: color)),
            ),
          ],
        ),
      ),
    );
  }
}
