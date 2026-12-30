import 'dart:async';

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

bool toCook(Map<String, dynamic> o) =>
    o['stage'] == 'CONFIRMED' || o['stage'] == 'PREPARING';

/// The day's orders to cook, grouped by the time they are needed.
/// Earliest first; orders without a time come last.
List<(String, List<Map<String, dynamic>>)> byTime(
    List<Map<String, dynamic>> orders, String day) {
  final slots = <String, List<Map<String, dynamic>>>{};
  for (final o in orders) {
    if (o['date'] != day || !toCook(o)) continue;
    (slots['${o['time'] ?? ''}'] ??= []).add(o);
  }
  final times = slots.keys.toList()
    ..sort((a, b) => a.isEmpty || b.isEmpty
        ? (a.isEmpty ? 1 : 0) - (b.isEmpty ? 1 : 0)
        : a.compareTo(b));
  return [for (final t in times) (t, slots[t]!)];
}

/// Dishes still to cook on one day: confirmed or being prepared.
List<Dish> prepList(List<Map<String, dynamic>> orders, String day,
    {bool withTime = true}) {
  final dishes = <String, Dish>{};
  void add(String name, int qty, String who) {
    final clean = name.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return;
    final dish = dishes[clean.toLowerCase()] ??= Dish(clean);
    dish.qty += qty;
    dish.orders.add('$who × $qty');
  }

  for (final o in orders) {
    if (o['date'] != day || !toCook(o)) continue;
    final time = '${o['time'] ?? ''}';
    final who = time.isEmpty || !withTime
        ? '${o['name']}'
        : '${o['name']}, ${clockText(time)}';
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

/// The newest orders, so an open kitchen list keeps up with refreshes.
final liveOrders = ValueNotifier<List<Map<String, dynamic>>>(const []);

String timeText(DateTime t) =>
    '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}';

/// Minutes from now until a time today; below zero once it has passed.
int minutesLeft(String time, DateTime now) =>
    int.parse(time.substring(0, 2)) * 60 +
    int.parse(time.substring(3)) -
    (now.hour * 60 + now.minute);

String _span(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h hr' : '$h hr $m min';
}

Widget dueBadge(int left) {
  if (left < 0) {
    return badge('LATE ${_span(-left)}', Colors.red.shade700, Colors.white);
  }
  if (left == 0) return badge('DUE NOW', Colors.red.shade700, Colors.white);
  return badge('in ${_span(left)}',
      left <= 60 ? const Color(0xFFFFD9A8) : const Color(0xFFE6E2DF));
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
  bool timed = true;
  late final Timer clock;
  late List<Map<String, dynamic>> orders =
      liveOrders.value.isEmpty ? widget.orders : liveOrders.value;

  void update() => setState(() => orders = liveOrders.value);

  @override
  void initState() {
    super.initState();
    liveOrders.addListener(update);
    clock = Timer.periodic(
        const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    liveOrders.removeListener(update);
    clock.cancel();
    super.dispose();
  }

  Widget slotHeader(String time, int count, bool next, DateTime now) {
    final today = day == todayKey();
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
      child: Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(time.isEmpty ? 'No time set' : clockText(time),
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.bold, color: brown)),
            if (today && time.isNotEmpty) dueBadge(minutesLeft(time, now)),
            if (next) badge('NEXT', espresso, Colors.white),
            Text('$count order${count == 1 ? '' : 's'}',
                style: const TextStyle(color: muted)),
          ]),
    );
  }

  List<Widget> slots(DateTime now) {
    final out = <Widget>[];
    var marked = false;
    for (final (time, list) in byTime(orders, day)) {
      // The first time still ahead of us today
      final next = !marked &&
          day == todayKey() &&
          time.isNotEmpty &&
          minutesLeft(time, now) >= 0;
      if (next) marked = true;
      out.add(slotHeader(time, list.length, next, now));
      for (final d in prepList(list, day, withTime: false)) {
        out.add(dishCard(d, time));
      }
    }
    return out;
  }

  Widget dishCard(Dish d, [String slot = '']) => Card(
        child: ExpansionTile(
          key: ValueKey('$day|$slot|${d.name}'),
          shape: const Border(),
          title: Text(d.name,
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          trailing: Text('× ${d.qty}',
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.bold, color: brown)),
          children: [
            for (final who in d.orders)
              ListTile(dense: true, title: Text(who)),
          ],
        ),
      );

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
    final now = DateTime.now();
    final dishes = prepList(orders, day);
    final waiting = orders
        .where((o) => o['date'] == day && o['stage'] == 'PENDING')
        .length;
    final other = day != todayKey() && day != todayKey(1);
    return Scaffold(
      appBar: AppBar(title: const Text('Kitchen prep list')),
      body: centered(ListView(padding: const EdgeInsets.all(14), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text('Now ${clockText(timeText(now))}',
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        ),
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
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('By time')),
            ButtonSegment(value: false, label: Text('Whole day')),
          ],
          selected: {timed},
          onSelectionChanged: (v) => setState(() => timed = v.first),
        ),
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
        if (!timed)
          for (final d in dishes) dishCard(d)
        else
          ...slots(now),
      ])),
    );
  }
}
