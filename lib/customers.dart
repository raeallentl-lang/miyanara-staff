import 'package:flutter/material.dart';

import 'api.dart';
import 'orders.dart';
import 'payments.dart';
import 'theme.dart';
import 'web_link.dart';

/// Every order in one list, each marked with its kind.
List<Map<String, dynamic>> allOrders(Map<String, dynamic> d) => [
      for (final o in d['party']) {...o as Map<String, dynamic>, 'kind': 'party'},
      for (final o in d['lunch']) {...o as Map<String, dynamic>, 'kind': 'lunch'},
    ];

/// Money still to collect. Old finished orders with no payment recorded are
/// left out, because they were paid before tracking started.
num owing(Map<String, dynamic> o) {
  if (o['stage'] == 'PENDING' || o['stage'] == 'CANCELLED') return 0;
  final paid = (o[o['kind'] == 'party' ? 'paid' : 'received'] as num?) ?? 0;
  if (o['stage'] == 'DONE' && paid <= 0) return 0;
  final left = balanceOf(o);
  return left > 0 ? left : 0;
}

class Customer {
  Customer(this.orders);
  final List<Map<String, dynamic>> orders; // newest first
  String get name => '${orders.first['name']}';
  String latest(String key) => orders
      .map((o) => '${o[key] ?? ''}')
      .firstWhere((v) => v.isNotEmpty, orElse: () => '');
  num get balance => orders.fold<num>(0, (sum, o) => sum + owing(o));
  bool get returning => orders.any(
      (o) => o['stage'] != 'PENDING' && o['stage'] != 'CANCELLED');
}

/// Same phone number means same customer; without one, the same name.
List<Customer> customersFrom(List<Map<String, dynamic>> orders) {
  final groups = <String, List<Map<String, dynamic>>>{};
  final sorted = [...orders]
    ..sort((a, b) => placedOn(b).compareTo(placedOn(a)));
  for (final o in sorted) {
    final digits = '${o['contact'] ?? ''}'.replaceAll(RegExp(r'\D'), '');
    final key = digits.length >= 10
        ? digits.substring(digits.length - 10)
        : '${o['name']}'.trim().toLowerCase();
    (groups[key] ??= []).add(o);
  }
  return groups.values.map(Customer.new).toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

/// Owner only.
class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key, required this.api});
  final Api api;
  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  List<Customer>? customers;
  String search = '';
  bool unpaidOnly = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => error = null);
    try {
      if (customers == null) {
        final old = await widget.api.cachedOrders();
        if (mounted && old != null) {
          setState(() => customers = customersFrom(allOrders(old)));
        }
      }
      final d = await widget.api.orders();
      if (mounted) setState(() => customers = customersFrom(allOrders(d)));
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = search.toLowerCase();
    final shown = (customers ?? [])
        .where((c) =>
            (!unpaidOnly || c.balance > 0) &&
            '${c.name} ${c.latest('contact')}'.toLowerCase().contains(q))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Customers')),
      body: customers == null
          ? Center(
              child: error == null
                  ? const CircularProgressIndicator()
                  : TextButton(
                      onPressed: load, child: Text('$error\nTry again')))
          : centered(ListView(padding: const EdgeInsets.all(14), children: [
              TextField(
                onChanged: (v) => setState(() => search = v),
                decoration: field('Search name or number', Icons.search),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: FilterChip(
                  label: const Text('With unpaid balance'),
                  selected: unpaidOnly,
                  onSelected: (v) => setState(() => unpaidOnly = v),
                ),
              ),
              const SizedBox(height: 8),
              if (shown.isEmpty)
                const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: Text('No customers to show.'))),
              for (final c in shown)
                Card(
                  child: ListTile(
                    title: Text(c.name,
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text([
                      '${c.orders.length} order${c.orders.length == 1 ? '' : 's'}',
                      if (c.returning) 'Returning',
                      if (c.balance > 0) 'Owes ${peso(c.balance)}',
                    ].join('  •  ')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) =>
                              CustomerScreen(api: widget.api, customer: c)));
                      await load();
                    },
                  ),
                ),
            ])),
    );
  }
}

class CustomerScreen extends StatelessWidget {
  const CustomerScreen(
      {super.key, required this.api, required this.customer});
  final Api api;
  final Customer customer;

  @override
  Widget build(BuildContext context) {
    final contact = customer.latest('contact');
    final address = customer.latest('address');
    return Scaffold(
      appBar: AppBar(title: Text(customer.name)),
      body: centered(ListView(padding: const EdgeInsets.all(14), children: [
        if (contact.isNotEmpty)
          Card(
            child: ListTile(
              title: Text(contact),
              trailing: const Icon(Icons.call),
              onTap: () => callNumber(contact),
            ),
          ),
        if (address.isNotEmpty)
          Card(
            child: ListTile(
              title: Text(address),
              trailing: const Icon(Icons.map),
              onTap: () => openMap(address),
            ),
          ),
        Card(
          child: ListTile(
            title: const Text('Unpaid balance'),
            trailing: Text(peso(customer.balance),
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold)),
          ),
        ),
        heading('Orders (${customer.orders.length})'),
        for (final o in customer.orders)
          OrderCard(
              order: o,
              // After a change, go back so the list loads fresh figures
              onTap: () => openOrder(context, api, o, true, () async {
                    if (context.mounted) Navigator.of(context).pop();
                  })),
      ])),
    );
  }
}
