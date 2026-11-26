import 'dart:async';

import 'package:flutter/material.dart';

import '../app/navigation.dart';
import '../core/theme.dart';
import '../repositories/user_repository.dart';
import '../security/input_validation.dart';
import '../viewmodels/auth_view_model.dart';
import '../widgets/auth_scaffold.dart';
import '../widgets/common.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';

/// Email + password sign-in with "Remember me" (port of `LoginActivity.java`).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _vm = AuthViewModel();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _remember = false;
  StreamSubscription? _errors;

  static const _messages = {
    LoginError.accountPending: 'Your account is pending admin approval',
    LoginError.accountRejected: 'Your account registration was rejected',
    LoginError.networkError: 'Network error. Please try again.',
    LoginError.serverError: 'Something went wrong. Please try again.',
  };

  @override
  void initState() {
    super.initState();
    if (_vm.session.isRememberMe && _vm.session.savedEmail.isNotEmpty) {
      _email.text = _vm.session.savedEmail;
      _remember = true;
    }
    _errors = _vm.errors.stream.listen((code) {
      if (mounted) showSnack(context, _messages[code] ?? 'Invalid email or password', error: true);
    });
    _vm.addListener(_rebuild);
  }

  void _rebuild() => setState(() {});

  @override
  void dispose() {
    _errors?.cancel();
    _vm.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final email = InputSanitizer.sanitizeEmail(_email.text);
    if (!Validation.isValidEmail(email)) return showSnack(context, 'Enter a valid email address', error: true);
    if (_password.text.isEmpty) return showSnack(context, 'This field is required', error: true);
    FocusScope.of(context).unfocus();
    _vm.session.saveRememberMe(_remember, email);
    final user = await _vm.login(email, _password.text);
    if (user != null && mounted) AppNav.resetTo(context, AppNav.homeFor(user.role));
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(
        title: 'Welcome back',
        subtitle: 'Sign in to stay connected with your campus.',
        children: [
          AutofillGroup(
            child: Column(children: [
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(labelText: 'Email Address', prefixIcon: Icon(Icons.mail_outline)),
              ),
              formGap,
              PasswordField(
                  controller: _password,
                  label: 'Password',
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _login()),
            ]),
          ),
          const SizedBox(height: 4),
          Row(children: [
            Checkbox(value: _remember, onChanged: (v) => setState(() => _remember = v ?? false)),
            const Text('Remember me'),
            const Spacer(),
            TextButton(
              onPressed: () => AppNav.push(context, const ForgotPasswordScreen()),
              child: const Text('Forgot Password?'),
            ),
          ]),
          const SizedBox(height: 12),
          PrimaryButton(label: 'Login', busy: _vm.isLoading, onPressed: _login),
          const SizedBox(height: 16),
          TextButton(
            onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const RegisterScreen())),
            child: const Text("Don't have an account? Sign up", style: TextStyle(color: AppColors.primary)),
          ),
        ],
      );
}
