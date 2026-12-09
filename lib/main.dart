import 'package:material_ui/material_ui.dart';

import 'config/supabase_config.dart';
import 'theme/app_theme.dart';
import 'navigation/admin_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
  Widget build(BuildContext context) => MaterialApp(
    title: 'TARepair',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    home: const AdminGate(),
  );
}
