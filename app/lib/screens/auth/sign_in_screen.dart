import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/library_provider.dart';
import '../../services/auth_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Apple, Google or an email code. No passwords. Mock: every route signs
/// you in; the real providers arrive in the backend phase.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _agreed = false;
  bool _codeSent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  bool _checkAge() {
    if (_agreed) return true;
    setState(() => _error = 'Confirm you’re 13 or older first');
    return false;
  }

  bool _busy = false;

  /// Runs a sign-in method, showing its error under the buttons.
  Future<void> _run(Future<void> Function() method) async {
    if (!_checkAge() || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await method();
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  AuthNotifier get _auth => ref.read(authProvider.notifier);

  Future<void> _sendCode() async {
    if (!_checkAge()) return;
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = 'Enter a valid email address');
      return;
    }
    await _run(() async {
      await _auth.sendEmailLink(email);
      if (mounted) setState(() => _codeSent = true);
    });
  }

  void _verify() {
    if (_code.text.trim().length != 6) {
      setState(() => _error = 'Enter the 6-digit code');
      return;
    }
    // Only reachable without Firebase (preview runs); real email sign-in
    // uses a link, which arrives in the next step.
    _run(_auth.signInWithApple);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: CircleIconButton(
                icon: Icons.arrow_back,
                label: 'Back',
                onTap: () => context.pop(),
              ),
            ),
            const SizedBox(height: 20),
            Semantics(header: true, child: Text('Sign in', style: display(32))),
            const SizedBox(height: 8),
            Text(
              'No passwords. Your courses and notes sync across your devices.',
              style: TextStyle(color: AppColors.muted, fontSize: 15),
            ),
            const SizedBox(height: 24),
            PillButton(
              label: 'Continue with Apple',
              style: PillStyle.light,
              height: 54,
              onTap: () => _run(_auth.signInWithApple),
            ),
            const SizedBox(height: 10),
            PillButton(
              label: 'Continue with Google',
              style: PillStyle.surface,
              height: 54,
              onTap: () => _run(_auth.signInWithGoogle),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Expanded(child: Divider()),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'or use your email',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                ),
                const Expanded(child: Divider()),
              ],
            ),
            const SizedBox(height: 20),
            if (!_codeSent) ...[
              const Text(
                'Email',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                onChanged: (_) => setState(() => _error = null),
                decoration: const InputDecoration(hintText: 'you@school.edu'),
              ),
              const SizedBox(height: 8),
              Text(
                'We’ll send a 6-digit code. A .edu email unlocks student pricing.',
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              PillButton(label: 'Send code', height: 54, onTap: _sendCode),
            ] else ...[
              Text(
                'Enter the code sent to ${_email.text.trim()}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                maxLength: 6,
                autofocus: true,
                autofillHints: const [AutofillHints.oneTimeCode],
                onChanged: (_) => setState(() => _error = null),
                decoration: const InputDecoration(
                  hintText: '123456',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Any 6 digits work in this preview.',
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              PillButton(label: 'Sign in', height: 54, onTap: _verify),
              TextButton(
                onPressed: () => setState(() => _codeSent = false),
                child: Text(
                  'Use a different email',
                  style: TextStyle(color: AppColors.accentText),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: AppColors.danger, fontSize: 13),
              ),
            ],
            const SizedBox(height: 24),
            CheckboxListTile(
              value: _agreed,
              onChanged: (v) => setState(() {
                _agreed = v!;
                _error = null;
              }),
              activeColor: AppColors.accent,
              checkColor: AppColors.onAccent,
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: Text(
                'I’m 13 or older and agree to the Terms and Privacy Policy.',
                style: TextStyle(color: AppColors.muted, fontSize: 13.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
