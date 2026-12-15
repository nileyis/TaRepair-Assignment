import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tarepair/theme/appearance.dart';
import 'package:tarepair/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Appearance switches and persists', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await Appearance.load();

    expect(Appearance.mode.value, ThemeMode.light);

    await tester.pumpWidget(
      ValueListenableBuilder<ThemeMode>(
        valueListenable: Appearance.mode,
        builder: (context, mode, _) => MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: mode,
          home: const Scaffold(body: AppearanceCard()),
        ),
      ),
    );

    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();

    expect(Appearance.mode.value, ThemeMode.dark);
    expect(find.text('Dark theme enabled'), findsOneWidget);

    await Appearance.load();
    expect(Appearance.mode.value, ThemeMode.dark);

    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();

    expect(Appearance.mode.value, ThemeMode.light);
    expect(find.text('Light theme enabled'), findsOneWidget);

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString(Appearance.storageKey), 'light');
  });
}
