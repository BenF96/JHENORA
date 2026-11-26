import 'dart:async';

import 'package:flutter/material.dart';

import '../security/input_validation.dart';
import '../viewmodels/forgot_password_view_model.dart';
import '../widgets/auth_scaffold.dart';
import '../widgets/common.dart';

/// Email → code → new password reset with a 60s resend cooldown (port of `ForgotPasswordActivity`).
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  static const _cooldown = 60;

  final _vm = ForgotPasswordViewModel();
  final _email = TextEditingController();
  final _otp = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  int _step = 1;
  String _currentEmail = '';
  int _secondsLeft = 0;
  Timer? _timer;

  bool get _cooling => _secondsLeft > 0;

  @override
  void initState() {
    super.initState();
    _vm.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _vm.dispose();
    for (final c in [_email, _otp, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _secondsLeft = _cooldown);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) t.cancel();
    });
  }

  Future<void> _sendCode({bool resend = false}) async {
    // The cooldown also guards going back to step 1 and tapping Send again.
    if (_cooling) return showSnack(context, 'Please wait before requesting another code.', error: true);
    final email = resend ? _currentEmail : InputSanitizer.sanitizeEmail(_email.text);
    if (!Validation.isValidEmail(email)) return showSnack(context, 'Enter a valid email address', error: true);
    _currentEmail = email;
    if (await _vm.sendOtp(email) && mounted) {
      showSnack(context, 'If an account exists for this email, a verification code has been sent.');
      setState(() => _step = 2);
      _startCooldown();
    }
  }

  Future<void> _verify() async {
    if (_otp.text.trim().isEmpty) return showSnack(context, 'Enter the verification code', error: true);
    if (await _vm.verifyOtp(_currentEmail, _otp.text) && mounted) setState(() => _step = 3);
  }

  Future<void> _reset() async {
    if (!Validation.isValidPassword(_password.text)) {
      return showSnack(context, 'Password must be at least 8 characters', error: true);
    }
    if (!Validation.passwordsMatch(_password.text, _confirm.text)) {
      return showSnack(context, 'Passwords do not match', error: true);
    }
    if (await _vm.resetPassword(_password.text) && mounted) {
      showSnack(context, 'Password reset successful. Please log in.');
      Navigator.pop(context);
    }
  }

  void _back() {
    if (_step > 1) {
      setState(() => _step--);
    } else {
      Navigator.maybePop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (title, subtitle) = switch (_step) {
      1 => ('Forgot Password', "Enter your registered email and we'll send you a verification code."),
      2 => ('Verify Code', 'Enter the verification code sent to your email\n$_currentEmail'),
      _ => ('Create New Password', 'Your new password must be at least 8 characters.'),
    };
    return PopScope(
      canPop: _step == 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: MessageListener(
        viewModels: [_vm],
        showSuccess: false,
        child: AuthScaffold(
          title: title,
          subtitle: subtitle,
          onBack: _back,
          children: switch (_step) {
            1 => [
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  onSubmitted: (_) => _sendCode(),
                  decoration: const InputDecoration(labelText: 'Email Address', prefixIcon: Icon(Icons.mail_outline)),
                ),
                const SizedBox(height: 24),
                PrimaryButton(
                    label: _cooling ? 'Send Code (${_secondsLeft}s)' : 'Send Code',
                    busy: _vm.isLoading,
                    onPressed: _cooling ? null : _sendCode),
              ],
            2 => [
                TextField(
                  controller: _otp,
                  keyboardType: TextInputType.number,
                  onSubmitted: (_) => _verify(),
                  decoration: const InputDecoration(labelText: 'Verification code', prefixIcon: Icon(Icons.pin_outlined)),
                ),
                const SizedBox(height: 24),
                PrimaryButton(label: 'Verify Code', busy: _vm.isLoading, onPressed: _verify),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _cooling ? null : () => _sendCode(resend: true),
                  child: Text(_cooling ? 'Resend in ${_secondsLeft}s' : 'Resend Code'),
                ),
              ],
            _ => [
                PasswordField(controller: _password, label: 'New Password'),
                formGap,
                PasswordField(controller: _confirm, label: 'Confirm New Password', onSubmitted: (_) => _reset()),
                const SizedBox(height: 24),
                PrimaryButton(label: 'Reset Password', busy: _vm.isLoading, onPressed: _reset),
              ],
          },
        ),
      ),
    );
  }
}
