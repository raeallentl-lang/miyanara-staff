import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'kitchen.dart';
import 'orders.dart';
import 'push.dart';
import 'theme.dart';

/// Staff Home is about the work in front of them: what to cook next and
/// today's schedule. The full lists and search stay under Orders.
class StaffHome extends StatefulWidget {
  const StaffHome(
      {super.key,
      required this.api,
      required this.orders,
      required this.onRefresh});
  final Api api;
  final List<Map<String, dynamic>> orders;
  final Future<void> Function() onRefresh;
  @override
  State<StaffHome> createState() => _StaffHomeState();
}

class _StaffHomeState extends State<StaffHome> {
  late final Timer clock;

  @override
  void initState() {
    super.initState();
    clock = Timer.periodic(
        const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    clock.cancel();
    super.dispose();
  }

  void open(Map<String, dynamic> o) =>
      openOrder(context, widget.api, o, false, widget.onRefresh);

  void openKitchen() => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => KitchenScreen(orders: widget.orders)));

  Widget nextCard(DateTime now) {
    final slots = byTime(widget.orders, todayKey());
    if (slots.isEmpty) {
      return const Card(
        child: ListTile(
          leading: Icon(Icons.check_circle, color: caramel),
          title: Text('Nothing left to cook today'),
        ),
      );
    }
    // Slots are earliest first, so the first one is the most urgent
    final (time, list) = slots.first;
    final late = time.isNotEmpty && minutesLeft(time, now) < 0;
    return Card(
      color: late ? const Color(0xFFF9DEDB) : const Color(0xFFFFF1D6),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: openKitchen,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(late ? 'COOK NOW' : 'COOK NEXT',
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.bold, color: brown)),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(
                child: Text(time.isEmpty ? 'No time set' : clockText(time),
                    style: const TextStyle(
                        fontSize: 26, fontWeight: FontWeight.bold)),
              ),
              if (time.isNotEmpty) dueBadge(minutesLeft(time, now)),
            ]),
            const SizedBox(height: 8),
            for (final d in prepList(list, todayKey(), withTime: false))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  Expanded(
                      child: Text(d.name,
                          style: const TextStyle(fontSize: 16))),
                  Text('× ${d.qty}',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                ]),
              ),
          ]),
        ),
      ),
    );
  }

  /// One short line per order: time, name and progress.
  Widget line(Map<String, dynamic> o, {bool showDay = false}) {
    final time = '${o['time'] ?? ''}';
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        dense: true,
        leading: SizedBox(
          width: 68,
          child: Text(
              showDay
                  ? dayLabel('${o['date']}')
                  : time.isEmpty
                      ? 'No time'
                      : clockText(time),
              style: const TextStyle(
                  fontSize: 13, fontWeight: FontWeight.bold)),
        ),
        title: Text('${o['name']}'),
        trailing: stageChip(o),
        onTap: () => open(o),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = todayKey();
    final active = widget.orders.where((o) => !isPast(o)).toList()
      ..sort(byNeeded);
    final confirm = active.where(isPending).toList();
    final schedule =
        active.where((o) => !isPending(o) && o['date'] == today).toList();
    final earlier = active.where((o) {
      final date = '${o['date']}';
      return !isPending(o) && (date.isEmpty || date.compareTo(today) < 0);
    }).toList();
    final tomorrow = active.where((o) => o['date'] == todayKey(1)).length;

    return centered(RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(14),
        children: [
          PushBanner(api: widget.api),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
                'Now ${clockText(timeText(now))}  •  $tomorrow order${tomorrow == 1 ? '' : 's'} tomorrow',
                style: const TextStyle(color: muted)),
          ),
          nextCard(now),
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50)),
            onPressed: openKitchen,
            icon: const Icon(Icons.soup_kitchen),
            label: const Text('Kitchen prep list'),
          ),
          if (confirm.isNotEmpty) ...[
            heading('Needs confirmation (${confirm.length})'),
            for (final o in confirm)
              OrderCard(order: o, onTap: () => open(o)),
          ],
          if (schedule.isNotEmpty) ...[
            heading("Today's schedule (${schedule.length})"),
            for (final o in schedule) line(o),
          ],
          if (earlier.isNotEmpty) ...[
            heading('Still open from before (${earlier.length})'),
            for (final o in earlier) line(o, showDay: true),
          ],
        ],
      ),
    ));
  }
}
