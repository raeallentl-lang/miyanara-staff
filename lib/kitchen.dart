import 'package:flutter/material.dart';

import 'orders.dart';
import 'theme.dart';

class Dish {
  Dish(this.name);
  final String name;
  int qty = 0;
  final orders = <String>[]; // who it is for
}

/// Splits one order line into the dish and how many. Prices are dropped.
(String, int) readLine(String line) {
  final text = line
      .replaceAll(RegExp(r'\s*[-–—]?\s*₱\s?[\d,]+(\.\d+)?'), '')
      .trim();
  // "2 x Carbonara (XL)", written by the app
  var m = RegExp(r'^(\d+)\s*x\s+(.+)$', caseSensitive: false).firstMatch(text);
  if (m != null) return (m.group(2)!, int.parse(m.group(1)!));
  // "100 pcs shanghai" is one tray of that size
  m = RegExp(r'^(\d+)\s*(pcs?|pieces?)\b\.?\s*(.+)$', caseSensitive: false)
      .firstMatch(text);
  if (m != null) return ('${m.group(3)} (${m.group(1)} pcs)', 1);
  // "2 large carbonara" or "2 orders of menudo"
  m = RegExp(r'^(\d{1,2})\s+(?:orders?\s+(?:of\s+)?)?(.+)$',
          caseSensitive: false)
      .firstMatch(text);
  if (m != null) return (m.group(2)!, int.parse(m.group(1)!));
  return (text, 1);
}

/// Dishes still to cook on one day: confirmed or being prepared.
List<Dish> prepList(List<Map<String, dynamic>> orders, String day) {
  final dishes = <String, Dish>{};
  void add(String name, int qty, String who) {
    final clean = name.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return;
    final dish = dishes[clean.toLowerCase()] ??= Dish(clean);
    dish.qty += qty;
    dish.orders.add('$who × $qty');
  }

  for (final o in orders) {
    if (o['date'] != day ||
        (o['stage'] != 'CONFIRMED' && o['stage'] != 'PREPARING')) {
      continue;
    }
    final time = '${o['time'] ?? ''}';
    final who = time.isEmpty ? '${o['name']}' : '${o['name']}, $time';
    if (o['kind'] == 'party') {
      for (final line in '${o['items']}'.split('\n')) {
        final (name, qty) = readLine(line);
        add(name, qty, who);
      }
    } else {
      for (final i in o['items'] as List) {
        final note = '${i['note'] ?? ''}';
        add(note.isEmpty ? '${i['name']}' : '${i['name']} ($note)',
            (i['qty'] as num).toInt(), who);
      }
    }
  }
  return dishes.values.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

/// For everyone. It never shows prices.
class KitchenScreen extends StatefulWidget {
  const KitchenScreen({super.key, required this.orders});
  final List<Map<String, dynamic>> orders;
  @override
  State<KitchenScreen> createState() => _KitchenScreenState();
}

class _KitchenScreenState extends State<KitchenScreen> {
  String day = todayKey();

  Future<void> pick() async {
    final now = DateTime.now();
    final d = await showDatePicker(
        context: context,
        initialDate: now,
        firstDate: DateTime(now.year, now.month, now.day),
        lastDate: now.add(const Duration(days: 365)));
    if (d != null) setState(() => day = dateKey(d));
  }

  @override
  Widget build(BuildContext context) {
    final dishes = prepList(widget.orders, day);
    final waiting = widget.orders
        .where((o) => o['date'] == day && o['stage'] == 'PENDING')
        .length;
    final other = day != todayKey() && day != todayKey(1);
    return Scaffold(
      appBar: AppBar(title: const Text('Kitchen prep list')),
      body: centered(ListView(padding: const EdgeInsets.all(14), children: [
        Wrap(spacing: 8, children: [
          ChoiceChip(
              label: const Text('Today'),
              selected: day == todayKey(),
              onSelected: (_) => setState(() => day = todayKey())),
          ChoiceChip(
              label: const Text('Tomorrow'),
              selected: day == todayKey(1),
              onSelected: (_) => setState(() => day = todayKey(1))),
          ChoiceChip(
              label: Text(other ? dayLabel(day) : 'Pick a date'),
              selected: other,
              onSelected: (_) => pick()),
        ]),
        const SizedBox(height: 10),
        if (waiting > 0)
          Card(
            color: const Color(0xFFFFE8C2),
            child: ListTile(
              leading: const Icon(Icons.pending_actions),
              title: Text(
                  '$waiting order${waiting == 1 ? '' : 's'} still to confirm, not counted here'),
            ),
          ),
        if (dishes.isEmpty)
          const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('Nothing to cook for this day.'))),
        for (final d in dishes)
          Card(
            child: ExpansionTile(
              shape: const Border(),
              title: Text(d.name,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.bold)),
              trailing: Text('× ${d.qty}',
                  style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: brown)),
              children: [
                for (final who in d.orders)
                  ListTile(dense: true, title: Text(who)),
              ],
            ),
          ),
      ])),
    );
  }
}
