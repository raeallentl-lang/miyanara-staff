import 'package:flutter/material.dart';

import 'api.dart';
import 'orders.dart' show peso;
import 'theme.dart';

/// Owner enters the store cashier's total for one day.
/// Saving again for the same day replaces the amount; it is not added twice.
class CashierDialog extends StatefulWidget {
  const CashierDialog({super.key, required this.api, required this.summary});
  final Api api;
  final Map<String, dynamic> summary;
  @override
  State<CashierDialog> createState() => _CashierDialogState();
}

class _CashierDialogState extends State<CashierDialog> {
  final amount = TextEditingController();
  late String date = '${widget.summary['today']}';
  bool busy = false;
  String? error;

  num? get saved => (widget.summary['cashierDays'] as Map?)?[date] as num?;

  @override
  void initState() {
    super.initState();
    amount.text = saved == null ? '' : '$saved';
  }

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> pickDate() async {
    final today = DateTime.parse('${widget.summary['today']}');
    final picked = await showDatePicker(
        context: context,
        initialDate: DateTime.parse(date),
        firstDate: DateTime(2025),
        lastDate: today);
    if (picked == null || !mounted) return;
    setState(() {
      date = picked.toIso8601String().substring(0, 10);
      amount.text = saved == null ? '' : '$saved';
    });
  }

  Future<void> submit() async {
    final value = num.tryParse(amount.text.trim().replaceAll(',', ''));
    if (value == null || value < 0) {
      setState(() => error = 'Enter the total, numbers only.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.saveCashier(date, value);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is ApiException ? e.message : 'Could not save. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Cashier sales'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          OutlinedButton.icon(
              onPressed: busy ? null : pickDate,
              icon: const Icon(Icons.calendar_today),
              label: Text(date)),
          const SizedBox(height: 12),
          TextField(
              controller: amount,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: field('Total sales for this day')),
          const SizedBox(height: 10),
          Text(
              saved == null
                  ? 'Include all lunch sales. Leave out party trays, which are counted from their payments.'
                  : 'Already saved: ${peso(saved)}. A new amount replaces it. Include lunch, leave out party trays.',
              style: const TextStyle(fontSize: 12, color: muted)),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(error!, style: const TextStyle(color: Colors.red)),
            ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: busy ? null : () => Navigator.of(context).pop(false),
            child: const Text('Back')),
        TextButton(
            onPressed: busy ? null : submit,
            child: Text(busy ? 'Saving...' : 'Save')),
      ],
    );
  }
}
