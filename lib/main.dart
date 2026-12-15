import 'package:material_ui/material_ui.dart';

import 'auth/auth_gate.dart';
import 'config/supabase_config.dart';
import 'theme/app_theme.dart';
import 'theme/appearance.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Appearance.load();

  try {
    await SupabaseConfig.initialize();
    runApp(const TARepairApp());
  } catch (_) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text(
              'Unable to initialize TARepair. Check configuration and restart.',
            ),
          ),
        ),
      ),
    );
  }
}

class TARepairApp extends StatelessWidget {
  const TARepairApp({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: Appearance.mode,
    child: const AuthGate(),
    builder: (context, mode, child) => MaterialApp(
      title: 'TARepair',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: mode,
      home: child,
    ),
  );
}
