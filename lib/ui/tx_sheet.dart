import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../capture/parser.dart' show toPaise;
import '../data/tx.dart';
import 'format.dart';
import 'theme.dart';

Future<void> showTxSheet(BuildContext context, AppState state, Tx tx) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFFF9FCFF),
      builder: (_) => _TxSheet(state: state, tx: tx),
    );

class _TxSheet extends StatefulWidget {
  const _TxSheet({required this.state, required this.tx});

  final AppState state;
  final Tx tx;

  @override
  State<_TxSheet> createState() => _TxSheetState();
}

class _TxSheetState extends State<_TxSheet> {
  static final _amountFormat = RegExp(r'^[\d,]{0,14}\d(\.\d{1,2})?$');

  late String _category = widget.tx.category;
  late bool _transfer = widget.tx.transfer;
  late bool _isDebit = widget.tx.isDebit;
  late final TextEditingController _amount = TextEditingController(
    text: widget.tx.amountPaise == 0
        ? ''
        : formatRupees(widget.tx.amountPaise).substring(1),
  );
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final raw = _amount.text.trim();
    final paise = _amountFormat.hasMatch(raw) ? toPaise(raw) : 0;
    if (paise <= 0) {
      setState(() => _error = 'Enter an amount in rupees, like 240 or 240.50');
      return;
    }
    final navigator = Navigator.of(context);
    await widget.state.update(
      widget.tx.confirmed(
        amountPaise: paise,
        isDebit: _isDebit,
        category: _category,
        transfer: _transfer,
      ),
    );
    navigator.pop();
  }

  Future<void> _remove() async {
    final navigator = Navigator.of(context);
    await widget.state.remove(widget.tx);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final tx = widget.tx;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tx.title,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          Text(
            '${tx.at.day} '
            '${monthName(tx.at)}, ${timeLabel(tx.at)}',
            style: const TextStyle(color: KashColors.muted),
          ),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('Paid')),
              ButtonSegment(value: false, label: Text('Received')),
            ],
            selected: {_isDebit},
            onSelectionChanged: (v) => setState(() => _isDebit = v.first),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Amount',
              prefixText: '₹ ',
              errorText: _error,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Category', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final c in categories)
                ChoiceChip(
                  label: Text(c),
                  avatar: Icon(
                    categoryIcon(c),
                    size: 18,
                    color: categoryColor(c),
                  ),
                  showCheckmark: false,
                  selected: !_transfer && _category == c,
                  onSelected: (_) => setState(() {
                    _category = c;
                    _transfer = false;
                  }),
                ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Between my own accounts'),
            subtitle: const Text('Not counted as spending or income'),
            value: _transfer,
            onChanged: (v) => setState(() => _transfer = v),
          ),
          if (tx.raw != null)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Original message'),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: SelectableText(tx.raw!),
                ),
                const SizedBox(height: 12),
              ],
            ),
          const SizedBox(height: 8),
          FilledButton(onPressed: _save, child: const Text('Save')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: KashColors.coral),
            onPressed: _remove,
            child: const Text('Not a payment, remove it'),
          ),
        ],
      ),
    );
  }
}
