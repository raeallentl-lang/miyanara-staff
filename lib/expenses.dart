import 'package:flutter/material.dart';

import 'api.dart';
import 'outbox.dart';
import 'orders.dart' show peso, dateKey, dayLabel, todayKey;
import 'theme.dart';

const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December'
];

/// Owner only: purchases made before selling, one month at a time.
class ExpensesTab extends StatefulWidget {
  const ExpensesTab(
      {super.key,
      required this.api,
      required this.stamp,
      required this.onChanged});
  final Api api;

  /// The Home totals. When they change, the list is loaded again.
  final String stamp;
  final Future<void> Function() onChanged;
  @override
  State<ExpensesTab> createState() => _ExpensesTabState();
}

class _ExpensesTabState extends State<ExpensesTab> {
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  List<Map<String, dynamic>>? items;
  List<String> names = [];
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

  @override
  void didUpdateWidget(ExpensesTab old) {
    super.didUpdateWidget(old);
    if (old.stamp != widget.stamp) load();
  }

  Future<void> load() async {
    final asked = monthKey;
    setState(() => error = null);
    try {
      if (items == null) {
        final old = await widget.api.saved('expenses:$asked');
        if (!mounted || asked != monthKey) return;
        if (old != null) {
          setState(() {
            items = List<Map<String, dynamic>>.from(old['items']);
            names = List<String>.from(old['names']);
          });
        }
      }
      final r = await widget.api.expenses(asked);
      if (!mounted || asked != monthKey) return;
      setState(() {
        items = List<Map<String, dynamic>>.from(r['items']);
        names = List<String>.from(r['names']);
      });
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  void move(int by) {
    setState(() {
      month = DateTime(month.year, month.month + by);
      items = null;
    });
    load();
  }

  Future<void> edit([Map<String, dynamic>? entry]) async {
    await showDialog<bool>(
        context: context,
        builder: (_) =>
            ExpenseDialog(api: widget.api, entry: entry, names: names));
  }

  @override
  Widget build(BuildContext context) {
    final list = items == null
        ? null
        : outbox.apply(items!,
            save: 'saveExpense', delete: 'deleteExpense', month: monthKey);
    final total =
        (list ?? []).fold<num>(0, (sum, e) => sum + (e['amount'] as num));
    final rows = list ?? const <Map<String, dynamic>>[];
    final current = monthKey == todayKey().substring(0, 7);
    final spentToday = rows
        .where((e) => e['date'] == todayKey())
        .fold<num>(0, (sum, e) => sum + (e['amount'] as num));
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'expense',
        onPressed: () => edit(),
        icon: const Icon(Icons.add),
        label: const Text('Add expense'),
      ),
      body: centered(RefreshIndicator(
        onRefresh: load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 88),
          children: [
            Row(children: [
              IconButton(
                  onPressed: () => move(-1),
                  icon: const Icon(Icons.chevron_left)),
              Expanded(
                child: Text('${_monthNames[month.month - 1]} ${month.year}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold)),
              ),
              IconButton(
                  onPressed: current ? null : () => move(1),
                  icon: const Icon(Icons.chevron_right)),
            ]),
            if (current)
              Card(
                child: ListTile(
                  title: const Text('Total spent today'),
                  trailing: Text(list == null ? '...' : peso(spentToday),
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                ),
              ),
            Card(
              child: ListTile(
                title: const Text('Total spent this month'),
                trailing: Text(list == null ? '...' : peso(total),
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.bold)),
              ),
            ),
            if (error != null)
              Column(children: [
                Text(error!, textAlign: TextAlign.center),
                TextButton(onPressed: load, child: const Text('Try again')),
              ])
            else if (list == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: Text('No expenses recorded this month.')),
              ),
            for (var i = 0; i < rows.length; i++) ...[
              if (i == 0 || rows[i]['date'] != rows[i - 1]['date'])
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
                  child: Text(dayLabel('${rows[i]['date']}'),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, color: brown)),
                ),
              Card(
                child: ListTile(
                  title: Text('${rows[i]['item']}'),
                  trailing: Text(peso(rows[i]['amount']),
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.bold)),
                  onTap: () => edit(rows[i]),
                ),
              ),
            ],
          ],
        ),
      )),
    );
  }
}

/// Add a new purchase, or edit and delete an existing one.
class ExpenseDialog extends StatefulWidget {
  const ExpenseDialog(
      {super.key, required this.api, this.entry, this.names = const []});
  final Api api;
  final Map<String, dynamic>? entry;
  final List<String> names;
  @override
  State<ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends State<ExpenseDialog> {
  // One ID per form, so sending twice saves only one entry
  late final String id = widget.entry?['id'] as String? ??
      'E${DateTime.now().millisecondsSinceEpoch}';
  late final item =
      TextEditingController(text: '${widget.entry?['item'] ?? ''}');
  late final amount =
      TextEditingController(text: '${widget.entry?['amount'] ?? ''}');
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
      setState(() => error = 'Enter the item and the amount.');
      return;
    }
    outbox.add('Expense ${item.text.trim()} ${peso(value)}', {
      'action': 'saveExpense',
      'id': id,
      'date': date,
      'item': item.text.trim(),
      'amount': value,
    });
    Navigator.of(context).pop(true);
  }

  Future<void> remove() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this expense?'),
        content: Text('${widget.entry!['item']}  ${peso(widget.entry!['amount'])}'),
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
    if (sure != true || !mounted) return;
    outbox.add('Delete expense ${widget.entry!['item']}',
        {'action': 'deleteExpense', 'id': id});
    Navigator.of(context).pop(true);
  }

  Future<void> pickDate() async {
    final now = DateTime.now();
    final first = DateTime(now.year - 3);
    var initial = DateTime.tryParse(date) ?? now;
    if (initial.isBefore(first) || initial.isAfter(now)) initial = now;
    final d = await showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: first,
        lastDate: now);
    if (d != null && mounted) setState(() => date = dateKey(d));
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.entry != null;
    final suggestions = widget.names.isEmpty
        ? const ['Raw meat', 'Grocery', 'Egg', 'Vegetables']
        : widget.names;
    return AlertDialog(
      title: Text(editing ? 'Edit expense' : 'Add expense'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: item,
              textCapitalization: TextCapitalization.sentences,
              decoration: field('What did you buy?')),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final n in suggestions)
              ActionChip(
                  label: Text(n),
                  onPressed: () => setState(() => item.text = n)),
          ]),
          const SizedBox(height: 12),
          TextField(
              controller: amount,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: field('Total price (₱)')),
          const SizedBox(height: 8),
          TextButton.icon(
              onPressed: pickDate,
              icon: const Icon(Icons.calendar_today),
              label: Text('Bought: ${dayLabel(date)}')),
          if (error != null)
            Text(error!, style: const TextStyle(color: Colors.red)),
        ]),
      ),
      actions: [
        if (editing)
          TextButton(
              onPressed: remove,
              child: const Text('Delete', style: TextStyle(color: Colors.red))),
        TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Back')),
        TextButton(onPressed: save, child: const Text('Save')),
      ],
    );
  }
}
