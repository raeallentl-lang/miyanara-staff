import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'new_order.dart';
import 'theme.dart';

/// One save waiting to reach the server.
class Job {
  Job(this.label, this.request, this.at,
      {this.error = '', this.rejected = false});
  final String label;
  final Map<String, dynamic> request;
  final int at;
  String error; // empty while it is still waiting
  bool rejected; // the server said no, so sending the same thing will not help

  bool get isOrder => request['action'] == 'saveOrder';

  /// What it changes, so a newer save of the same thing replaces an older one.
  String get target => '${request['id'] ?? request['requestId'] ?? request['date']}';

  Map<String, dynamic> toJson() => {
        'label': label,
        'request': request,
        'at': at,
        'error': error,
        'rejected': rejected
      };
}

/// Saves made while you carry on. They are kept on the phone until the server
/// has them, so closing the app does not lose them. Every request carries its
/// own ID, so sending one twice saves it once.
class Outbox extends ChangeNotifier {
  static const _key = 'outbox';
  Api? _api;
  bool _sending = false;
  final jobs = <Job>[];
  final _sent = <Job>[];

  /// Goes up each time something reaches the server.
  final done = ValueNotifier<int>(0);

  Future<void> start(Api api) async {
    _api = api;
    final text = (await SharedPreferences.getInstance()).getString(_key);
    jobs.clear();
    _sent.clear();
    for (final j in text == null ? const [] : jsonDecode(text) as List) {
      final job = Job(j['label'], Map<String, dynamic>.from(j['request']), j['at'],
          error: j['error'], rejected: j['rejected']);
      // The server only remembers an order's ID for a few hours
      final old = DateTime.now().millisecondsSinceEpoch - job.at > 3 * 3600000;
      if (job.isOrder && old && !job.rejected) {
        job.error = 'Not sure this was saved. Check Orders first.';
        job.rejected = true;
      }
      jobs.add(job);
    }
    notifyListeners();
    send(retry: true);
  }

  Future<void> add(String label, Map<String, dynamic> request) async {
    final job = Job(label, request, DateTime.now().millisecondsSinceEpoch);
    jobs.removeWhere((j) => j.error.isNotEmpty && j.target == job.target);
    jobs.add(job);
    notifyListeners();
    await _keep();
    send();
  }

  Future<void> discard(Job job) async {
    jobs.remove(job);
    notifyListeners();
    await _keep();
  }

  void tryAgain(Job job) {
    job.error = '';
    job.rejected = false;
    notifyListeners();
    send();
  }

  /// Sends one at a time, in the order they were made.
  Future<void> send({bool retry = false}) async {
    if (retry) {
      for (final j in jobs) {
        if (!j.rejected) j.error = ''; // it failed for lack of internet
      }
    }
    if (_sending || _api == null) return;
    _sending = true;
    try {
      while (true) {
        final waiting = jobs.where((j) => j.error.isEmpty);
        if (waiting.isEmpty) break;
        final job = waiting.first;
        notifyListeners();
        try {
          await _api!.send(job.request);
          _finish(job);
        } on ApiException catch (e) {
          if (e.signedOut) break;
          if (e.code.endsWith('_GONE') &&
              '${job.request['action']}'.startsWith('delete')) {
            _finish(job);
          } else {
            job.error = e.message;
            job.rejected = e.code != 'BUSY' && e.code.isNotEmpty;
          }
        } catch (e) {
          job.error = 'No internet or no reply.';
        }
        await _keep();
        notifyListeners();
      }
    } finally {
      _sending = false;
    }
  }

  void _finish(Job job) {
    jobs.remove(job);
    _sent.add(job);
    done.value++;
  }

  Future<void> _keep() async {
    await (await SharedPreferences.getInstance())
        .setString(_key, jsonEncode([for (final j in jobs) j.toJson()]));
  }

  /// A month's list with the saves the server may not have answered yet.
  List<Map<String, dynamic>> apply(List<Map<String, dynamic>> items,
      {required String save, required String delete, required String month}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    _sent.removeWhere((j) => now - j.at > 60000);
    var out = [...items];
    for (final j in [..._sent, ...jobs.where((j) => j.error.isEmpty)]) {
      final r = j.request;
      if (r['action'] != save && r['action'] != delete) continue;
      out = out.where((e) => e['id'] != r['id']).toList();
      if (r['action'] == save && '${r['date']}'.startsWith(month)) {
        out.add({...r});
      }
    }
    return out..sort((a, b) => '${b['date']}'.compareTo('${a['date']}'));
  }
}

final outbox = Outbox();

/// Shows what is still being saved, and anything that could not be.
class OutboxBar extends StatelessWidget {
  const OutboxBar({super.key, required this.api});
  final Api api;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: outbox,
        builder: (context, _) {
          final waiting = outbox.jobs.where((j) => j.error.isEmpty).length;
          final failed = outbox.jobs.where((j) => j.error.isNotEmpty).toList();
          return Column(mainAxisSize: MainAxisSize.min, children: [
            if (waiting > 0)
              Container(
                width: double.infinity,
                color: tan,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(
                    'Saving $waiting item${waiting == 1 ? '' : 's'}...',
                    style: const TextStyle(fontSize: 12)),
              ),
            for (final job in failed.take(2))
              Container(
                width: double.infinity,
                color: const Color(0xFFF6D5D1),
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('NOT saved: ${job.label}',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text(job.error, style: const TextStyle(fontSize: 12)),
                      Wrap(children: [
                        if (!job.rejected)
                          TextButton(
                              onPressed: () => outbox.tryAgain(job),
                              child: const Text('Try again')),
                        if (job.rejected && job.isOrder)
                          TextButton(
                              onPressed: () async {
                                // Kept until the fixed order is saved
                                final saved = await Navigator.of(context).push(
                                    MaterialPageRoute<bool>(
                                        builder: (_) => NewOrderScreen(
                                            api: api, draft: job.request)));
                                if (saved == true) outbox.discard(job);
                              },
                              child: const Text('Open and fix')),
                        TextButton(
                            onPressed: () => outbox.discard(job),
                            child: const Text('Discard')),
                      ]),
                    ]),
              ),
          ]);
        },
      );
}
