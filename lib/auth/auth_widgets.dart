import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_theme.dart';

// Banner at the top of the login screens (full width, so it stays centred)
class AuthHeader extends StatelessWidget {
  const AuthHeader({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title, subtitle;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 20),
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [AppTheme.navy, Color(0xFF2456CC)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      children: [
        CircleAvatar(
          radius: 34,
          backgroundColor: Colors.white,
          child: Icon(icon, size: 36, color: AppTheme.navy),
        ),
        const SizedBox(height: 10),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFFDFE8FF)),
        ),
      ],
    ),
  );
}

void snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

// Turns technical errors into short messages for the user
String friendlyAuthError(Object e) {
  if (e is AuthException) {
    final m = e.message.toLowerCase();
    if (m.contains('invalid login')) return 'Wrong username/email or password.';
    if (m.contains('already registered') ||
        m.contains('already been registered')) {
      return 'This email is already registered.';
    }
    if (m.contains('token') &&
        (m.contains('expired') || m.contains('invalid'))) {
      return 'That code is wrong or has expired.';
    }
    if (m.contains('rate limit')) {
      return 'Too many emails sent. Please wait a few minutes.';
    }
    return e.message;
  }
  if (e is PostgrestException) return e.message;
  return 'Something went wrong. Check your connection and try again.';
}
