import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'cashier.dart';
import 'customers.dart';
import 'expenses.dart';
import 'guide.dart';
import 'kitchen.dart';
import 'ledger.dart';
import 'menu.dart';
import 'new_order.dart';
import 'orders.dart';
import 'outbox.dart';
import 'push.dart';
import 'reports.dart';
import 'staff.dart';
import 'staff_home.dart';
import 'theme.dart';

/// Loads data once and shows the screens allowed for the signed-in role.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.api, required this.onSignedOut});
  final Api api;
  final VoidCallback onSignedOut;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  Map<String, dynamic>? data;
  bool loading = false;
  bool again = false;
  String? error;
  int index = 0;
  late final AppLifecycleListener lifecycle;
  late final Timer timer;

  void redraw() => setState(() {});

  @override
  void initState() {
    super.initState();
    load();
    // Refresh when a notification arrives or the app is reopened
    onPush(load);
    lifecycle = AppLifecycleListener(onResume: load);
    registerIfAllowed(widget.api);
    ordersChanged.addListener(redraw);
    outbox.addListener(redraw);
    outbox.done.addListener(load);
    outbox.start(widget.api);
    // Keeps the lists fresh by itself while the app is on screen
    timer = Timer.periodic(const Duration(minutes: 2), (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) {
        load(quiet: true);
        outbox.send(retry: true);
      }
    });
  }

  @override
  void dispose() {
    onPush(null);
    lifecycle.dispose();
    timer.cancel();
    ordersChanged.removeListener(redraw);
    outbox.removeListener(redraw);
    outbox.done.removeListener(load);
    super.dispose();
  }

  /// A quiet load shows no progress bar and no error.
  Future<void> load({bool quiet = false}) async {
    if (quiet) {
      if (loading || data == null) return;
      try {
        final result = await widget.api.orders();
        // A normal load that started meanwhile is newer, so leave it to that one
        if (mounted && !loading) setState(() => data = result);
      } catch (e) {
        debugPrint('Refresh: $e');
      }
      return;
    }
    if (loading) {
      again = true; // something changed while loading, so load once more
      return;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      if (data == null) {
        final saved = await widget.api.cachedOrders();
        if (saved != null && mounted) setState(() => data = saved);
      }
      final result = await widget.api.orders();
      if (!mounted) return;
      setState(() {
        data = result;
        loading = false;
      });
      if (again) {
        again = false;
        await load();
      }
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.signedOut) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
        widget.onSignedOut();
        return;
      }
      setState(() {
        loading = false;
        error = e is ApiException ? e.message : 'Could not load data.\n$e';
      });
    }
  }

  Future<void> signOut() async {
    if (outbox.jobs.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Something is not saved yet. Wait, or discard it, then sign out.')));
      return;
    }
    await unregister(widget.api);
    await widget.api.signOut();
    widget.onSignedOut();
  }

  /// The owner's three common entries, behind one button.
  Future<void> quickAdd(Map<String, dynamic>? summary) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (key, icon, label) in const [
            ('order', Icons.receipt_long, 'New order'),
            ('cashier', Icons.point_of_sale, 'Cashier sales'),
            ('expense', Icons.add_shopping_cart, 'Expense'),
          ])
            ListTile(
                leading: Icon(icon, color: brown),
                title: Text(label),
                onTap: () => Navigator.of(context).pop(key)),
        ]),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'order') {
      await Navigator.of(context).push<bool>(MaterialPageRoute(
          builder: (_) => NewOrderScreen(api: widget.api)));
    } else if (choice == 'cashier' && summary?['sales'] != null) {
      await showDialog<bool>(
          context: context,
          builder: (_) => CashierDialog(api: widget.api, summary: summary!));
    } else if (choice == 'expense') {
      await showDialog<bool>(
          context: context, builder: (_) => ExpenseDialog(api: widget.api));
    }
  }

  /// A row in More that opens a screen, then reloads on the way back.
  Widget link(IconData icon, String title, Widget Function() screen) => ListTile(
        leading: Icon(icon),
        title: Text(title),
        trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          await Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => screen()));
          await load();
        },
      );

  Widget retry() => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(error ?? '', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: load, child: const Text('Try again')),
          TextButton(onPressed: signOut, child: const Text('Sign out')),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final d = data;
    if (d == null) {
      return Scaffold(
          body: error == null
              ? const Center(child: CircularProgressIndicator())
              : retry());
    }
    final owner = d['role'] == 'owner';
    final orders = <Map<String, dynamic>>[
      // The same maps each time, so a change shown early stays on screen
      for (final o in d['party']) (o as Map<String, dynamic>)..['kind'] = 'party',
      for (final o in d['lunch']) (o as Map<String, dynamic>)..['kind'] = 'lunch',
    ];
    // Told after this frame, so an open kitchen list can redraw itself
    WidgetsBinding.instance
        .addPostFrameCallback((_) => liveOrders.value = orders);
    final pages = <(String, IconData, Widget)>[
      (
        'Home',
        Icons.home,
        owner
            ? HomeTab(
                api: widget.api,
                summary: d['summary'],
                orders: orders,
                owner: owner,
                onRefresh: load)
            : StaffHome(api: widget.api, orders: orders, onRefresh: load)
      ),
      ('Orders', Icons.receipt_long, OrdersTab(
          api: widget.api, orders: orders, owner: owner, onRefresh: load)),
      (
        'Menu',
        Icons.restaurant_menu,
        MenuTab(api: widget.api, onSignedOut: widget.onSignedOut)
      ),
      if (owner)
        (
          'Expenses',
          Icons.shopping_basket,
          ExpensesTab(
              api: widget.api,
              stamp: '${d['summary']?['expenses']}',
              onChanged: load)
        ),
      (
        'More',
        Icons.more_horiz,
        ListView(children: [
          ListTile(
              leading: const Icon(Icons.badge),
              title: Text(owner ? 'Signed in as Owner' : 'Signed in as Staff')),
          NotificationTile(api: widget.api),
          if (owner) ...[
            link(Icons.people, 'Customers',
                () => CustomersScreen(api: widget.api)),
            link(Icons.bar_chart, 'Reports',
                () => ReportsScreen(api: widget.api)),
            link(Icons.account_balance_wallet, 'Personal ledger',
                () => LedgerScreen(api: widget.api)),
            link(Icons.manage_accounts, 'Staff accounts',
                () => StaffScreen(api: widget.api)),
          ],
          link(Icons.help_outline, 'Staff guide', () => const GuideScreen()),
          ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Sign out'),
              onTap: signOut),
        ])
      ),
    ];
    final current = index < pages.length ? index : 0;
    return Scaffold(
      appBar: AppBar(title: Text(pages[current].$1), actions: [
        IconButton(
            tooltip: 'Refresh',
            onPressed: loading ? null : load,
            icon: const Icon(Icons.refresh)),
      ]),
      body: Column(children: [
        if (loading) const LinearProgressIndicator(),
        OutboxBar(api: widget.api),
        if (error != null)
          MaterialBanner(content: Text(error!), actions: [
            TextButton(onPressed: load, child: const Text('Try again')),
          ]),
        Expanded(
            child: IndexedStack(
                index: current, children: [for (final p in pages) p.$3])),
      ]),
      floatingActionButton: owner && pages[current].$1 == 'Orders'
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<bool>(
                      builder: (_) => NewOrderScreen(api: widget.api))),
              icon: const Icon(Icons.add),
              label: const Text('New order'),
            )
          : owner && pages[current].$1 == 'Home'
              ? FloatingActionButton(
                  tooltip: 'Add',
                  onPressed: () => quickAdd(d['summary']),
                  child: const Icon(Icons.add),
                )
              : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: current,
        onDestinationSelected: (i) => setState(() => index = i),
        destinations: [
          for (final p in pages)
            NavigationDestination(icon: Icon(p.$2), label: p.$1),
        ],
      ),
    );
  }
}

class HomeTab extends StatelessWidget {
  const HomeTab(
      {super.key,
      required this.api,
      required this.summary,
      required this.orders,
      required this.owner,
      required this.onRefresh});
  final Api api;
  final Map<String, dynamic>? summary;
  final List<Map<String, dynamic>> orders;
  final bool owner;
  final Future<void> Function() onRefresh;

  Widget stat(IconData icon, String label, int value) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(children: [
              Icon(icon, color: caramel),
              const SizedBox(height: 6),
              Text('$value',
                  style: const TextStyle(
                      fontSize: 26, fontWeight: FontWeight.bold)),
              Text(label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, color: muted)),
            ]),
          ),
        ),
      );

  Widget income(String label, String value, [String? note]) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: tan, fontSize: 12)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold)),
          ),
          if (note != null)
            Text(note, style: const TextStyle(color: tan, fontSize: 11)),
        ]),
      );

  /// Two separate figures. Lunch sales are part of the cashier total, so
  /// lunch payments are never added on their own.
  Widget incomeCard(Map<String, dynamic> sales, Map<String, dynamic>? s) {
    final party = sales['today']['party'] as num;
    final cashier = sales['today']['cashier'] as num? ?? 0;
    final entered = (s?['cashierDays'] as Map?)?[s?['today']] != null;
    final spent = (s?['expenses']?['today'] as num?) ?? 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [espresso, brown]),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text("TODAY'S SALES",
            style: TextStyle(
                color: tan, fontSize: 11, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          income('Party trays', peso(party)),
          const SizedBox(width: 12),
          income('Cashier (with lunch)', peso(cashier),
              entered ? null : 'Not entered yet'),
        ]),
        const Divider(color: caramel, height: 20),
        Text(
            'Expenses ${peso(spent)}  •  Left ${peso(party + cashier - spent)}',
            style: const TextStyle(color: tan, fontSize: 12)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final sales = owner ? (s?['sales']) as Map<String, dynamic>? : null;
    final today = todayKey();
    final active = orders.where((o) => !isPast(o)).toList()..sort(byNeeded);
    // Everything for today is together, confirmed or not
    final due = active.where((o) => o['date'] == today).toList();
    final attention =
        active.where((o) => needsAttention(o) && o['date'] != today).toList();
    final upcoming = active
        .where((o) => !needsAttention(o) && '${o['date']}'.compareTo(today) > 0)
        .toList();

    List<Widget> section(String title, List<Map<String, dynamic>> list,
            {bool grouped = false}) =>
        [
          if (list.isNotEmpty) heading('$title (${list.length})'),
          for (var i = 0; i < list.length; i++) ...[
            if (grouped && (i == 0 || list[i]['date'] != list[i - 1]['date']))
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
                child: Text(dayLabel('${list[i]['date']}'),
                    style: const TextStyle(color: muted)),
              ),
            OrderCard(
                order: list[i],
                onTap: () =>
                    openOrder(context, api, list[i], owner, onRefresh)),
          ],
        ];

    return centered(RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(14),
        children: [
          // Owner only: the server sends this when something stopped working
          for (final alert in (s?['alerts'] as List?) ?? const [])
            Card(
              color: const Color(0xFFF6D5D1),
              child: ListTile(
                leading: const Icon(Icons.warning_amber, color: Colors.red),
                title: Text('$alert'),
              ),
            ),
          PushBanner(api: api),
          if (sales != null) incomeCard(sales, s),
          Row(children: [
            stat(Icons.pending_actions, 'To confirm',
                active.where(isPending).length),
            const SizedBox(width: 8),
            stat(Icons.today, 'Due today',
                active.where((o) => o['date'] == today).length),
            const SizedBox(width: 8),
            stat(Icons.event, 'Upcoming', upcoming.length),
          ]),
          const SizedBox(height: 4),
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50)),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => KitchenScreen(orders: orders))),
            icon: const Icon(Icons.soup_kitchen),
            label: const Text('Kitchen prep list'),
          ),
          ...section('Today', due),
          ...section('Needs attention', attention),
          ...section('Upcoming', upcoming, grouped: true),
          if (attention.isEmpty && due.isEmpty && upcoming.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('No orders waiting. All caught up.')),
            ),
          const SizedBox(height: 72), // room for the + button
        ],
      ),
    ));
  }
}
