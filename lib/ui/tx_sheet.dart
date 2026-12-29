import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../capture/parser.dart' show toPaise;
import '../data/tx.dart';
import 'activity.dart' show KashChip;
import 'format.dart';
import 'glass.dart';
import 'icons.dart';
import 'theme.dart';

/// Edits [tx], or adds a cash payment when it is null.
Future<void> showTxSheet(BuildContext context, AppState state, Tx? tx) =>
    showGlassSheet<void>(context, _TxSheet(state: state, tx: tx));

/// Paise from "1,240.50", or null if it is not an amount above zero.
int? readAmount(String text) {
  final raw = text.trim();
  if (!RegExp(r'^[\d,]{0,14}\d(\.\d{1,2})?$').hasMatch(raw)) return null;
  final paise = toPaise(raw);
  return paise > 0 ? paise : null;
}

class _TxSheet extends StatefulWidget {
  const _TxSheet({required this.state, required this.tx});

  final AppState state;
  final Tx? tx;

  @override
  State<_TxSheet> createState() => _TxSheetState();
}

class _TxSheetState extends State<_TxSheet> {
  late String _category = widget.tx?.category ?? 'Other';
  late bool _transfer = widget.tx?.transfer ?? false;
  late bool _isDebit = widget.tx?.isDebit ?? true;
  late final _amount = TextEditingController(
    text: switch (widget.tx?.amountPaise) {
      null || 0 => '',
      final paise => formatRupees(paise).substring(1),
    },
  );
  late final _name = TextEditingController(
    text: widget.tx?.payee == null ? '' : widget.tx!.title,
  );
  String? _error;
  bool _showMessage = false;
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final paise = readAmount(_amount.text);
    if (paise == null) {
      setState(() => _error = 'Enter an amount in rupees, like 240 or 240.50');
      return;
    }
    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    final typed = _name.text.trim();
    final old = widget.tx;
    final tx =
        old ??
        Tx(
          id: 'manual-${_randomId()}',
          amountPaise: paise,
          isDebit: _isDebit,
          at: DateTime.now(),
          source: 'manual',
          channel: 'cash',
        );
    await widget.state.update(
      tx.confirmed(
        amountPaise: paise,
        isDebit: _isDebit,
        // The box shows "swiggy" for "swiggy@ybl". Unchanged means keep it.
        payee: typed.isEmpty
            ? null
            : typed == old?.title
            ? old?.payee
            : typed,
        category: _category,
        transfer: _transfer,
      ),
    );
    navigator.pop();
  }

  static String _randomId() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }

  Future<void> _remove(Tx tx) async {
    final navigator = Navigator.of(context);
    await widget.state.remove(tx);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final tx = widget.tx;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tx?.title ?? 'Cash payment',
          style: type(24, weight: 600, width: 108, height: 1.15),
        ),
        const SizedBox(height: 4),
        Text(
          tx == null
              ? 'UPI, card and bank payments are added by themselves.'
              : [
                  '${tx.at.day} ${monthName(tx.at)}, ${timeLabel(tx.at)}',
                  ?tx.bank,
                  if (tx.account case final account?) 'account $account',
                ].join(', '),
          style: type(15.5, color: KashColors.slate, height: 1.35),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _amount,
          autofocus: tx == null || tx.amountPaise == 0,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: type(34, weight: 600),
          decoration: InputDecoration(
            labelText: 'Amount',
            prefixText: '₹ ',
            prefixStyle: type(34, weight: 600),
            errorText: _error,
          ),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _name,
          maxLength: 60,
          textCapitalization: TextCapitalization.words,
          style: type(17),
          decoration: InputDecoration(
            labelText: _isDebit ? 'Paid to' : 'Received from',
            counterText: '',
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            for (final (value, label) in [(true, 'Paid'), (false, 'Received')])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: KashChip(
                  label: label,
                  selected: _isDebit == value,
                  onTap: () => setState(() => _isDebit = value),
                ),
              ),
          ],
        ),
        const SizedBox(height: 22),
        Text('Category', style: type(17, weight: 600)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in categories)
              KashChip(
                label: c,
                icon: KashIcons.category(c),
                selected: !_transfer && _category == c,
                onTap: () => setState(() {
                  _category = c;
                  _transfer = false;
                }),
              ),
            KashChip(
              label: 'My own account',
              icon: KashIcons.transfer,
              selected: _transfer,
              onTap: () => setState(() => _transfer = !_transfer),
            ),
          ],
        ),
        if (_transfer)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Money moved between your own accounts is not counted as spent '
              'or received.',
              style: type(15, color: KashColors.slate, height: 1.35),
            ),
          ),
        if (tx?.raw case final raw?) ...[
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _showMessage = !_showMessage),
              child: Text(
                _showMessage ? 'Hide original message' : 'Show original message',
              ),
            ),
          ),
          AnimatedSize(
            duration: motion(context, 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _showMessage
                ? SelectableText(
                    raw,
                    style: type(15, color: KashColors.slate, height: 1.4),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
        const SizedBox(height: 22),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(tx == null ? 'Add payment' : 'Save'),
        ),
        const SizedBox(height: 4),
        if (tx == null)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          )
        else
          TextButton(
            style: TextButton.styleFrom(foregroundColor: KashColors.brick),
            onPressed: () => _remove(tx),
            child: const Text('Remove payment'),
          ),
      ],
    );
  }
}
