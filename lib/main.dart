import 'package:flutter/material.dart';

import 'api.dart';
import 'shell.dart';
import 'theme.dart';

void main() => runApp(const MiyanaraApp());

class MiyanaraApp extends StatefulWidget {
  const MiyanaraApp({super.key});
  @override
  State<MiyanaraApp> createState() => _MiyanaraAppState();
}

class _MiyanaraAppState extends State<MiyanaraApp> {
  final api = Api();
  bool? signedIn;

  @override
  void initState() {
    super.initState();
    api.hasSession().then((v) => setState(() => signedIn = v));
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Miyanara's Staff",
      debugShowCheckedModeBanner: false,
      theme: appTheme(),
      home: signedIn == null
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : signedIn!
              ? Shell(
                  api: api,
                  onSignedOut: () => setState(() => signedIn = false))
              : LoginScreen(
                  api: api,
                  onSignedIn: () => setState(() => signedIn = true)),
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.api, required this.onSignedIn});
  final Api api;
  final VoidCallback onSignedIn;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.signIn(email.text.trim(), password.text);
      widget.onSignedIn();
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is ApiException ? e.message : 'Check your internet connection.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: espresso,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  ClipOval(child: Image.network('logo.jpg', width: 150)),
                  const SizedBox(height: 16),
                  const Text('Staff sign in',
                      style: TextStyle(
                          fontSize: 22, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 20),
                  TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: field('Email', Icons.mail_outline),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: password,
                    obscureText: true,
                    onSubmitted: (_) => submit(),
                    decoration: field('Password', Icons.lock_outline),
                  ),
                  const SizedBox(height: 16),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(error!,
                          style: const TextStyle(color: Colors.red)),
                    ),
                  FilledButton(
                    onPressed: busy ? null : submit,
                    child: Text(busy ? 'Signing in...' : 'Sign in'),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
