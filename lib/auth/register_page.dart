import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' as services;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';
import 'auth_widgets.dart';
import 'otp_page.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key, required this.auth});

  final AuthService auth;

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final form = GlobalKey<FormState>();
  final fullName = TextEditingController();
  final username = TextEditingController();
  final email = TextEditingController();
  final studentId = TextEditingController();
  final password = TextEditingController();
  final confirm = TextEditingController();
  bool agreed = false, busy = false, hide = true;

  @override
  void dispose() {
    for (final c in [fullName, username, email, studentId, password, confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  // 0 to 4: length, capital letter, number, symbol
  int get strength => [
    password.text.length >= 8,
    password.text.contains(RegExp('[A-Z]')),
    password.text.contains(RegExp('[0-9]')),
    password.text.contains(RegExp(r'[^A-Za-z0-9]')),
  ].where((ok) => ok).length;

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    if (!agreed) {
      snack(context, 'Please accept the terms of use.');
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => busy = true);
    try {
      final name = username.text.trim().toLowerCase();
      if (!await widget.auth.usernameAvailable(name)) {
        throw AuthException('That username is taken.');
      }
      final mail = email.text.trim();
      final result = await widget.auth.signUp(
        fullName: fullName.text,
        username: name,
        email: mail,
        password: password.text,
        studentId: studentId.text,
      );
      if (!mounted) return;
      if (result.session == null) {
        // Email confirmation is on: check the code from the email
        final ok = await navigator.push<bool>(
          MaterialPageRoute(
            builder: (_) => OtpPage(
              email: mail,
              onVerify: (code) => widget.auth.verifySignupCode(mail, code),
              onResend: () => widget.auth.resendSignupCode(mail),
            ),
          ),
        );
        if (ok != true) return;
      }
      await widget.auth.signOut(); // back to the login page, fields cleared
      messenger.showSnackBar(
        const SnackBar(content: Text('Account created. Please log in.')),
      );
      navigator.popUntil((route) => route.isFirst);
    } catch (e) {
      if (mounted) {
        final message =
            e is AuthException &&
                e.message.toLowerCase().contains(
                  'database error saving new user',
                )
            ? 'Registration could not be completed. '
                  'Your student ID or username may already be registered. '
                  'Check your details or contact the administrator.'
            : friendlyAuthError(e);
        snack(context, message);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(
    String label,
    IconData icon,
    TextEditingController controller,
    String? Function(String) check, {
    bool secret = false,
    TextInputType? type,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextFormField(
      controller: controller,
      obscureText: secret && hide,
      keyboardType: type,
      inputFormatters: controller == studentId
          ? [
              services.FilteringTextInputFormatter.digitsOnly,
              services.LengthLimitingTextInputFormatter(7),
            ]
          : null,
      autocorrect: false,
      onChanged: (_) => setState(() {}),
      validator: (v) => check(v?.trim() ?? ''),
      decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Student Registration')),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const AuthHeader(
              icon: Icons.person_add_alt_1_outlined,
              title: 'Registration',
              subtitle: 'Create an account to report and track campus issues.',
            ),
            field(
              'Full name',
              Icons.badge_outlined,
              fullName,
              (v) => v.isEmpty ? 'Enter your name' : null,
            ),
            field('Username', Icons.person_outline, username, (v) {
              return RegExp(r'^[a-zA-Z0-9_.]{3,30}$').hasMatch(v)
                  ? null
                  : '3-30 letters, numbers, _ or .';
            }),
            field('Email', Icons.email_outlined, email, (v) {
              return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)
                  ? null
                  : 'Enter a valid email';
            }, type: TextInputType.emailAddress),
            field(
              'Student ID (7 digits)',
              Icons.numbers,
              studentId,
              (v) => AuthService.isValidStudentId(v)
                  ? null
                  : 'Student ID must be 7 digits',
              type: TextInputType.number,
            ),
            field(
              'Password',
              Icons.lock_outline,
              password,
              (v) => v.length < 8 ? 'Use at least 8 characters' : null,
              secret: true,
            ),
            LinearProgressIndicator(value: strength / 4),
            Text(
              'Password strength: ${['Very weak', 'Weak', 'Fair', 'Good', 'Strong'][strength]}',
            ),
            const SizedBox(height: 10),
            field(
              'Confirm password',
              Icons.lock_reset,
              confirm,
              (v) => v != password.text ? 'Passwords do not match' : null,
              secret: true,
            ),
            CheckboxListTile(
              value: agreed,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('I agree to the terms of use'),
              onChanged: (v) => setState(() => agreed = v ?? false),
            ),
            FilledButton(
              onPressed: busy ? null : submit,
              child: Text(busy ? 'Creating account...' : 'Create account'),
            ),
          ],
        ),
      ),
    ),
  );
}
