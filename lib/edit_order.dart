import 'package:flutter/material.dart';

import 'api.dart';
import 'orders.dart' show peso;
import 'theme.dart';

/// Owner only: add or remove items on a party tray order.
class EditOrderScreen extends StatefulWidget {
  const EditOrderScreen({super.key, required this.api, required this.order});
  final Api api;
  final Map<String, dynamic> order;
  @override
  State<EditOrderScreen> createState() => _EditOrderScreenState();
}

class _EditOrderScreenState extends State<EditOrderScreen> {
  Map<String, dynamic> get o => widget.order;
  bool get confirmed => o['stage'] != 'PENDING';
  // Confirmed now, or confirmed before and waiting to be confirmed again
  bool get hasAmounts => confirmed || o['edited'] == true;

  late final contact = TextEditingController(text: '${o['contact'] ?? ''}');
  late final address = TextEditingController(text: '${o['address'] ?? ''}');
  late final food = TextEditingController(text: plain(o['total']));
  late final fee = TextEditingController(text: plain(o['deliveryFee']));
  late final down = TextEditingController(text: plain(o['downpayment']));

  late final List<String> keep =
      '${o['items']}'.split('\n').where((l) => l.trim().isNotEmpty).toList();
  List<Map<String, dynamic>>? choices;
  final qty = <String, int>{};
  String search = '';
  bool busy = false;
  String? error;

  static String plain(dynamic v) => '${v ?? 0}'.replaceAll(RegExp(r'\.0$'), '');

  /// The price at the end of a line such as "100 pcs shanghai - ₱750".
  static num linePrice(String line) {
    final m = RegExp(r'₱\s?([\d,]+(\.\d+)?)\s*$').firstMatch(line);
    return m == null ? 0 : num.parse(m.group(1)!.replaceAll(',', ''));
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    for (final c in [contact, address, food, fee, down]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    setState(() => error = null);
    try {
      final r = await widget.api.orderOptions();
      if (mounted) {
        setState(() {
          choices = List<Map<String, dynamic>>.from(r['party']);
          qty.clear();
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  /// Moves the food total by the price of what was added or removed.
  void adjust(num change) {
    final next = (num.tryParse(food.text.trim()) ?? 0) + change;
    food.text = plain(next < 0 ? 0 : next);
  }

  void add(Map<String, dynamic> c, int step) => setState(() {
        final key = c['key'] as String;
        qty[key] = (qty[key] ?? 0) + step;
        adjust((c['price'] as num) * step);
      });

  Future<void> save() async {
    final foodValue = num.tryParse(food.text.trim()) ?? 0;
    final feeValue = num.tryParse(fee.text.trim()) ?? -1;
    final downValue = num.tryParse(down.text.trim()) ?? -1;
    final added = [
      for (final c in choices!)
        if ((qty[c['key']] ?? 0) > 0)
          {
            'key': c['key'],
            'name': c['name'],
            'price': c['price'],
            'qty': qty[c['key']],
          }
    ];
    if (keep.isEmpty && added.isEmpty) {
      setState(() => error = 'The order needs at least one item.');
      return;
    }
    if (foodValue <= 0 || feeValue < 0 || downValue < 0) {
      setState(() => error = 'Check the amounts.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.editOrder(o, {
        'keep': keep,
        'added': added,
        'contact': contact.text.trim(),
        'address': address.text.trim(),
        'foodTotal': foodValue,
        'deliveryFee': feeValue,
        'downpayment': downValue,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Order saved. If items or amounts changed, confirm it again.')));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is ApiException
              ? e.message
              : 'No reply from the server. Refresh Orders before trying again.';
        });
      }
    }
  }

  Widget input(TextEditingController c, String label,
          {TextInputType? keyboard}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
            controller: c, keyboardType: keyboard, decoration: field(label)),
      );

  Widget choice(Map<String, dynamic> c) {
    final count = qty[c['key']] ?? 0;
    final detail = [
      if ('${c['detail']}'.isNotEmpty) '${c['detail']}',
      peso(c['price']),
    ].join('  •  ');
    return Card(
      child: ListTile(
        title: Text('${c['name']}'),
        subtitle: Text(detail, style: const TextStyle(color: muted)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (count > 0) ...[
            IconButton(
                onPressed: () => add(c, -1),
                icon: const Icon(Icons.remove_circle_outline)),
            Text('$count',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
          ],
          IconButton(
              onPressed: () => add(c, 1),
              icon: const Icon(Icons.add_circle, color: brown)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const number = TextInputType.numberWithOptions(decimal: true);
    // Dishes appear when searched; chosen ones stay on screen
    final shown = (choices ?? [])
        .where((c) =>
            (qty[c['key']] ?? 0) > 0 ||
            '${c['name']} ${c['detail']}'
                .toLowerCase()
                .contains(search.toLowerCase()))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Edit order')),
      bottomNavigationBar: choices == null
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
                    onPressed: busy ? null : save,
                    icon: const Icon(Icons.save),
                    label: Text(busy ? 'Saving...' : 'Save changes'),
                  ),
                ]),
              ),
            ),
      body: choices == null
          ? Center(
              child: error == null
                  ? const CircularProgressIndicator()
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(error!, textAlign: TextAlign.center),
                      TextButton(
                          onPressed: load, child: const Text('Try again')),
                    ]))
          : centered(ListView(padding: const EdgeInsets.all(14), children: [
              const Text('Current items',
                  style:
                      TextStyle(fontWeight: FontWeight.bold, color: brown)),
              for (var i = 0; i < keep.length; i++)
                Card(
                  child: ListTile(
                    title: Text(keep[i]),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline,
                          color: Colors.red),
                      onPressed: () => setState(() {
                        adjust(-linePrice(keep[i]));
                        keep.removeAt(i);
                      }),
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              TextField(
                onChanged: (v) => setState(() => search = v),
                decoration: field('Add a dish: search here', Icons.search),
              ),
              const SizedBox(height: 8),
              for (final c in shown) choice(c),
              const SizedBox(height: 14),
              input(food, 'Food total', keyboard: number),
              if (hasAmounts) ...[
                input(fee, 'Delivery fee', keyboard: number),
                input(down, 'Downpayment required', keyboard: number),
              ],
              input(contact, 'Contact number', keyboard: TextInputType.phone),
              input(address, 'Address'),
            ])),
    );
  }
}
