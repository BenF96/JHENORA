import 'package:flutter/material.dart';

import '../core/constants.dart';
import '../core/theme.dart';
import '../models/user.dart';
import '../security/input_validation.dart';
import '../viewmodels/auth_view_model.dart';
import '../widgets/auth_scaffold.dart';
import '../widgets/common.dart';
import 'login_screen.dart';

/// Student or faculty registration; every new account starts pending (port of `RegisterActivity`).
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _vm = AuthViewModel();
  final _first = TextEditingController();
  final _middle = TextEditingController();
  final _last = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _address = TextEditingController();
  final _block = TextEditingController();
  final _profession = TextEditingController();
  String _role = Roles.student;
  String? _department;
  String? _year;

  bool get _isStudent => _role == Roles.student;

  @override
  void initState() {
    super.initState();
    _vm.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _vm.dispose();
    for (final c in [_first, _middle, _last, _email, _password, _confirm, _address, _block, _profession]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _validate() {
    if (InputSanitizer.sanitizeName(_first.text).isEmpty) return 'First name required';
    if (InputSanitizer.sanitizeName(_last.text).isEmpty) return 'Last name required';
    if (_department == null) return 'Department required';
    if (_isStudent && _year == null) return 'Year required';
    if (!_isStudent && _profession.text.trim().isEmpty) return 'Profession required';
    if (!Validation.isValidEmail(_email.text)) return 'Enter a valid email address';
    if (!Validation.isValidPassword(_password.text)) return 'Password must be at least 8 characters';
    if (!Validation.passwordsMatch(_password.text, _confirm.text)) return 'Passwords do not match';
    return null;
  }

  Future<void> _register() async {
    final problem = _validate();
    if (problem != null) return showSnack(context, problem, error: true);
    FocusScope.of(context).unfocus();
    final user = AppUser(
      role: _role,
      firstName: InputSanitizer.sanitizeName(_first.text),
      middleName: InputSanitizer.sanitizeName(_middle.text),
      lastName: InputSanitizer.sanitizeName(_last.text),
      department: _department,
      yearLevel: _isStudent ? _year : null,
      block: _isStudent ? InputSanitizer.sanitize(_block.text) : null,
      address: _isStudent ? InputSanitizer.sanitize(_address.text) : null,
      profession: _isStudent ? null : InputSanitizer.sanitize(_profession.text),
    );
    final ok = await _vm.register(_email.text, _password.text, user);
    if (ok && mounted) {
      showSnack(context, 'Registration submitted! An admin will review your account.');
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
    }
  }

  Widget _roleButton(String role, String label) {
    final selected = _role == role;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _role = role),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? AppColors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: selected ? kSoftShadow : null,
          ),
          alignment: Alignment.center,
          child: Text(label,
              style: TextStyle(
                  fontWeight: FontWeight.w700, color: selected ? AppColors.textPrimary : AppColors.textSecondary)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MessageListener(
        viewModels: [_vm],
        showSuccess: false,
        child: AuthScaffold(
          title: 'Create Account',
          subtitle: 'Join JHENORA. An admin verifies every new account.',
          children: [
            const Text('Register as', style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [_roleButton(Roles.student, 'Student'), _roleButton(Roles.faculty, 'Faculty')]),
            ),
            const SizedBox(height: 20),
            TextField(controller: _first, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'First Name')),
            formGap,
            TextField(controller: _middle, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Middle Name (Optional)')),
            formGap,
            TextField(controller: _last, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Last Name')),
            formGap,
            StringDropdown(
              label: 'Department',
              icon: Icons.apartment_outlined,
              value: _department,
              options: Departments.selectable,
              onChanged: (v) => setState(() => _department = v),
            ),
            formGap,
            if (_isStudent) ...[
              StringDropdown(
                label: 'Year Level',
                icon: Icons.school_outlined,
                value: _year,
                options: kYearLevels,
                onChanged: (v) => setState(() => _year = v),
              ),
              formGap,
              TextField(controller: _block, decoration: const InputDecoration(labelText: 'Block')),
              formGap,
              TextField(controller: _address, decoration: const InputDecoration(labelText: 'Address')),
              formGap,
            ] else ...[
              TextField(controller: _profession, decoration: const InputDecoration(labelText: 'Profession / Designation')),
              formGap,
            ],
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email Address', prefixIcon: Icon(Icons.mail_outline)),
            ),
            formGap,
            PasswordField(controller: _password, label: 'Password'),
            formGap,
            PasswordField(controller: _confirm, label: 'Confirm Password', onSubmitted: (_) => _register()),
            const SizedBox(height: 24),
            PrimaryButton(label: 'Create Account', busy: _vm.isLoading, onPressed: _register),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen())),
              child: const Text('Already have an account? Login'),
            ),
          ],
        ),
      );
}
