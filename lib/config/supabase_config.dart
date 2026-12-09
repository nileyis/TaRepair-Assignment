import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseConfig {
  static const url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://hijbanouzvbndmrhumqh.supabase.co',
  );
  static const key = String.fromEnvironment(
    'SUPABASE_KEY',
    defaultValue: 'sb_publishable_W0dTSKwmLnAnm23UasyDOw_T92zUW-x',
  );
  static Future<void> initialize() async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        key.isEmpty) {
      throw StateError('Invalid Supabase configuration');
    }
    await Supabase.initialize(url: url, anonKey: key);
  }
}
