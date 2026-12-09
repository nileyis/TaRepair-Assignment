import 'package:flutter_test/flutter_test.dart';
import 'package:tarepair/theme/app_theme.dart';

void main() {
  test('Shared theme uses Material 3', () {
    expect(AppTheme.light.useMaterial3, isTrue);
  });
}
