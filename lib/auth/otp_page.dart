import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'auth_widgets.dart';

// Asks for the code from the email. Pops true when it is accepted.
class OtpPage extends StatefulWidget {
  const OtpPage({
    super.key,
    required this.email,
    required this.onVerify,
    required this.onResend,
  });

  final String email;
  final Future<void> Function(String code) onVerify;
  final Future<void> Function() onResend;

  @override
  State<OtpPage> createState() => _OtpPageState();
}

class _OtpPageState extends State<OtpPage> {
  final code = TextEditingController();
  Timer? timer;
  int seconds = 60;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    startTimer();
  }

  @override
  void dispose() {
    timer?.cancel();
    code.dispose();
    super.dispose();
  }

  void startTimer() {
    timer?.cancel();
    seconds = 60;
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (seconds == 0) {
        t.cancel();
      } else if (mounted) {
        setState(() => seconds--);
      }
    });
  }

  String get masked {
    final at = widget.email.indexOf('@');
    return at > 1
        ? '${widget.email[0]}***${widget.email.substring(at)}'
        : widget.email;
  }

  Future<void> verify() async {
    if (busy) return;
    if (code.text.trim().length < 6) {
      snack(context, 'Enter the code from your email.');
      return;
    }
    setState(() => busy = true);
    try {
      await widget.onVerify(code.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) snack(context, friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> resend() async {
    try {
      await widget.onResend();
      if (!mounted) return;
      startTimer();
      snack(context, 'A new code was sent.');
    } catch (e) {
      if (mounted) snack(context, friendlyAuthError(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Verification')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AuthHeader(
            icon: Icons.mark_email_read_outlined,
            title: 'Enter code',
            subtitle: 'We sent a code to $masked',
          ),
          TextField(
            controller: code,
            maxLength: 8,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 28, letterSpacing: 8),
            decoration: const InputDecoration(counterText: ''),
            onSubmitted: (_) => verify(),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: busy ? null : verify,
            child: Text(busy ? 'Checking...' : 'Verify'),
          ),
          TextButton(
            onPressed: seconds == 0 ? resend : null,
            child: Text(
              seconds == 0 ? 'Resend code' : 'Resend code in ${seconds}s',
            ),
          ),
        ],
      ),
    ),
  );
}
