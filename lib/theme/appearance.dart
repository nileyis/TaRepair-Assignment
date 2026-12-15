import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Appearance {
  static const storageKey = 'tarepair_appearance_mode';
  static final mode = ValueNotifier<ThemeMode>(ThemeMode.light);

  static Future<void> load() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      mode.value = preferences.getString(storageKey) == 'dark'
          ? ThemeMode.dark
          : ThemeMode.light;
    } catch (_) {
      mode.value = ThemeMode.light;
    }
  }

  static Future<bool> setDark(bool enabled) async {
    try {
      final preferences = await SharedPreferences.getInstance();

      final saved = await preferences.setString(
        storageKey,
        enabled ? 'dark' : 'light',
      );

      if (!saved) return false;

      mode.value = enabled ? ThemeMode.dark : ThemeMode.light;
      return true;
    } catch (_) {
      return false;
    }
  }
}

Future<void> changeAppearance(BuildContext context, bool enabled) async {
  final saved = await Appearance.setDark(enabled);

  if (!saved && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Unable to save appearance settings.')),
    );
  }
}

class AppearanceButton extends StatelessWidget {
  const AppearanceButton({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    return IconButton(
      tooltip: dark ? 'Switch to light mode' : 'Switch to dark mode',
      icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
      onPressed: () => changeAppearance(context, !dark),
    );
  }
}

class AppearanceCard extends StatelessWidget {
  const AppearanceCard({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Card(
      child: Column(
        children: [
          const ListTile(
            leading: Icon(Icons.palette_outlined),
            title: Text('Appearance settings'),
            subtitle: Text('Customize the application theme'),
          ),
          const Divider(height: 1),
          SwitchListTile(
            key: const ValueKey('appearance-dark-mode'),
            secondary: Icon(
              dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
            ),
            title: const Text('Dark mode'),
            subtitle: Text(dark ? 'Dark theme enabled' : 'Light theme enabled'),
            value: dark,
            onChanged: (value) => changeAppearance(context, value),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              'Your preference applies throughout TARepair on this device.',
            ),
          ),
        ],
      ),
    );
  }
}
