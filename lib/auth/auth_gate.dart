import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../navigation/admin_workspace.dart';
import '../services/admin_service.dart';
import 'auth_service.dart';
import 'login_page.dart';
import 'profile.dart';

// Decides what to show: login screen, admin module or student module.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final auth = AuthService();
  final admin = AdminService();
  final navigator = GlobalKey<NavigatorState>();
  late StreamSubscription<AuthState> subscription;
  late Future<Map<String, dynamic>?> profile;

  Future<Map<String, dynamic>?> load() =>
      auth.currentProfile().catchError((Object _) => null);

  @override
  void initState() {
    super.initState();
    profile = load();
    subscription = auth.client.auth.onAuthStateChange.listen((event) {
      // A refreshed token is the same person: no need to reload
      if (event.event == AuthChangeEvent.tokenRefreshed ||
          event.event == AuthChangeEvent.initialSession) {
        return;
      }
      if (mounted) setState(() => profile = load());
    });
  }

  @override
  void dispose() {
    subscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
    future: profile,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final p = snapshot.data;
      if (p == null || p['id'] != auth.client.auth.currentUser?.id) {
        return LoginPage(auth: auth);
      }
      if (p['is_active'] == false) {
        WidgetsBinding.instance.addPostFrameCallback((_) => auth.signOut());
        return LoginPage(
          auth: auth,
          notice: 'This account is deactivated. Contact an admin.',
        );
      }
      if (p['role'] == 'admin') {
        return NavigatorPopHandler<Object?>(
          onPopWithResult: (result) => navigator.currentState?.maybePop(result),
          child: Navigator(
            key: navigator,
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => AdminWorkspace(service: admin, profile: p),
            ),
          ),
        );
      }
      return StudentPlaceholder(auth: auth, profile: p);
    },
  );
}

// Temporary screen until the teammate's student module is connected
class StudentPlaceholder extends StatelessWidget {
  const StudentPlaceholder({
    super.key,
    required this.auth,
    required this.profile,
  });

  final AuthService auth;
  final Map<String, dynamic> profile;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('TARepair'),
      actions: [
        IconButton(
          tooltip: 'Profile',
          onPressed: () => Navigator.push<void>(
            context,
            MaterialPageRoute(builder: (_) => ProfilePage(auth: auth)),
          ),
          icon: const Icon(Icons.account_circle_outlined),
        ),
        IconButton(
          tooltip: 'Sign out',
          onPressed: auth.signOut,
          icon: const Icon(Icons.logout_rounded),
        ),
      ],
    ),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Welcome, ${profile['full_name']}.\nThe student module will open here.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
    ),
  );
}
