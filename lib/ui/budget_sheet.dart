import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import 'format.dart';
import 'glass.dart';
import 'theme.dart';
import 'tx_sheet.dart' show readAmount;

Future<void> showBudgetSheet(BuildContext context, AppState state) =>
    showGlassSheet<void>(context, _BudgetSheet(state: state));

class _BudgetSheet extends StatefulWidget {
  const _BudgetSheet({required this.state});

  final AppState state;

  @override
  State<_BudgetSheet> createState() => _BudgetSheetState();
}

class _BudgetSheetState extends State<_BudgetSheet> {
  late final _amount = TextEditingController(
    text: widget.state.budgetPaise == null
        ? ''
        : formatRupees(widget.state.budgetPaise!).substring(1),
  );
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save(int? paise) async {
    final navigator = Navigator.of(context);
    await widget.state.setBudget(paise);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final last = widget.state.spentIn(DateTime(now.year, now.month - 1));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Monthly budget', style: type(24, weight: 600, width: 108)),
        const SizedBox(height: 4),
        Text(
          last == 0
              ? 'The most you want to spend in a month.'
              : 'The most you want to spend in a month. Last month you spent '
                    '${formatRupees(last)}.',
          style: type(16, color: KashColors.slate, height: 1.35),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _amount,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: type(34, weight: 600),
          decoration: InputDecoration(
            labelText: 'Budget',
            prefixText: '₹ ',
            prefixStyle: type(34, weight: 600),
            errorText: _error,
          ),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () {
            final paise = readAmount(_amount.text);
            if (paise == null) {
              setState(() => _error = 'Enter an amount in rupees, like 25,000');
            } else {
              _save(paise);
            }
          },
          child: const Text('Save budget'),
        ),
        const SizedBox(height: 4),
        TextButton(
          onPressed: widget.state.budgetPaise == null
              ? () => Navigator.pop(context)
              : () => _save(null),
          child: Text(
            widget.state.budgetPaise == null ? 'Cancel' : 'Remove budget',
          ),
        ),
      ],
    );
  }
}
