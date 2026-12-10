import 'package:material_ui/material_ui.dart';

import '../config/supabase_config.dart';
import '../theme/app_theme.dart';
import 'auth_gate.dart';

// Your own starting point, so the team's main.dart stays untouched.
// Run it with:  flutter run -t lib/auth/auth_main.dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SupabaseConfig.initialize();
  runApp(
    MaterialApp(
      title: 'TARepair',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const AuthGate(),
    ),
  );
}
