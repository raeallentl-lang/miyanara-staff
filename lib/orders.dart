import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'edit_order.dart';
import 'payments.dart';
import 'slide.dart';
import 'theme.dart';
import 'web_link.dart';

String peso(dynamic value) {
  final n = (value as num?) ?? 0;
  final parts = n.toStringAsFixed(2).split('.');
  final whole = parts[0].replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
  return '₱$whole.${parts[1]}';
}

/* ---------- Dates and groups ---------- */
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String dateKey(DateTime d) =>
    '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

/// Today plus or minus a number of days, as yyyy-MM-dd.
String todayKey([int add = 0]) {
  final now = DateTime.now();
  return dateKey(DateTime(now.year, now.month, now.day + add));
}

String dayLabel(String date) {
  if (date.isEmpty) return 'No date set';
  if (date == todayKey()) return 'Today';
  if (date == todayKey(1)) return 'Tomorrow';
  final d = DateTime.parse(date);
  return '${_days[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}';
}

/// "13:00" as "1:00 PM".
String clockText(String time) {
  final hour = int.parse(time.substring(0, 2));
  return '${hour % 12 == 0 ? 12 : hour % 12}:${time.substring(3)} ${hour < 12 ? 'AM' : 'PM'}';
}

String whenText(Map<String, dynamic> o) {
  final time = '${o['time'] ?? ''}';
  final day = dayLabel('${o['date'] ?? ''}');
  if (time.isEmpty) return day;
  return '$day  •  ${clockText(time)}';
}

bool isPending(Map<String, dynamic> o) => o['stage'] == 'PENDING';
bool isOpen(Map<String, dynamic> o) =>
    o['stage'] != 'DONE' && o['stage'] != 'CANCELLED';

/// When the order came in. (For lunch, 'received' means money received.)
String placedOn(Map<String, dynamic> o) =>
    '${o['kind'] == 'party' ? o['received'] : o['submitted']}';

/// Done, cancelled, or too old to stay on the main screens.
bool isPast(Map<String, dynamic> o) {
  if (!isOpen(o)) return true;
  final date = '${o['date']}';
  if (date.isNotEmpty) return date.compareTo(todayKey(-7)) < 0;
  final placed = placedOn(o);
  return !isPending(o) && placed.compareTo(todayKey(-30)) < 0;
}

/// Waiting to be confirmed, overdue, or without a date.
bool needsAttention(Map<String, dynamic> o) {
  final date = '${o['date']}';
  return isPending(o) || date.isEmpty || date.compareTo(todayKey()) < 0;
}

/// Earliest first; orders without a date go on top so they get one.
int byNeeded(Map<String, dynamic> a, Map<String, dynamic> b) =>
    '${a['date']} ${a['time']}'.compareTo('${b['date']} ${b['time']}');

/* ---------- Shared pieces ---------- */
Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
      child: Text(text,
          style: const TextStyle(
              fontSize: 16, fontWeight: FontWeight.bold, color: brown)),
    );

Widget badge(String text, Color background, [Color color = espresso]) =>
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
          color: background, borderRadius: BorderRadius.circular(20)),
      child: Text(text,
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.bold, color: color)),
    );

Widget stageChip(Map<String, dynamic> o) {
  if (o['stage'] == 'PENDING' && o['edited'] == true) {
    return badge('CHANGED: CONFIRM AGAIN', const Color(0xFFFFD9A8));
  }
  final (text, color) = switch (o['stage']) {
    'PENDING' => ('TO CONFIRM', const Color(0xFFFFE8C2)),
    'PREPARING' => ('PREPARING', const Color(0xFFDCE8F7)),
    'READY' => ('READY', const Color(0xFFCDEBD9)),
    'DONE' => ('DONE', const Color(0xFFE6E2DF)),
    'CANCELLED' => ('CANCELLED', const Color(0xFFF6D5D1)),
    _ => ('CONFIRMED', const Color(0xFFDDEFD9)),
  };
  return badge(text, color);
}

/// Owner only: staff never receive 'paid' or totals.
List<Widget> paymentBadge(Map<String, dynamic> o) {
  final paid = o[o['kind'] == 'party' ? 'paid' : 'received'] as num?;
  if (paid == null || o['total'] == null) return const [];
  final left = balanceOf(o);
  if (paid > 0) {
    return [
      left <= 0
          ? badge('PAID', const Color(0xFFCDEBD9))
          : badge('BALANCE ${peso(left)}', const Color(0xFFF6D5D1))
    ];
  }
  final waiting = const ['CONFIRMED', 'PREPARING', 'READY'];
  return waiting.contains(o['stage'])
      ? [badge('UNPAID', const Color(0xFFF6D5D1))]
      : const [];
}

class OrderCard extends StatelessWidget {
  const OrderCard({super.key, required this.order, required this.onTap});
  final Map<String, dynamic> order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final date = '${o['date']}';
    final today = isOpen(o) && date == todayKey();
    final overdue =
        isOpen(o) && date.isNotEmpty && date.compareTo(todayKey()) < 0;
    return Card(
      color: today ? const Color(0xFFFFF1D6) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
            color: today
                ? caramel
                : overdue
                    ? Colors.red.shade300
                    : const Color(0xFFEADFD7),
            width: today || overdue ? 2 : 1),
      ),
      child: ListTile(
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: tan,
          foregroundColor: espresso,
          child: Icon(
              o['kind'] == 'party' ? Icons.celebration : Icons.lunch_dining),
        ),
        title: Text('${o['name']}',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle:
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(whenText(o)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 4, children: [
            if (today) badge('ORDER TODAY', espresso, Colors.white),
            if (overdue) badge('OVERDUE', Colors.red.shade700, Colors.white),
            stageChip(o),
            ...paymentBadge(o),
          ]),
        ]),
        // Staff never receive totals, so nothing is shown for them
        trailing: o['total'] == null
            ? const Icon(Icons.chevron_right)
            : Text(peso(o['total']),
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.bold)),
        onTap: onTap,
      ),
    );
  }
}

/// Bumped when an order changes on screen before the server has answered.
final ordersChanged = ValueNotifier<int>(0);

Future<void> openOrder(BuildContext context, Api api,
    Map<String, dynamic> order, bool owner, Future<void> Function() onRefresh) async {
  final messenger = ScaffoldMessenger.of(context);
  final before = order['stage'];
  final result = await Navigator.of(context).push<Object>(MaterialPageRoute(
      builder: (_) => OrderDetails(api: api, order: order, owner: owner)));
  if (result is Future) {
    // Still saving: show the new progress now, undo it if the save fails
    ordersChanged.value++;
    try {
      final reply = await result;
      if (reply is Map) _toldCustomer(messenger, '${order['name']}', reply);
    } catch (e) {
      order['stage'] = before;
      ordersChanged.value++;
      messenger.showSnackBar(SnackBar(
          content: Text(
              '${order['name']}: NOT saved. ${e is ApiException ? e.message : 'Check the internet and try again.'}')));
    }
    await onRefresh();
  } else if (result == true) {
    await onRefresh();
  }
}

/// Says whether the thank-you reached the customer.
void _toldCustomer(ScaffoldMessengerState messenger, String name, Map reply) {
  final (text, copy) = switch (reply['thanked']) {
    'sent' => ('Thank-you message sent to $name.', null),
    'test' => ('Test mode: the thank-you went to your own chat.', null),
    'no_chat' => ('$name has no Messenger chat, so no message was sent.', null),
    'refused' => (
        'Order done, but Messenger did not deliver the thank-you to $name.',
        reply['message']
      ),
    _ => (null, null),
  };
  if (text == null) return;
  messenger.showSnackBar(SnackBar(
    content: Text(text),
    duration: Duration(seconds: copy == null ? 4 : 10),
    action: copy == null
        ? null
        : SnackBarAction(
            label: 'Copy message',
            onPressed: () => Clipboard.setData(ClipboardData(text: '$copy'))),
  ));
}

/* ---------- Orders screen ---------- */
class OrdersTab extends StatefulWidget {
  const OrdersTab(
      {super.key,
      required this.api,
      required this.orders,
      required this.owner,
      required this.onRefresh});
  final Api api;
  final List<Map<String, dynamic>> orders;
  final bool owner;
  final Future<void> Function() onRefresh;
  @override
  State<OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<OrdersTab> {
  String search = '';
  bool past = false;

  Widget list(String kind) {
    final shown = widget.orders
        .where((o) =>
            o['kind'] == kind &&
            isPast(o) == past &&
            '${o['name']} ${o['id'] ?? ''}'
                .toLowerCase()
                .contains(search.toLowerCase()))
        .toList()
      ..sort(past ? (a, b) => byNeeded(b, a) : byNeeded);
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        // Room at the bottom so the New order button does not cover a card
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
        children: [
          if (shown.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('No orders to show.')),
            ),
          for (var i = 0; i < shown.length; i++) ...[
            if (i == 0 || shown[i]['date'] != shown[i - 1]['date'])
              heading(dayLabel('${shown[i]['date']}')),
            OrderCard(
                order: shown[i],
                onTap: () => openOrder(context, widget.api, shown[i],
                    widget.owner, widget.onRefresh)),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: centered(Column(children: [
        const TabBar(
            tabs: [Tab(text: 'Party Trays'), Tab(text: 'Daily Lunch')]),
        if (widget.owner)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Upcoming')),
                ButtonSegment(value: true, label: Text('Done and past')),
              ],
              selected: {past},
              onSelectionChanged: (v) => setState(() => past = v.first),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: TextField(
            onChanged: (v) => setState(() => search = v),
            decoration: field('Search name or order ID', Icons.search),
          ),
        ),
        Expanded(
          child: TabBarView(children: [list('party'), list('lunch')]),
        ),
      ])),
    );
  }
}

/* ---------- One order ---------- */
class OrderDetails extends StatefulWidget {
  const OrderDetails(
      {super.key,
      required this.api,
      required this.order,
      required this.owner});
  final Api api;
  final Map<String, dynamic> order;
  final bool owner;
  @override
  State<OrderDetails> createState() => _OrderDetailsState();
}

class _OrderDetailsState extends State<OrderDetails> {
  bool busy = false;
  String? moving; // the step just slid to, while its animation plays
  Map<String, dynamic> get o => widget.order;
  bool get isParty => o['kind'] == 'party';

  /// Runs one change, then goes back so the lists reload.
  Future<void> change(Future<void> Function() action) async {
    setState(() => busy = true);
    try {
      await action();
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e is ApiException
              ? e.message
              : 'No reply from the server. Go back and refresh.')));
    }
  }

  /// Goes back at once and saves while you carry on. Only for progress
  /// changes; anything that messages a customer or records money still waits.
  void advance(String stage) {
    final saving = widget.api.setStage(o, stage);
    o['stage'] = stage;
    Navigator.of(context).pop(saving);
  }

  Future<void> ask(String question, String detail, String yes, String stage) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(question),
        content: Text(detail),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('No')),
          FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(yes)),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    if (stage == 'REOPEN') {
      await change(() => widget.api.setStage(o, stage));
    } else {
      advance(stage);
    }
  }

  Future<void> pickDate() async {
    final now = DateTime.now();
    final first = DateTime(now.year - 1);
    final last = DateTime(now.year + 2);
    var initial = DateTime.tryParse('${o['date']}') ?? now;
    if (initial.isBefore(first) || initial.isAfter(last)) initial = now;
    final day = await showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: first,
        lastDate: last,
        helpText: 'WHEN DOES THE CUSTOMER NEED IT?');
    if (day == null || !mounted) return;
    final saved = '${o['time']}';
    final time = await showTimePicker(
        context: context,
        initialTime: saved.isEmpty
            ? const TimeOfDay(hour: 12, minute: 0)
            : TimeOfDay(
                hour: int.parse(saved.substring(0, 2)),
                minute: int.parse(saved.substring(3))));
    if (time == null) return;
    await change(() => widget.api.setDate(o, dateKey(day),
        '${'${time.hour}'.padLeft(2, '0')}:${'${time.minute}'.padLeft(2, '0')}'));
  }

  Future<void> confirm() async {
    final done = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            ConfirmDialog(api: widget.api, order: o, owner: widget.owner));
    if (done == true && mounted) Navigator.of(context).pop(true);
  }

  Future<void> openPayments() async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => PaymentsScreen(api: widget.api, order: o)));
    if (changed == true && mounted) Navigator.of(context).pop(true);
  }

  Future<void> edit() async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => EditOrderScreen(api: widget.api, order: o)));
    if (saved == true && mounted) Navigator.of(context).pop(true);
  }

  Widget row(String label, dynamic value, {IconData? icon, VoidCallback? onIcon}) {
    final text = '${value ?? ''}';
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: muted, fontSize: 12)),
            SelectableText(text, style: const TextStyle(fontSize: 16)),
          ]),
        ),
        if (icon != null)
          IconButton.filledTonal(onPressed: onIcon, icon: Icon(icon)),
      ]),
    );
  }

  Widget section(String title, List<Widget> rows) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: const TextStyle(
                    fontWeight: FontWeight.bold, color: brown)),
            const SizedBox(height: 12),
            ...rows,
          ]),
        ),
      );

  /// The next step is a slider, so a stray tap changes nothing.
  Widget? actions() {
    final stage = o['stage'];
    Widget? slider;
    Widget? shortcut;
    // A changed order can only be confirmed again by the owner
    if (stage == 'PENDING' && isParty && (widget.owner || o['edited'] != true)) {
      final noDate = '${o['date']}'.isEmpty;
      slider = SlideAction(
        icon: noDate ? Icons.event : Icons.check_circle,
        label: noDate
            ? 'Slide to set the date'
            : o['edited'] == true
                ? 'Slide to confirm changes'
                : 'Slide to confirm order',
        color: brown,
        doneLabel: noDate ? 'Pick the date' : 'Check and send',
        onDone: busy ? null : (noDate ? pickDate : confirm),
      );
    } else if (isOpen(o) && stage != 'PENDING') {
      final (label, doneLabel, icon, color, next) = switch (stage) {
        'CONFIRMED' => (
            'Slide to start cooking',
            'Now preparing',
            Icons.soup_kitchen,
            const Color(0xFF3D6FA5),
            'PREPARING'
          ),
        'PREPARING' => (
            'Slide when it is ready',
            'Order ready',
            Icons.shopping_bag,
            const Color(0xFF2E7D54),
            'READY'
          ),
        _ => (
            'Slide to finish order',
            'All done!',
            Icons.done_all,
            espresso,
            'DONE'
          ),
      };
      slider = SlideAction(
        key: ValueKey(next),
        icon: icon,
        label: label,
        color: color,
        doneLabel: doneLabel,
        onCommit: () => setState(() => moving = next),
        onDone: busy ? null : () => advance(next),
      );
      // Skipping ahead still asks first
      if (next != 'DONE') {
        shortcut = TextButton(
          onPressed: busy || moving != null
              ? null
              : () => ask(
                  'Is this order already done?',
                  '${o['name']}\n${whenText(o)}\nThe customer gets a thank-you message.',
                  'Yes, it is done',
                  'DONE'),
          child: const Text('Skip to Done'),
        );
      }
    }
    if (slider == null) return null;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [slider, if (shortcut != null) shortcut]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final contact = '${o['contact'] ?? ''}';
    final address = '${o['address'] ?? ''}';
    final items = isParty
        ? '${o['items']}'
        : (o['items'] as List)
            .map((i) => '${i['qty']} × ${i['name']}'
                '${i['subtotal'] == null ? '' : '  ${peso(i['subtotal'])}'}'
                '${'${i['note']}'.isEmpty ? '' : ' (${i['note']})'}')
            .join('\n');
    // Back waits for the short success animation, so the change is not lost
    return PopScope(
      canPop: moving == null,
      child: Scaffold(
      appBar: AppBar(title: Text('${o['name']}')),
      bottomNavigationBar: actions(),
      body: centered(ListView(padding: const EdgeInsets.all(14), children: [
        if (busy) const LinearProgressIndicator(),
        Align(alignment: Alignment.centerLeft, child: stageChip(o)),
        if (o['stage'] != 'CANCELLED') ...[
          const SizedBox(height: 12),
          StageSteps(stage: moving ?? '${o['stage']}'),
        ],
        const SizedBox(height: 12),
        section('Needed on', [
          row('Date and time', whenText(o),
              icon: isOpen(o) ? Icons.edit_calendar : null,
              onIcon: busy ? null : pickDate),
          row('Customer wrote', isParty ? o['schedule'] : o['orderFor']),
        ]),
        section('Order', [
          row('Order ID', o['id']),
          row('Items', items),
          row('Ordered on', placedOn(o)),
          if (widget.owner && isParty && isOpen(o))
            OutlinedButton.icon(
              onPressed: busy ? null : edit,
              icon: const Icon(Icons.edit),
              label: const Text('Edit order'),
            ),
        ]),
        section('Customer', [
          row('Contact', contact,
              icon: Icons.call, onIcon: () => callNumber(contact)),
          row('Address', address,
              icon: Icons.map, onIcon: () => openMap(address)),
          if (contact.isEmpty && address.isEmpty)
            row('Contact', 'No contact details saved'),
        ]),
        if (widget.owner)
          section('Payment', [
            row(isParty ? 'Food total' : 'Total', peso(o['total'])),
            if (isParty) ...[
              if ((o['deliveryFee'] as num? ?? 0) > 0)
                row('Delivery fee', peso(o['deliveryFee'])),
              if ((o['downpayment'] as num? ?? 0) > 0)
                row('Downpayment required', peso(o['downpayment'])),
              row('Paid', peso(o['paid'] ?? 0)),
              row('Balance', peso(balanceOf(o))),
              OutlinedButton.icon(
                onPressed: busy ? null : openPayments,
                icon: const Icon(Icons.payments_outlined),
                label: const Text('Payments'),
              ),
            ] else ...[
              row('Payment status', o['paymentStatus']),
              row('Amount received', peso(o['received'])),
              row('Balance', peso(o['balance'])),
              OutlinedButton.icon(
                onPressed: busy ? null : openPayments,
                icon: const Icon(Icons.payments_outlined),
                label: const Text('Payments'),
              ),
            ],
          ])
        else if (!isParty)
          section('Payment', [row('Payment status', o['paymentStatus'])]),
        if (widget.owner)
          TextButton(
            onPressed: busy
                ? null
                : () => isOpen(o)
                    ? ask('Cancel this order?', 'The customer is not messaged.',
                        'Yes, cancel it', 'CANCELLED')
                    : ask('Reopen this order?', 'It goes back to the active orders.',
                        'Yes, reopen it', 'REOPEN'),
            child: Text(isOpen(o) ? 'Cancel order' : 'Reopen order',
                style: const TextStyle(color: Colors.red)),
          ),
      ])),
    ));
  }
}

/* ---------- Confirm a party order ---------- */
/// The owner sets the fee and downpayment. Staff enter only the delivery fee
/// and never see totals.
class ConfirmDialog extends StatefulWidget {
  const ConfirmDialog(
      {super.key, required this.api, required this.order, required this.owner});
  final Api api;
  final Map<String, dynamic> order;
  final bool owner;
  @override
  State<ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<ConfirmDialog> {
  bool get edited => widget.order['edited'] == true;
  // A changed order starts with the amounts already saved
  late final fee = TextEditingController(
      text: edited ? '${widget.order['deliveryFee'] ?? 0}' : '');
  final food = TextEditingController();
  late final down = TextEditingController(
      text: ((widget.order[edited ? 'downpayment' : 'suggestedDownpayment']
                  as num?) ??
              0)
          .toStringAsFixed(2));
  bool get noPrice =>
      widget.owner && ((widget.order['total'] as num?) ?? 0) <= 0;
  bool busy = false;
  String? error;
  Map<String, dynamic>? result;

  @override
  void dispose() {
    fee.dispose();
    down.dispose();
    food.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final feeValue = num.tryParse(fee.text.trim());
    final downValue = widget.owner ? num.tryParse(down.text.trim()) : 0;
    if (feeValue == null || downValue == null) {
      setState(() => error = 'Enter the amount. Use 0 if there is none.');
      return;
    }
    final foodValue = noPrice ? num.tryParse(food.text.trim()) : null;
    if (noPrice && (foodValue == null || foodValue <= 0)) {
      setState(() => error = 'Enter the food total.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await widget.api
          .confirmParty(widget.order, feeValue, downValue, foodValue);
      if (mounted) setState(() => result = r);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is ApiException
              ? e.message
              : 'No reply from the server. Refresh before trying again.';
        });
      }
    }
  }

  Widget amount(TextEditingController c, String label) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: TextField(
            controller: c,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: field(label)),
      );

  @override
  Widget build(BuildContext context) {
    final r = result;
    if (r != null) {
      final sent = r['notified'] == true;
      final test = r['testMode'] == true;
      final message = r['message'];
      return AlertDialog(
        title: Text(sent
            ? (test ? 'Confirmed (test message)' : 'Confirmed and sent')
            : 'Confirmed, message NOT sent'),
        content: SingleChildScrollView(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (!sent)
              Text(
                  '${r['reason']} ${message == null ? 'Ask the owner to message the customer.' : 'Copy this and send it from Business Suite.'}',
                  style: const TextStyle(color: Colors.red)),
            if (message != null) SelectableText('\n$message'),
            if (message == null && sent)
              const Text('The customer has been told the order is confirmed.'),
          ]),
        ),
        actions: [
          if (message != null)
            TextButton(
                onPressed: () =>
                    Clipboard.setData(ClipboardData(text: '$message')),
                child: const Text('Copy')),
          TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Done')),
        ],
      );
    }
    return AlertDialog(
      title: const Text('Confirm this order?'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Needed: ${whenText(widget.order)}'),
          if (noPrice)
            amount(food, 'Food total (no price was saved)')
          else if (widget.owner)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Food total: ${peso(widget.order['total'])}'),
            ),
          amount(fee, 'Delivery fee (0 for pickup)'),
          if (widget.owner) amount(down, 'Downpayment required'),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(error!, style: const TextStyle(color: Colors.red)),
            ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: busy ? null : () => Navigator.of(context).pop(false),
            child: const Text('Back')),
        TextButton(
            onPressed: busy ? null : submit,
            child: Text(busy ? 'Confirming...' : 'Confirm and send')),
      ],
    );
  }
}
