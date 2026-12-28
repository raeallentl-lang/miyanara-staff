import 'package:flutter/material.dart';

import 'api.dart';
import 'orders.dart';
import 'theme.dart';

/// Food total plus delivery fee, less what was paid. Owner data only.
/// Lunch orders already carry their balance from the sheet.
num balanceOf(Map<String, dynamic> o) => o['kind'] == 'lunch'
    ? ((o['balance'] as num?) ?? 0)
    :
    ((o['total'] as num?) ?? 0) +
    ((o['deliveryFee'] as num?) ?? 0) -
    ((o['paid'] as num?) ?? 0);

/// Owner only: the payments received for one order.
class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({super.key, required this.api, required this.order});
  final Api api;
  final Map<String, dynamic> order;
  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  List<Map<String, dynamic>>? items;
  bool busy = false;
  bool changed = false;
  String? error;
  // Lunch only: what the sheet says was received, including money typed there
  num? sheetPaid;

  num get total =>
      ((widget.order['total'] as num?) ?? 0) +
      ((widget.order['deliveryFee'] as num?) ?? 0);
  num get paid =>
      sheetPaid ??
      (items ?? []).fold<num>(0, (sum, p) => sum + (p['amount'] as num));

  @override
  void initState() {
    super.initState();
    run(() => widget.api.payments(widget.order));
  }

  /// Every call returns the fresh list of payments.
  Future<void> run(Future<Map<String, dynamic>> Function() call,
      {bool writes = false}) async {
    setState(() {
      busy = true;
      error = null;
      if (writes) changed = true;
    });
    try {
      final r = await call();
      if (mounted) {
        setState(() {
          items = List<Map<String, dynamic>>.from(r['items']);
          sheetPaid = r['paid'] as num?;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = e is ApiException
            ? e.message
            : 'No reply from the server. Go back and check again.');
      }
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> record() async {
    final left = total - paid;
    final entry = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (_) => _PaymentDialog(suggested: left > 0 ? left : 0));
    if (entry == null) return;
    await run(() => widget.api.savePayment(widget.order, entry), writes: true);
  }

  Future<void> remove(Map<String, dynamic> p) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this payment?'),
        content: Text('${peso(p['amount'])}  •  ${p['method']}'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('No')),
          TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Yes, delete')),
        ],
      ),
    );
    if (sure == true) {
      await run(() => widget.api.deletePayment(widget.order, '${p['id']}'),
          writes: true);
    }
  }

  Widget line(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(label)),
          Text(value,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final left = total - paid;
    final down = (widget.order['downpayment'] as num?) ?? 0;
    return PopScope<bool>(
      canPop: false,
      // Tell the order screen to reload if anything was recorded or deleted
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy) Navigator.of(context).pop(changed);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Payments')),
        bottomNavigationBar: items == null ||
                widget.order['stage'] == 'CANCELLED'
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: FilledButton.icon(
                    onPressed: busy ? null : record,
                    icon: const Icon(Icons.add),
                    label: const Text('Record payment'),
                  ),
                ),
              ),
        body: centered(ListView(padding: const EdgeInsets.all(14), children: [
          if (busy) const LinearProgressIndicator(),
          if (error != null) ...[
            Text(error!, style: const TextStyle(color: Colors.red)),
            TextButton(
                onPressed: busy
                    ? null
                    : () => run(() => widget.api.payments(widget.order)),
                child: const Text('Try again')),
          ],
          if (items != null) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  line('Order total', peso(total)),
                  line('Paid', peso(paid)),
                  line(left < 0 ? 'Overpaid' : 'Balance', peso(left.abs())),
                  if (down > paid)
                    line('Downpayment still needed', peso(down - paid)),
                ]),
              ),
            ),
            if (items!.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('No payments recorded yet.')),
              ),
            for (final p in items!)
              Card(
                child: ListTile(
                  title: Text('${peso(p['amount'])}  •  ${p['method']}'),
                  subtitle: Text([
                    dayLabel('${p['date']}'),
                    if ('${p['note']}'.isNotEmpty) '${p['note']}',
                  ].join('  •  ')),
                  trailing: IconButton(
                      onPressed: busy ? null : () => remove(p),
                      icon: const Icon(Icons.delete_outline,
                          color: Colors.red)),
                ),
              ),
          ],
        ])),
      ),
    );
  }
}

class _PaymentDialog extends StatefulWidget {
  const _PaymentDialog({required this.suggested});
  final num suggested;
  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  // One ID per form, so a double tap cannot record the money twice
  final id = 'M${DateTime.now().microsecondsSinceEpoch}';
  late final amount = TextEditingController(
      text: widget.suggested > 0
          ? widget.suggested.toStringAsFixed(2)
          : '');
  final note = TextEditingController();
  String? method;
  DateTime date = DateTime.now();
  String? error;

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  void save() {
    final value = num.tryParse(amount.text.trim().replaceAll(',', ''));
    if (value == null || value <= 0 || method == null) {
      setState(() => error = 'Enter the amount and pick how they paid.');
      return;
    }
    Navigator.of(context).pop(<String, dynamic>{
      'paymentId': id,
      'date': dateKey(date),
      'amount': value,
      'method': method,
      'note': note.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Record payment'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: amount,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: field('Amount received')),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final m in const ['Cash', 'GCash', 'Bank transfer', 'Other'])
                ChoiceChip(
                    label: Text(m),
                    selected: method == m,
                    onSelected: (_) => setState(() => method = m)),
            ]),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final now = DateTime.now();
                final d = await showDatePicker(
                    context: context,
                    initialDate: date,
                    firstDate: DateTime(now.year - 1),
                    lastDate: now);
                if (d != null) setState(() => date = d);
              },
              icon: const Icon(Icons.calendar_today),
              label: Text('Paid on ${date.month}/${date.day}/${date.year}'),
            ),
            const SizedBox(height: 12),
            TextField(
                controller: note,
                decoration: field('Note or reference number (optional)')),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child:
                    Text(error!, style: const TextStyle(color: Colors.red)),
              ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Back')),
          TextButton(onPressed: save, child: const Text('Save')),
        ],
      );
}
