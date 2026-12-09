import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../admin/admin_dashboard.dart';
import '../services/admin_service.dart';

class AdminGate extends StatefulWidget {
  const AdminGate({super.key});
  @override
  State<AdminGate> createState() => _AdminGateState();
}

class _AdminGateState extends State<AdminGate> {
  final service = AdminService();
  final email = TextEditingController();
  final password = TextEditingController();
  late StreamSubscription<AuthState> subscription;
  late Future<Map<String, dynamic>?> profile;
  final navigator = GlobalKey<NavigatorState>();
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    profile = service.adminProfile();
    subscription = service.client.auth.onAuthStateChange.listen(
      (event) {
        if (mounted)
          setState(() {
            profile = service.adminProfile();
          });
      },
      onError: (Object _) {
        if (mounted)
          setState(() {
            error = 'Session connection interrupted. Retry.';
            profile = Future.value(null);
          });
      },
    );
  }

  @override
  void dispose() {
    subscription.cancel();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> signIn() async {
    if (busy || email.text.trim().isEmpty || password.text.isEmpty) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await service.client.auth
          .signInWithPassword(email: email.text.trim(), password: password.text)
          .timeout(const Duration(seconds: 20));
      if (mounted) password.clear();
      final p = await service.adminProfile();
      if (p == null) {
        await service.client.auth.signOut();
        throw StateError('Administrator access required');
      }
      if (mounted)
        setState(() {
          profile = Future.value(p);
        });
    } catch (_) {
      if (mounted)
        setState(
          () =>
              error = 'Sign-in failed or this account is not an administrator.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
    future: profile,
    builder: (context, snapshot) {
      final verified = snapshot.data;
      if (verified != null &&
          verified['id'] == service.client.auth.currentUser?.id) {
        return NavigatorPopHandler<Object?>(
          onPopWithResult: (result) => navigator.currentState?.maybePop(result),
          child: Navigator(
            key: navigator,
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) =>
                  AdminDashboard(service: service, profile: verified),
            ),
          ),
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      return Scaffold(
        appBar: AppBar(title: const Text('TARepair')),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(Icons.admin_panel_settings_outlined, size: 64),
                    const SizedBox(height: 16),
                    Text(
                      kDebugMode
                          ? 'Admin development access'
                          : 'Authorized session required',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 12),
                    if (snapshot.hasError)
                      const Text('Unable to verify administrator access.'),
                    if (error != null)
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    if (kDebugMode) ...[
                      const Text(
                        'Temporary debug access. Use an existing authorized administrator account.',
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(labelText: 'Email'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: password,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Password',
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: busy ? null : signIn,
                        child: Text(
                          busy ? 'Signing in...' : 'Open admin module',
                        ),
                      ),
                    ],
                    OutlinedButton(
                      onPressed: () => setState(() {
                        profile = service.adminProfile();
                      }),
                      child: const Text('Retry session'),
                    ),
                    if (service.client.auth.currentSession != null)
                      TextButton(
                        onPressed: () async {
                          await service.client.auth.signOut();
                        },
                        child: const Text('Sign out'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
