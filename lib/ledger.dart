import 'package:flutter/material.dart';

import 'api.dart';
import 'outbox.dart';
import 'orders.dart' show peso, dateKey, dayLabel, todayKey;
import 'theme.dart';

/// Owner only: personal money in and out, kept apart from the business.
class LedgerScreen extends StatefulWidget {
  const LedgerScreen({super.key, required this.api});
  final Api api;
  @override
  State<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends State<LedgerScreen> {
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  Map<String, dynamic>? data;
  String? error;

  String get monthKey => dateKey(month).substring(0, 7);

  @override
  void initState() {
    super.initState();
    outbox.addListener(redraw);
    outbox.done.addListener(load);
    load();
  }

  void redraw() => setState(() {});

  @override
  void dispose() {
    outbox.removeListener(redraw);
    outbox.done.removeListener(load);
    super.dispose();
  }

  Future<void> load() async {
    final asked = monthKey;
    setState(() => error = null);
    try {
      if (data == null) {
        final old = await widget.api.saved('ledger:$asked');
        if (!mounted || asked != monthKey) return;
        if (old != null) setState(() => data = old);
      }
      final r = await widget.api.ledger(asked);
      if (mounted && asked == monthKey) setState(() => data = r);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  void move(int by) {
    month = DateTime(month.year, month.month + by);
    data = null;
    load();
  }

  Future<void> edit([Map<String, dynamic>? entry]) async {
    await showDialog<bool>(
        context: context,
        builder: (_) => _EntryDialog(api: widget.api, entry: entry));
  }

  Widget total(String label, num value) => Card(
        child: ListTile(
          title: Text(label),
          trailing: Text(peso(value),
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final kept = List<Map<String, dynamic>>.from(data?['items'] ?? []);
    final items = outbox.apply(kept,
        save: 'saveLedger', delete: 'deleteLedger', month: monthKey);
    num net(List<Map<String, dynamic>> list) => list.fold<num>(
        0,
        (s, e) =>
            s + (e['type'] == 'IN' ? 1 : -1) * (e['amount'] as num));
    num sum(String type) => items
        .where((e) => e['type'] == type)
        .fold<num>(0, (s, e) => s + (e['amount'] as num));
    return Scaffold(
      appBar: AppBar(title: const Text('Personal ledger')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: () => edit(),
          icon: const Icon(Icons.add),
          label: const Text('Add entry')),
      body: centered(ListView(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 88),
          children: [
            OutboxBar(api: widget.api),
            Row(children: [
              IconButton(
                  onPressed: () => move(-1),
                  icon: const Icon(Icons.chevron_left)),
              Expanded(
                  child: Text(monthKey,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.bold))),
              IconButton(
                  onPressed: monthKey == todayKey().substring(0, 7)
                      ? null
                      : () => move(1),
                  icon: const Icon(Icons.chevron_right)),
            ]),
            if (error != null)
              TextButton(onPressed: load, child: Text('$error\nTry again'))
            else if (data == null)
              const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()))
            else ...[
              total('Balance (all time)',
                  (data!['balance'] as num) + net(items) - net(kept)),
              total('Money in this month', sum('IN')),
              total('Money out this month', sum('OUT')),
              for (final e in items)
                Card(
                  child: ListTile(
                    leading: Icon(
                        e['type'] == 'IN'
                            ? Icons.south_west
                            : Icons.north_east,
                        color: e['type'] == 'IN' ? Colors.green : Colors.red),
                    title: Text('${e['item']}'),
                    subtitle: Text(dayLabel('${e['date']}')),
                    trailing: Text(peso(e['amount'])),
                    onTap: () => edit(e),
                  ),
                ),
            ],
          ])),
    );
  }
}

class _EntryDialog extends StatefulWidget {
  const _EntryDialog({required this.api, this.entry});
  final Api api;
  final Map<String, dynamic>? entry;
  @override
  State<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<_EntryDialog> {
  late final String id = widget.entry?['id'] as String? ??
      'G${DateTime.now().millisecondsSinceEpoch}';
  late final item =
      TextEditingController(text: '${widget.entry?['item'] ?? ''}');
  late final amount =
      TextEditingController(text: '${widget.entry?['amount'] ?? ''}');
  late String type = '${widget.entry?['type'] ?? 'OUT'}';
  late String date = '${widget.entry?['date'] ?? todayKey()}';
  String? error;

  @override
  void dispose() {
    item.dispose();
    amount.dispose();
    super.dispose();
  }

  void save() {
    final value = num.tryParse(amount.text.trim().replaceAll(',', ''));
    if (item.text.trim().isEmpty || value == null || value <= 0) {
      setState(() => error = 'Enter what it was for and the amount.');
      return;
    }
    outbox.add('Ledger ${item.text.trim()} ${peso(value)}', {
      'action': 'saveLedger',
      'id': id,
      'date': date,
      'type': type,
      'item': item.text.trim(),
      'amount': value,
    });
    Navigator.of(context).pop(true);
  }

  void remove() {
    outbox.add('Delete ledger entry ${widget.entry!['item']}',
        {'action': 'deleteLedger', 'id': id});
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.entry == null ? 'Add entry' : 'Edit entry'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'IN', label: Text('Money in')),
                ButtonSegment(value: 'OUT', label: Text('Money out')),
              ],
              selected: {type},
              onSelectionChanged: (v) => setState(() => type = v.first),
            ),
            const SizedBox(height: 12),
            TextField(controller: item, decoration: field('For what')),
            const SizedBox(height: 12),
            TextField(
                controller: amount,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: field('Amount')),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final now = DateTime.now();
                final d = await showDatePicker(
                    context: context,
                    initialDate: DateTime.parse(date),
                    firstDate: DateTime(now.year - 2),
                    lastDate: now);
                if (d != null) setState(() => date = dateKey(d));
              },
              icon: const Icon(Icons.calendar_today),
              label: Text(date),
            ),
            if (error != null)
              Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(error!,
                      style: const TextStyle(color: Colors.red))),
          ]),
        ),
        actions: [
          if (widget.entry != null)
            TextButton(
                onPressed: remove,
                child:
                    const Text('Delete', style: TextStyle(color: Colors.red))),
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Back')),
          TextButton(onPressed: save, child: const Text('Save')),
        ],
      );
}
