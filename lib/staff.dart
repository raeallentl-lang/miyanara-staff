import 'package:flutter/material.dart';

import 'api.dart';
import 'theme.dart';

/// Owner only: who may use the app as staff.
class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key, required this.api});
  final Api api;
  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  final email = TextEditingController();
  List<String>? staff;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    run('list');
  }

  @override
  void dispose() {
    email.dispose();
    super.dispose();
  }

  void say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> run(String change, [String address = '']) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await widget.api.staff(change, address);
      if (!mounted) return;
      setState(() => staff = List<String>.from(r['staff']));
      if (change == 'add') email.clear();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> remove(String address) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this staff member?'),
        content: Text('$address will no longer be able to open the app.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('No')),
          TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Yes, remove')),
        ],
      ),
    );
    if (sure == true) await run('remove', address);
  }

  Future<void> passwordEmail(String address) async {
    try {
      await widget.api.sendPasswordEmail(address);
      if (mounted) say('Password email sent to $address.');
    } catch (e) {
      if (mounted) say('$e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Staff accounts')),
        body: centered(ListView(padding: const EdgeInsets.all(14), children: [
          if (busy) const LinearProgressIndicator(),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('To add someone:\n'
                  '1. Create their login in the Firebase console: '
                  'Authentication, Users, Add user.\n'
                  '2. Add the same email below.\n'
                  '3. Tap the key icon so they can set their own password.'),
            ),
          ),
          TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              decoration: field('Staff email', Icons.mail_outline)),
          const SizedBox(height: 10),
          FilledButton(
              onPressed: busy ? null : () => run('add', email.text.trim()),
              child: const Text('Allow this email')),
          if (error != null)
            Padding(
                padding: const EdgeInsets.all(8),
                child:
                    Text(error!, style: const TextStyle(color: Colors.red))),
          const SizedBox(height: 14),
          if (staff != null && staff!.isEmpty)
            const Center(child: Text('No staff accounts yet.')),
          for (final s in staff ?? const <String>[])
            Card(
              child: ListTile(
                title: Text(s),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                      tooltip: 'Send password email',
                      onPressed: () => passwordEmail(s),
                      icon: const Icon(Icons.key)),
                  IconButton(
                      tooltip: 'Remove',
                      onPressed: busy ? null : () => remove(s),
                      icon: const Icon(Icons.person_remove,
                          color: Colors.red)),
                ]),
              ),
            ),
        ])),
      );
}
