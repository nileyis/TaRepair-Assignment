import 'package:material_ui/material_ui.dart';
import 'config/supabase_config.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await SupabaseConfig.initialize();
    runApp(
      MaterialApp(
        title: 'TARepair',
        theme: AppTheme.light,
        home: const Scaffold(
          body: Center(
            child: Text(
              'Shared foundation. Integrate an authenticated module to continue.',
            ),
          ),
        ),
      ),
    );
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
