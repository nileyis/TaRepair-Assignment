import 'package:material_ui/material_ui.dart';

import 'auth_service.dart';
import 'auth_widgets.dart';
import 'otp_page.dart';

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key, required this.auth});

  final AuthService auth;

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    email.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (busy || !form.currentState!.validate()) return;
    final mail = email.text.trim();
    final navigator = Navigator.of(context);
    setState(() => busy = true);
    try {
      await widget.auth.sendResetCode(mail);
      if (!mounted) return;
      final ok = await navigator.push<bool>(
        MaterialPageRoute(
          builder: (_) => OtpPage(
            email: mail,
            onVerify: (code) => widget.auth.verifyResetCode(mail, code),
            onResend: () => widget.auth.sendResetCode(mail),
          ),
        ),
      );
      if (ok != true || !mounted) return;
      await navigator.push<void>(
        MaterialPageRoute(builder: (_) => NewPasswordPage(auth: widget.auth)),
      );
    } catch (e) {
      if (mounted) snack(context, friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Forgot Password')),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const AuthHeader(
              icon: Icons.lock_reset,
              title: 'Reset Password',
              subtitle: 'Enter your email and we will send you a code.',
            ),
            TextFormField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              validator: (v) => (v ?? '').contains('@')
                  ? null
                  : 'Enter a valid email',
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.email_outlined),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: busy ? null : send,
              icon: const Icon(Icons.send),
              label: Text(busy ? 'Sending...' : 'Send code'),
            ),
          ],
        ),
      ),
    ),
  );
}

class NewPasswordPage extends StatefulWidget {
  const NewPasswordPage({super.key, required this.auth});

  final AuthService auth;

  @override
  State<NewPasswordPage> createState() => _NewPasswordPageState();
}

class _NewPasswordPageState extends State<NewPasswordPage> {
  final form = GlobalKey<FormState>();
  final password = TextEditingController();
  final confirm = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    password.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => busy = true);
    try {
      await widget.auth.setPassword(password.text);
      await widget.auth.signOut();
      messenger.showSnackBar(
        const SnackBar(content: Text('Password changed. Please log in.')),
      );
      navigator.popUntil((route) => route.isFirst);
    } catch (e) {
      if (mounted) snack(context, friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('New Password')),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const AuthHeader(
              icon: Icons.password,
              title: 'New password',
              subtitle: 'Choose a strong password.',
            ),
            TextFormField(
              controller: password,
              obscureText: true,
              validator: (v) =>
                  (v ?? '').length < 8 ? 'Use at least 8 characters' : null,
              decoration: const InputDecoration(
                labelText: 'New password',
                prefixIcon: Icon(Icons.lock_outline),
              ),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: confirm,
              obscureText: true,
              validator: (v) =>
                  v != password.text ? 'Passwords do not match' : null,
              decoration: const InputDecoration(
                labelText: 'Confirm password',
                prefixIcon: Icon(Icons.lock_reset),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: busy ? null : save,
              child: Text(busy ? 'Saving...' : 'Change password'),
            ),
          ],
        ),
      ),
    ),
  );
}
