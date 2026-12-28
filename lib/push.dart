import 'dart:js_interop';

import 'package:flutter/material.dart';

import 'api.dart';

// Functions defined in web/push.js
@JS('miyanaraPushState')
external String _state();
@JS('miyanaraEnablePush')
external JSPromise<JSString> _enable(String vapidKey);
@JS('miyanaraOnPush')
external set _onPush(JSFunction? listener);

const _vapidKey = String.fromEnvironment('VAPID_KEY');
String? _token;

void onPush(void Function()? listener) => _onPush = listener?.toJS;

/// Asks the phone for permission if needed, then registers it with the server.
Future<bool> _register(Api api) async {
  final token = (await _enable(_vapidKey).toDart).toDart;
  if (token.isEmpty) return false;
  await api.saveDevice(token);
  _token = token;
  return true;
}

/// Called on start: never shows a permission question.
Future<void> registerIfAllowed(Api api) async {
  try {
    if (_state() == 'granted') await _register(api);
  } catch (e) {
    debugPrint('Notifications: $e');
  }
}

/// Stops alerts on this phone after sign out.
Future<void> unregister(Api api) async {
  try {
    if (_token != null) await api.removeDevice(_token!);
    _token = null;
  } catch (e) {
    debugPrint('Notifications: $e');
  }
}

class NotificationTile extends StatefulWidget {
  const NotificationTile({super.key, required this.api});
  final Api api;
  @override
  State<NotificationTile> createState() => _NotificationTileState();
}

class _NotificationTileState extends State<NotificationTile> {
  bool busy = false;

  void say(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  Future<void> run() async {
    setState(() => busy = true);
    try {
      // Permission must be asked straight from the tap, so nothing comes before this
      if (await _register(widget.api)) {
        await widget.api.testPush();
        if (mounted) say('Notifications are on. A test is on its way.');
      } else if (mounted) {
        say('Permission was not given.');
      }
    } catch (e) {
      if (mounted) say('Could not turn on notifications. $e');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final state = _state();
    final text = switch (state) {
      'granted' => 'On. Tap to send a test.',
      'denied' => 'Blocked. Allow them in your phone settings.',
      'unsupported' => 'On iPhone, open the app from the Home Screen icon first.',
      _ => 'Tap to get an alert for new orders.',
    };
    return ListTile(
      leading: const Icon(Icons.notifications),
      title: const Text('Order notifications'),
      subtitle: Text(busy ? 'Please wait...' : text),
      enabled: !busy && state != 'denied' && state != 'unsupported',
      onTap: run,
    );
  }
}
