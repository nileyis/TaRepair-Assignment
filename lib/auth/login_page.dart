import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../theme/appearance.dart';
import 'auth_service.dart';
import 'auth_widgets.dart';
import 'forgot_password_page.dart';
import 'register_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.auth, this.notice});

  final AuthService auth;
  final String? notice;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final form = GlobalKey<FormState>();
  final identifier = TextEditingController();
  final password = TextEditingController();
  final answer = TextEditingController();
  bool hide = true, busy = false;
  int attempts = 0, a = 1 + Random().nextInt(9), b = 1 + Random().nextInt(9);
  DateTime? lockedUntil;

  @override
  void initState() {
    super.initState();
    if (widget.notice != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) snack(context, widget.notice!);
      });
    }
  }

  @override
  void dispose() {
    identifier.dispose();
    password.dispose();
    answer.dispose();
    super.dispose();
  }

  void newQuestion() => setState(() {
    a = 1 + Random().nextInt(9);
    b = 1 + Random().nextInt(9);
    answer.clear();
  });

  String get greeting {
    final h = DateTime.now().hour;
    return h < 12
        ? 'Good morning'
        : h < 18
        ? 'Good afternoon'
        : 'Good evening';
  }

  Future<void> login() async {
    if (busy) {
      return;
    }
    final valid = form.currentState!.validate();
    if (!valid) return;
    final wait = lockedUntil?.difference(DateTime.now()).inSeconds ?? 0;
    if (wait > 0) {
      snack(context, 'Too many attempts. Try again in $wait seconds.');
      return;
    }
    setState(() => busy = true);
    try {
      await widget.auth.signIn(identifier.text, password.text);
      attempts = 0; // the gate now opens the right module
    } catch (e) {
      attempts++;
      if (attempts >= 3) {
        attempts = 0;
        lockedUntil = DateTime.now().add(const Duration(seconds: 30));
      }
      if (mounted) {
        snack(context, friendlyAuthError(e));
        newQuestion();
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> openRegister() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => RegisterPage(auth: widget.auth)),
    );
    if (!mounted) return;
    identifier.clear();
    password.clear();
    newQuestion();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('TARepair'),
      actions: const [AppearanceButton()],
    ),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            AuthHeader(
              icon: Icons.handyman_outlined,
              title: 'TARepair',
              subtitle: 'Report • Track • Maintain\n$greeting!',
            ),
            TextFormField(
              controller: identifier,
              autocorrect: false,
              validator: (v) => (v ?? '').trim().isEmpty
                  ? 'Enter your username or email'
                  : null,
              decoration: const InputDecoration(
                labelText: 'Username or email',
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: password,
              obscureText: hide,
              validator: (v) =>
                  (v ?? '').isEmpty ? 'Enter your password' : null,
              decoration: InputDecoration(
                labelText: 'Password',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(hide ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => hide = !hide),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ForgotPasswordPage(auth: widget.auth),
                  ),
                ),
                child: const Text('Forgot password?'),
              ),
            ),
            TextFormField(
              controller: answer,
              keyboardType: TextInputType.number,
              validator: (v) => int.tryParse((v ?? '').trim()) == a + b
                  ? null
                  : 'Wrong answer',
              decoration: InputDecoration(
                labelText: 'Security check: $a + $b = ?',
                prefixIcon: const Icon(Icons.verified_user_outlined),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: newQuestion,
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: busy ? null : login,
              icon: const Icon(Icons.login),
              label: Text(busy ? 'Signing in...' : 'Login'),
            ),
            if (busy) const LinearProgressIndicator(),
            const SizedBox(height: 16),
            const Text("Don't have an account?", textAlign: TextAlign.center),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: openRegister,
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: const Text('Register as Student'),
            ),
          ],
        ),
      ),
    ),
  );
}
