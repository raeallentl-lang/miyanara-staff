import 'package:flutter/material.dart';

import 'api.dart';
import 'customers.dart';
import 'orders.dart';
import 'theme.dart';

/// Owner only: money in, money out and best sellers for a date range.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, required this.api});
  final Api api;
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  static const ranges = ['Today', '7 days', 'This month', 'Last month'];
  String picked = 'This month';
  late String from;
  late String to;
  Map<String, dynamic>? data;
  List<Map<String, dynamic>> unpaid = [];
  String? error;
  bool updating = false;

  @override
  void initState() {
    super.initState();
    choose(picked);
  }

  void choose(String range) {
    final now = DateTime.now();
    picked = range;
    to = todayKey();
    if (range == 'Today') {
      from = to;
    } else if (range == '7 days') {
      from = todayKey(-6);
    } else if (range == 'This month') {
      from = dateKey(DateTime(now.year, now.month));
    } else {
      from = dateKey(DateTime(now.year, now.month - 1));
      to = dateKey(DateTime(now.year, now.month, 0));
    }
    load();
  }

  Future<void> custom() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
        context: context, firstDate: DateTime(now.year - 2), lastDate: now);
    if (r == null) return;
    picked = 'Custom';
    from = dateKey(r.start);
    to = dateKey(r.end);
    await load();
  }

  Future<void> load() async {
    final asked = '$from $to';
    setState(() {
      data = null;
      error = null;
      updating = true;
    });
    void show(Map<String, dynamic> r, Map<String, dynamic> d) {
      data = r;
      unpaid = allOrders(d).where((o) => owing(o) > 0).toList()..sort(byNeeded);
    }

    try {
      // The last figures for these dates show first
      final old = await widget.api.saved('report:$from:$to');
      final oldOrders = await widget.api.cachedOrders();
      if (!mounted || asked != '$from $to') return;
      if (old != null && oldOrders != null) {
        setState(() => show(old, oldOrders));
      }
      final r = await widget.api.report(from, to);
      final d = await widget.api.orders();
      // A slower reply for an earlier choice is ignored
      if (!mounted || asked != '$from $to') return;
      setState(() {
        updating = false;
        show(r, d);
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          updating = false;
          error = '$e';
        });
      }
    }
  }

  Widget line(String label, num value, {bool big = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(label)),
          Text(peso(value),
              style: TextStyle(
                  fontSize: big ? 20 : 15, fontWeight: FontWeight.bold)),
        ]),
      );

  Widget box(List<Widget> children) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: children)));

  List<Widget> results() {
    final d = data!;
    final income = d['income'] as Map<String, dynamic>;
    // Lunch sales are part of the cashier total
    final total =
        (income['party'] as num) + (income['cashier'] as num);
    final spent = d['spent'] as num;
    final days = List<Map<String, dynamic>>.from(d['days']);
    final best = List<Map<String, dynamic>>.from(d['best']);
    return [
      box([
        line('Party tray payments', income['party']),
        line('Cashier sales (with lunch)', income['cashier']),
        const Divider(),
        line('Total income', total),
        line('Expenses', spent),
        line('Income less expenses', total - spent, big: true),
      ]),
      if (days.isNotEmpty) heading('By day'),
      for (final x in days)
        Card(
          child: ListTile(
            title: Text(dayLabel('${x['date']}')),
            subtitle: Text(
                'In ${peso(x['income'])}  •  Out ${peso(x['spent'])}'),
            trailing: Text(peso((x['income'] as num) - (x['spent'] as num))),
          ),
        ),
      if (best.isNotEmpty) heading('Most ordered dishes'),
      if (best.isNotEmpty)
        box([
          for (final b in best)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Expanded(child: Text('${b['name']}')),
                Text('${b['qty']}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ]),
            ),
        ]),
      if (unpaid.isNotEmpty) heading('Unpaid orders now (${unpaid.length})'),
      for (final o in unpaid)
        OrderCard(
            order: o,
            onTap: () => openOrder(context, widget.api, o, true, load)),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Reports')),
        body: centered(ListView(padding: const EdgeInsets.all(14), children: [
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final r in ranges)
              ChoiceChip(
                  label: Text(r),
                  selected: picked == r,
                  onSelected: (_) => choose(r)),
            ChoiceChip(
                label: const Text('Pick dates'),
                selected: picked == 'Custom',
                onSelected: (_) => custom()),
          ]),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('$from  to  $to',
                style: const TextStyle(color: muted)),
          ),
          if (updating && data != null) const LinearProgressIndicator(),
          if (error != null)
            TextButton(onPressed: load, child: Text('$error\nTry again'))
          else if (data == null)
            const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()))
          else
            ...results(),
        ])),
      );
}
