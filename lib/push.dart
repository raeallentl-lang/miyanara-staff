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

/// Why the last try to register this phone failed; empty when it worked.
final pushError = ValueNotifier<String>('');

void onPush(void Function()? listener) => _onPush = listener?.toJS;

/// Asks the phone for permission if needed, then registers it with the server.
Future<bool> _register(Api api) async {
  try {
    final token = (await _enable(_vapidKey).toDart).toDart;
    if (token.isEmpty) return false;
    await api.saveDevice(token);
    _token = token;
    pushError.value = '';
    return true;
  } catch (e) {
    pushError.value = '$e';
    rethrow;
  }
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

/// What is stopping alerts on this phone, in words staff can follow.
String? _problem(String state) => switch (state) {
      'ios-browser' =>
        'iPhone: open this page in Safari, tap Share, then Add to Home Screen. Open the app from that new icon.',
      'in-app' =>
        'You are inside Messenger or Facebook. Open the app in Chrome or Safari instead.',
      'denied' =>
        'Blocked. In the phone settings, allow notifications for this app or for Chrome, then reopen the app.',
      'unsupported' =>
        'This browser cannot receive alerts. Use Chrome on Android, or Safari on iPhone (iOS 16.4 or newer).',
      _ => null,
    };

/// Asks for permission, registers this phone and sends a test.
Future<void> _turnOn(BuildContext context, Api api) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String message) =>
      messenger.showSnackBar(SnackBar(content: Text(message)));
  try {
    // Permission must be asked straight from the tap, so nothing comes before this
    if (await _register(api)) {
      await api.testPush();
      say('This phone is registered. A test is on its way.');
    } else {
      say('Permission was not given.');
    }
  } catch (e) {
    say('Could not turn on notifications. $e');
  }
}

/// Shared by the Home card and the row under More.
class _PushRow extends StatefulWidget {
  const _PushRow({required this.api, required this.banner});
  final Api api;
  final bool banner;
  @override
  State<_PushRow> createState() => _PushRowState();
}

class _PushRowState extends State<_PushRow> {
  bool busy = false;

  Future<void> run() async {
    setState(() => busy = true);
    await _turnOn(context, widget.api);
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: pushError,
      builder: (context, error, _) {
        final state = _state();
        final problem = _problem(state);
        final failed = state == 'granted' && error.isNotEmpty;
        // Nothing to nag about when this phone is already working
        if (widget.banner && state == 'granted' && !failed) {
          return const SizedBox.shrink();
        }
        final text = problem ??
            (failed
                ? 'This phone is NOT registered. Tap to try again. $error'
                : state == 'granted'
                    ? 'On. Tap to send a test.'
                    : 'Tap here to get an alert for new orders.');
        final tile = ListTile(
          leading: const Icon(Icons.notifications),
          title: Text(widget.banner
              ? 'Order alerts are off on this phone'
              : 'Order notifications'),
          subtitle: Text(busy ? 'Please wait...' : text),
          enabled: !busy && problem == null,
          onTap: run,
        );
        return widget.banner
            ? Card(color: const Color(0xFFFFE8C2), child: tile)
            : tile;
      },
    );
  }
}

class NotificationTile extends StatelessWidget {
  const NotificationTile({super.key, required this.api});
  final Api api;
  @override
  Widget build(BuildContext context) => _PushRow(api: api, banner: false);
}

/// Shown on Home until this phone can receive alerts.
class PushBanner extends StatelessWidget {
  const PushBanner({super.key, required this.api});
  final Api api;
  @override
  Widget build(BuildContext context) => _PushRow(api: api, banner: true);
}
