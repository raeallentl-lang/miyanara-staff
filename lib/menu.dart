import 'package:flutter/material.dart';

import 'api.dart';
import 'orders.dart' show peso;
import 'theme.dart';

/// Turn dishes on or off, change prices, then confirm today's menu.
class MenuTab extends StatefulWidget {
  const MenuTab({super.key, required this.api, required this.onSignedOut});
  final Api api;
  final VoidCallback onSignedOut;
  @override
  State<MenuTab> createState() => _MenuTabState();
}

class _MenuTabState extends State<MenuTab> {
  Map<String, dynamic>? menu;
  final ticks = <int, bool>{};
  final prices = <int, num>{};
  final halves = <int, num>{};
  bool busy = false;
  String? error;
  String search = '';
  String filter = 'All';

  @override
  void initState() {
    super.initState();
    start();
  }

  /// Shows the last menu at once. Switches stay off until the new one arrives.
  Future<void> start() async {
    setState(() => busy = true);
    final old = await widget.api.saved('menu');
    if (!mounted) return;
    if (old != null) setState(() => menu = old);
    await run(widget.api.menu);
  }

  Future<void> run(Future<Map<String, dynamic>> Function() request,
      [String? done]) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await request();
      if (!mounted) return;
      setState(() {
        menu = result;
        ticks.clear();
        prices.clear();
        halves.clear();
        busy = false;
      });
      if (done != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(done)));
      }
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.signedOut) {
        widget.onSignedOut();
        return;
      }
      setState(() {
        busy = false;
        error = e is ApiException ? e.message : 'Could not reach the server.';
      });
    }
  }

  List<Map<String, dynamic>> get items =>
      List<Map<String, dynamic>>.from(menu!['items']);

  bool isOn(Map<String, dynamic> i) => ticks[i['row']] ?? i['on'] == true;
  num priceOf(Map<String, dynamic> i) => prices[i['row']] ?? i['price'] as num;
  num halfOf(Map<String, dynamic> i) =>
      halves[i['row']] ?? i['halfPrice'] as num;

  /// Only what differs from the sheet.
  List<Map<String, dynamic>> changes() {
    final out = <Map<String, dynamic>>[];
    for (final i in items) {
      final change = <String, dynamic>{
        if (isOn(i) != (i['on'] == true)) 'on': isOn(i),
        if (priceOf(i) != i['price']) 'price': priceOf(i),
        if (halfOf(i) != i['halfPrice']) 'halfPrice': halfOf(i),
      };
      if (change.isNotEmpty) {
        out.add({'row': i['row'], 'name': i['name'], ...change});
      }
    }
    return out;
  }

  Future<bool> ask(String title, Widget content, String action) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: content,
        actions: [
          TextButton(
              onPressed: () => Navigator.of(c).pop(false),
              child: const Text('Back')),
          TextButton(
              onPressed: () => Navigator.of(c).pop(true), child: Text(action)),
        ],
      ),
    );
    return yes == true;
  }

  Future<void> editPrice(Map<String, dynamic> item) async {
    final hasHalf = menu!['hasHalf'] == true;
    var price = peso(priceOf(item)).substring(1).replaceAll(',', '');
    var half = halfOf(item) == 0 ? '' : '${halfOf(item)}';
    Widget box(String label, String start, ValueChanged<String> onChanged) =>
        TextFormField(
          initialValue: start,
          onChanged: onChanged,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: field(label),
        );
    final ok = await ask(
        '${item['name']}',
        Column(mainAxisSize: MainAxisSize.min, children: [
          box('Price', price, (v) => price = v),
          if (hasHalf) ...[
            const SizedBox(height: 12),
            box('Half price (blank if none)', half, (v) => half = v),
          ],
        ]),
        'Apply');
    if (!ok || !mounted) return;
    final p = num.tryParse(price.trim());
    final h = half.trim().isEmpty ? 0 : num.tryParse(half.trim());
    if (p == null || p <= 0 || h == null || h < 0) {
      setState(() => error = 'Check the price you typed.');
      return;
    }
    setState(() {
      error = null;
      prices[item['row'] as int] = p;
      halves[item['row'] as int] = h;
    });
  }

  Future<void> save(bool confirm) async {
    if (confirm) {
      final on = items.where(isOn).toList();
      final ok = await ask(
          "Confirm today's menu?",
          SingleChildScrollView(
              child: Text(on.isEmpty
                  ? 'No dishes are turned on.'
                  : on
                      .map((i) => '• ${i['name']}  ${peso(priceOf(i))}')
                      .join('\n'))),
          'Confirm');
      if (!ok || !mounted) return;
    }
    await run(() => widget.api.saveMenu(changes(), confirm),
        confirm ? 'Menu confirmed.' : 'Changes saved.');
  }

  Future<void> reload() async {
    if (changes().isNotEmpty) {
      final ok = await ask('Discard your changes?',
          const Text('Unsaved changes will be lost.'), 'Discard');
      if (!ok || !mounted) return;
    }
    await run(widget.api.menu);
  }

  Widget header(int available, int total) {
    final live = '${menu!['status']}'.trim().toUpperCase() == 'CONFIRMED';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [espresso, brown]),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(children: [
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(live ? 'Menu is confirmed' : 'Menu not yet confirmed',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('$available of $total dishes available',
                style: const TextStyle(color: tan)),
            Text('Last confirmed: ${menu!['lastConfirmed']}',
                style: const TextStyle(color: tan, fontSize: 12)),
          ]),
        ),
        IconButton(
            tooltip: 'Reload',
            color: Colors.white,
            onPressed: busy ? null : reload,
            icon: const Icon(Icons.refresh)),
      ]),
    );
  }

  Widget dish(Map<String, dynamic> i) {
    final on = isOn(i);
    final edited = changes().any((c) => c['row'] == i['row']);
    final half = halfOf(i);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(children: [
          CircleAvatar(
            backgroundColor: on ? tan : const Color(0xFFEEEAE7),
            foregroundColor: on ? espresso : muted,
            child: const Icon(Icons.restaurant),
          ),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${i['name']}',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: on ? espresso : muted)),
              InkWell(
                onTap: busy ? null : () => editPrice(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(
                      child: Text(
                          half == 0
                              ? peso(priceOf(i))
                              : '${peso(priceOf(i))}  •  Half ${peso(half)}',
                          style: const TextStyle(color: brown)),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.edit, size: 16, color: caramel),
                  ]),
                ),
              ),
              if (edited)
                const Text('Not saved yet',
                    style: TextStyle(fontSize: 11, color: caramel)),
            ]),
          ),
          Switch(
            value: on,
            onChanged: busy
                ? null
                : (v) => setState(() => ticks[i['row'] as int] = v),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = menu;
    if (m == null) {
      return Center(
        child: busy
            ? const CircularProgressIndicator()
            : Column(mainAxisSize: MainAxisSize.min, children: [
                Text(error ?? '', textAlign: TextAlign.center),
                TextButton(
                    onPressed: () => run(widget.api.menu),
                    child: const Text('Try again')),
              ]),
      );
    }
    final all = items;
    final available = all.where(isOn).length;
    final shown = all
        .where((i) =>
            '${i['name']}'.toLowerCase().contains(search.toLowerCase()) &&
            (filter == 'All' || isOn(i) == (filter == 'Available')))
        .toList();
    final unsaved = changes().length;
    final closed = m['closed'] == true;

    return centered(Column(children: [
      if (busy) const LinearProgressIndicator(),
      header(available, all.length),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: TextField(
          onChanged: (v) => setState(() => search = v),
          decoration: field('Search dishes', Icons.search),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
        child: Wrap(spacing: 8, children: [
          for (final f in const ['All', 'Available', 'Off'])
            ChoiceChip(
              label: Text(f),
              selected: filter == f,
              onSelected: (_) => setState(() => filter = f),
            ),
        ]),
      ),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
          children: [
            if (shown.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: Text('No dishes to show.')),
              ),
            for (final i in shown) dish(i),
          ],
        ),
      ),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
        color: Colors.white,
        child: Column(children: [
          if (error != null)
            Text(error!, style: const TextStyle(color: Colors.red)),
          if (closed)
            Text('Lunch ordering closed at ${m['closeHour']}:00',
                style: const TextStyle(color: muted, fontSize: 12)),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: busy || unsaved == 0 ? null : () => save(false),
                child: Text(unsaved == 0 ? 'Saved' : 'Save ($unsaved)'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                onPressed: busy || closed ? null : () => save(true),
                icon: const Icon(Icons.check_circle),
                label: const Text('Confirm menu'),
              ),
            ),
          ]),
        ]),
      ),
    ]));
  }
}
