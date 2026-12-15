import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../navigation/admin_workspace.dart';
import '../services/admin_service.dart';
import '../student/providers/student_report_provider.dart';
import '../student/screens/student_shell.dart';
import 'auth_service.dart';
import 'login_page.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final auth = AuthService();
  final admin = AdminService();

  final adminNavigator = GlobalKey<NavigatorState>();
  final studentNavigator = GlobalKey<NavigatorState>();

  late StreamSubscription<AuthState> subscription;
  late Future<Map<String, dynamic>?> profile;

  String? notice;

  Future<Map<String, dynamic>?> load() => auth.currentProfile();

  void reload() {
    if (!mounted) return;

    final nextProfile = load();

    setState(() {
      profile = nextProfile;
    });
  }

  @override
  void initState() {
    super.initState();
    profile = load();

    subscription = auth.client.auth.onAuthStateChange.listen(
      (event) {
        if (event.event == AuthChangeEvent.tokenRefreshed) {
          return;
        }

        reload();
      },
      onError: (Object error) {
        reload();
      },
    );
  }

  @override
  void dispose() {
    subscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: profile,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final user = auth.client.auth.currentUser;

        if (user == null) {
          return LoginPage(auth: auth, notice: notice);
        }

        if (snapshot.hasError) {
          return blockedPage('Unable to load your account. Please retry.');
        }

        final p = snapshot.data;

        if (p == null || p['id'] != user.id) {
          return blockedPage('Your account profile could not be loaded.');
        }

        if (p['is_active'] == false) {
          return blockedPage('This account is deactivated. Contact an admin.');
        }

        if (p['role'] == 'admin') {
          return NavigatorPopHandler<Object?>(
            key: ValueKey('admin-${user.id}'),
            onPopWithResult: (result) =>
                adminNavigator.currentState?.maybePop(result),
            child: Navigator(
              key: adminNavigator,
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (_) => AdminWorkspace(service: admin, profile: p),
              ),
            ),
          );
        }

        if (p['role'] == 'student') {
          return ChangeNotifierProvider(
            key: ValueKey('student-${user.id}'),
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

        return blockedPage(
          'Your account does not have a valid application role.',
        );
      },
    );
  }

  Widget blockedPage(String message) {
    return Scaffold(
      appBar: AppBar(title: const Text('TARepair')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.info_outline, size: 48),
              const SizedBox(height: 16),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton(onPressed: reload, child: const Text('Retry')),
              TextButton(
                onPressed: () async {
                  notice = message;
                  await auth.signOut();
                },
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
