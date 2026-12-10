import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../student/providers/student_report_provider.dart';
import '../student/screens/student_shell.dart';
import 'admin_gate.dart';

class RoleGate extends StatefulWidget {
  const RoleGate({super.key});

  @override
  State<RoleGate> createState() => _RoleGateState();
}

class _RoleGateState extends State<RoleGate> {
  final email = TextEditingController();
  final password = TextEditingController();
  final studentNavigator = GlobalKey<NavigatorState>();
  late final StreamSubscription<AuthState> subscription;
  late Future<String?> role;
  bool busy = false;
  String? error;

  SupabaseClient get client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    role = _loadRole();
    subscription = client.auth.onAuthStateChange.listen((event) {
      if (event.event == AuthChangeEvent.tokenRefreshed) return;
      if (mounted) setState(() => role = _loadRole());
    }, onError: (Object _) {});
  }

  Future<String?> _loadRole() async {
    final user = client.auth.currentUser;
    if (user == null) return null;
    final profile = await client
        .from('profiles')
        .select('role')
        .eq('id', user.id)
        .maybeSingle()
        .timeout(const Duration(seconds: 20));
    return profile?['role'] as String?;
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
      await client.auth
          .signInWithPassword(email: email.text.trim(), password: password.text)
          .timeout(const Duration(seconds: 20));
      password.clear();
    } catch (_) {
      if (mounted)
        setState(() => error = 'Sign-in failed. Check your details.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: role,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final userId = client.auth.currentUser?.id;
        if (userId != null && snapshot.data == 'admin') {
          return const AdminGate();
        }
        if (userId != null && snapshot.data == 'student') {
          return ChangeNotifierProvider(
            key: ValueKey(userId),
            create: (_) => StudentReportProvider()..start(),
            child: NavigatorPopHandler<Object?>(
              onPopWithResult: (result) =>
                  studentNavigator.currentState?.maybePop(result),
              child: Navigator(
                key: studentNavigator,
                onGenerateRoute: (_) => MaterialPageRoute<void>(
                  builder: (_) => const StudentShell(),
                ),
              ),
            ),
          );
        }
        return _signInPage(context, snapshot.hasError);
      },
    );
  }

  Widget _signInPage(BuildContext context, bool failed) {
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
                  const Icon(Icons.build_circle_outlined, size: 64),
                  const SizedBox(height: 16),
                  Text(
                    kDebugMode ? 'Development sign-in' : 'Sign-in required',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  if (failed)
                    const Text('Unable to load your account. Please retry.'),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  if (kDebugMode) ...[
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
                      decoration: const InputDecoration(labelText: 'Password'),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: busy ? null : signIn,
                      child: Text(busy ? 'Signing in...' : 'Sign in'),
                    ),
                  ],
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => setState(() => role = _loadRole()),
                    child: const Text('Retry'),
                  ),
                  if (client.auth.currentSession != null)
                    TextButton(
                      onPressed: () => client.auth.signOut(),
                      child: const Text('Sign out'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
