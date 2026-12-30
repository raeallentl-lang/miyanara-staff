import 'package:flutter/material.dart';

import 'api.dart';
import 'orders.dart';
import 'outbox.dart';
import 'theme.dart';

/// Owner only: records an order that did not come through Messenger.
class NewOrderScreen extends StatefulWidget {
  const NewOrderScreen({super.key, required this.api, this.draft});
  final Api api;

  /// An order that could not be saved, to fix and send again.
  final Map<String, dynamic>? draft;
  @override
  State<NewOrderScreen> createState() => _NewOrderScreenState();
}

class _NewOrderScreenState extends State<NewOrderScreen> {
  // One ID per form, so sending twice saves only one order
  final requestId = '${DateTime.now().microsecondsSinceEpoch}';
  final name = TextEditingController();
  final contact = TextEditingController();
  final address = TextEditingController();
  final fee = TextEditingController();
  final money = TextEditingController();

  Map<String, dynamic>? options;
  final qty = <String, int>{};
  String type = 'lunch';
  String search = '';
  DateTime? date;
  TimeOfDay? time;
  String? error;

  bool get isParty => type == 'party';

  @override
  void initState() {
    super.initState();
    restore();
    load();
  }

  void restore() {
    final d = widget.draft;
    if (d == null) return;
    type = d['type'];
    name.text = d['name'];
    contact.text = d['contact'];
    address.text = d['address'];
    fee.text = '${d['deliveryFee']}';
    money.text = '${d[isParty ? 'downpayment' : 'paid']}';
    date = DateTime.tryParse('${d['_date']}');
    final t = '${d['_time']}'.split(':');
    if (t.length == 2) {
      time = TimeOfDay(hour: int.parse(t[0]), minute: int.parse(t[1]));
    }
    for (final i in d['items'] as List) {
      qty['${i['key']}'] = (i['qty'] as num).toInt();
    }
  }

  @override
  void dispose() {
    for (final c in [name, contact, address, fee, money]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    setState(() => error = null);
    try {
      // The last list shows at once, then the newest one takes its place
      final old = await widget.api.saved('orderOptions');
      if (mounted && old != null) setState(() => options = old);
      final r = await widget.api.orderOptions();
      if (mounted) setState(() => options = r);
    } catch (e) {
      if (mounted && options == null) setState(() => error = '$e');
    }
  }

  List<Map<String, dynamic>> get choices =>
      List<Map<String, dynamic>>.from(options?[type] ?? []);

  num get food => choices.fold<num>(
      0, (sum, c) => sum + (c['price'] as num) * (qty[c['key']] ?? 0));

  num amount(TextEditingController c) =>
      num.tryParse(c.text.trim().isEmpty ? '0' : c.text.trim()) ?? -1;

  String get schedule {
    if (date == null || time == null) return '';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${months[date!.month - 1]} ${date!.day}, ${date!.year} ${time!.format(context)}';
  }

  Future<void> save() async {
    final items = [
      for (final c in choices)
        if ((qty[c['key']] ?? 0) > 0)
          {
            'key': c['key'],
            'name': c['name'],
            'price': c['price'],
            'qty': qty[c['key']],
          }
    ];
    if (name.text.trim().isEmpty || schedule.isEmpty || items.isEmpty) {
      setState(
          () => error = 'Add the name, date, time and at least one item.');
      return;
    }
    if (amount(fee) < 0 || amount(money) < 0) {
      setState(() => error = 'Check the amounts.');
      return;
    }
    outbox.add('Order for ${name.text.trim()}', {
      'action': 'saveOrder',
      'requestId': requestId,
      'type': type,
      'name': name.text.trim(),
      'contact': contact.text.trim(),
      'address': address.text.trim(),
      'schedule': schedule,
      'items': items,
      'deliveryFee': amount(fee),
      if (isParty) 'downpayment': amount(money) else 'paid': amount(money),
      // Only used to fill the form again if saving fails
      '_date': dateKey(date!),
      '_time': '${time!.hour}:${time!.minute}',
    });
    Navigator.of(context).pop(true);
  }

  Widget input(TextEditingController c, String label,
          {TextInputType? keyboard}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          keyboardType: keyboard,
          onChanged: (_) => setState(() {}),
          decoration: field(label),
        ),
      );

  Widget choice(Map<String, dynamic> c) {
    final key = c['key'] as String;
    final count = qty[key] ?? 0;
    final detail = [
      if ('${c['detail']}'.isNotEmpty) '${c['detail']}',
      peso(c['price']),
      if (c['available'] != true) 'off today',
    ].join('  •  ');
    return Card(
      child: ListTile(
        title: Text('${c['name']}'),
        subtitle: Text(detail, style: const TextStyle(color: muted)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (count > 0) ...[
            IconButton(
                onPressed: () => setState(() => qty[key] = count - 1),
                icon: const Icon(Icons.remove_circle_outline)),
            Text('$count',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
          ],
          IconButton(
              onPressed: () => setState(() => qty[key] = count + 1),
              icon: const Icon(Icons.add_circle, color: brown)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Chosen items stay visible while searching
    final shown = choices
        .where((c) =>
            (qty[c['key']] ?? 0) > 0 ||
            '${c['name']} ${c['detail']}'
                .toLowerCase()
                .contains(search.toLowerCase()))
        .toList();
    const number = TextInputType.numberWithOptions(decimal: true);
    return Scaffold(
      appBar: AppBar(title: const Text('New order')),
      bottomNavigationBar: options == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(error!,
                          style: const TextStyle(color: Colors.red)),
                    ),
                  FilledButton.icon(
                    onPressed: save,
                    icon: const Icon(Icons.save),
                    label: Text(
                        'Save order  •  ${peso(food + (amount(fee) < 0 ? 0 : amount(fee)))}'),
                  ),
                ]),
              ),
            ),
      body: options == null
          ? Center(
              child: error == null
                  ? const CircularProgressIndicator()
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(error!, textAlign: TextAlign.center),
                      TextButton(
                          onPressed: load, child: const Text('Try again')),
                    ]))
          : centered(ListView(padding: const EdgeInsets.all(14), children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'lunch', label: Text('Daily Lunch')),
                  ButtonSegment(value: 'party', label: Text('Party Tray')),
                ],
                selected: {type},
                onSelectionChanged: (v) => setState(() {
                  type = v.first;
                  qty.clear();
                  money.clear();
                }),
              ),
              const SizedBox(height: 14),
              input(name, 'Customer name'),
              input(contact, 'Contact number', keyboard: TextInputType.phone),
              input(address, 'Address (leave empty for pickup)'),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final now = DateTime.now();
                      final d = await showDatePicker(
                          context: context,
                          initialDate: date ?? now,
                          firstDate: DateTime(now.year, now.month, now.day),
                          lastDate: now.add(const Duration(days: 365)));
                      if (d != null) setState(() => date = d);
                    },
                    icon: const Icon(Icons.calendar_today),
                    label: Text(date == null
                        ? 'Date'
                        : '${date!.month}/${date!.day}/${date!.year}'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final t = await showTimePicker(
                          context: context,
                          initialTime:
                              time ?? const TimeOfDay(hour: 12, minute: 0));
                      if (t != null) setState(() => time = t);
                    },
                    icon: const Icon(Icons.schedule),
                    label: Text(time == null ? 'Time' : time!.format(context)),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              input(fee, 'Delivery fee', keyboard: number),
              input(money, isParty ? 'Downpayment required' : 'Amount paid',
                  keyboard: number),
              const SizedBox(height: 6),
              TextField(
                onChanged: (v) => setState(() => search = v),
                decoration: field('Search dishes', Icons.search),
              ),
              const SizedBox(height: 10),
              for (final c in shown) choice(c),
            ])),
    );
  }
}
