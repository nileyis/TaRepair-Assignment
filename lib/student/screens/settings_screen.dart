import 'package:material_ui/material_ui.dart';

import '../../auth/auth_service.dart';
import '../../auth/profile.dart';
import '../../theme/appearance.dart';

class StudentSettingsScreen extends StatelessWidget {
  const StudentSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Settings')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Notifications', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        const Text('Choose which updates you would like to receive.'),
        const SizedBox(height: 16),
        PreferencesCard(auth: AuthService()),
        const SizedBox(height: 16),
        const AppearanceCard(),
      ],
    ),
  );
}
